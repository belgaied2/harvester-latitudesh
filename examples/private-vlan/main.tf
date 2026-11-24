terraform {
  required_providers {
    latitudesh = {
      source  = "latitudesh/latitudesh"
      version = "~> 4.8"
    }
  }
}

variable "token" {
  type      = string
  sensitive = true
}

variable "project_id" {
  type = string
}

variable "ssh_key_id" {
  type = string
}

variable "vlan_id" {
  type = string
}

variable "vlan_vid" {
  type = number
}

variable "ssh_public_key" {
  type = string
}

variable "cluster_token" {
  type = string
}

variable "node_password" {
  type = string
}

locals {
  vlan_id = var.vlan_id

  script = <<-EOT
#!ipxe
dhcp
echo waiting for the VLAN assignment
sleep 300
kernel https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-vmlinuz-amd64 ip=dhcp net.ifnames=1 rd.cos.disable rd.noverifyssl root=live:https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-rootfs-amd64.squashfs console=tty1 console=ttyS0,115200n8 harvester.install.automatic=true harvester.install.skipchecks=true harvester.install.device=/dev/nvme0n1 harvester.install.iso_url=https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-amd64.iso harvester.install.tty=ttyS0,115200n8 harvester.install.management_interface.method=static harvester.install.management_interface.ip=10.10.0.11 harvester.install.management_interface.subnet_mask=255.255.255.0 harvester.install.management_interface.gateway=10.10.0.2 harvester.install.management_interface.interfaces=name:enp1s0f0 harvester.install.management_interface.vlan_id=${var.vlan_vid} harvester.scheme_version=1 harvester.token=${var.cluster_token} harvester.install.mode=create harvester.install.vip=10.10.0.100 harvester.install.vip_mode=static harvester.os.hostname=harv-1 harvester.os.ssh_authorized_key="${local.key}" harvester.os.password="${var.node_password}" harvester.os.dns_nameservers=1.1.1.1 harvester.os.dns_nameservers=8.8.8.8
initrd https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-initrd-amd64
boot
EOT
}

provider "latitudesh" {
  auth_token = var.token
}

resource "latitudesh_server" "node" {
  hostname         = "harv-1"
  operating_system = "ipxe"
  plan             = "f4-metal-small"
  project          = var.project_id
  site             = "DAL"
  billing          = "hourly"
  ipxe             = base64encode(local.script)
  allow_reinstall  = true

  timeouts = {
    create = "45m"
  }
}

resource "latitudesh_vlan_assignment" "node" {
  server_id          = latitudesh_server.node.id
  virtual_network_id = local.vlan_id

  timeouts {
    create = "10m"
  }

  depends_on = [latitudesh_server.node]
}


locals {
  join_template = <<-EOT
#!ipxe
dhcp
echo waiting for the VLAN assignment
sleep 300
kernel https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-vmlinuz-amd64 ip=dhcp net.ifnames=1 rd.cos.disable rd.noverifyssl root=live:https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-rootfs-amd64.squashfs console=tty1 console=ttyS0,115200n8 harvester.install.automatic=true harvester.install.skipchecks=true harvester.install.device=/dev/nvme0n1 harvester.install.iso_url=https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-amd64.iso harvester.install.tty=ttyS0,115200n8 harvester.install.management_interface.method=static harvester.install.management_interface.ip=__IP__ harvester.install.management_interface.subnet_mask=255.255.255.0 harvester.install.management_interface.gateway=10.10.0.2 harvester.install.management_interface.interfaces=name:enp1s0f0 harvester.install.management_interface.vlan_id=${var.vlan_vid} harvester.scheme_version=1 harvester.token=${var.cluster_token} harvester.install.mode=join harvester.server_url=https://10.10.0.100:443 harvester.os.hostname=__HOST__ harvester.os.ssh_authorized_key="__KEY__" harvester.os.password="${var.node_password}" harvester.os.dns_nameservers=1.1.1.1 harvester.os.dns_nameservers=8.8.8.8
initrd https://releases.rancher.com/harvester/v1.9.1/harvester-v1.9.1-initrd-amd64
boot
EOT
  key           = trimspace(file(pathexpand("~/.ssh/id_ed25519.pub")))
  join = {
    harv-2 = replace(replace(replace(local.join_template, "__IP__", "10.10.0.12"), "__HOST__", "harv-2"), "__KEY__", local.key)
    harv-3 = replace(replace(replace(local.join_template, "__IP__", "10.10.0.13"), "__HOST__", "harv-3"), "__KEY__", local.key)
  }
}

resource "latitudesh_server" "join" {
  for_each = local.join

  hostname         = each.key
  operating_system = "ipxe"
  plan             = "f4-metal-small"
  project          = var.project_id
  site             = "DAL"
  billing          = "hourly"
  ipxe             = base64encode(each.value)
  allow_reinstall  = true

  timeouts = {
    create = "45m"
  }
}

resource "latitudesh_vlan_assignment" "join" {
  for_each = latitudesh_server.join

  server_id          = each.value.id
  virtual_network_id = local.vlan_id

  timeouts {
    create = "10m"
  }

  depends_on = [latitudesh_server.join]
}

output "server_id" {
  value = latitudesh_server.node.id
}

output "server_ipv4" {
  value = latitudesh_server.node.primary_ipv4
}
