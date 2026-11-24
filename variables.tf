###############################################################################
# Latitude.sh
###############################################################################

variable "latitudesh_auth_token" {
  type        = string
  description = "Latitude.sh API token. Read it from the Keychain at apply time: TF_VAR_latitudesh_auth_token=\"$(security find-generic-password -s latitudesh -w)\""
  sensitive   = true

  validation {
    condition     = length(trimspace(var.latitudesh_auth_token)) > 0
    error_message = "latitudesh_auth_token must not be empty."
  }
}

variable "project_id" {
  type        = string
  description = "Latitude.sh project ID (or slug) that the servers are billed to."
}

variable "site_id" {
  type        = string
  description = "Latitude.sh site slug where servers and the private network are created, for example AMS or FRA."
}

variable "latitudesh_plan_name" {
  type        = string
  description = "Latitude.sh plan, as the dashboard shows it (f4.metal.small) or as the API slug (f4-metal-small). It must meet Harvester's minimum: 8 vCPU, 32 GiB RAM, 250 GiB disk. Plan names and stock change; check the dashboard before a run."
}

variable "ssh_key_id" {
  type        = string
  description = "Latitude.sh SSH key ID. The out-of-band serial console is opened with this key."
}

###############################################################################
# Cluster shape
###############################################################################

variable "hostname_prefix" {
  type        = string
  description = "Prefix for node hostnames. Node N is <prefix>-N. Latitude limits hostnames to 32 characters."

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.hostname_prefix)) && length(var.hostname_prefix) <= 28
    error_message = "hostname_prefix must be lowercase letters, digits and hyphens, must not start or end with a hyphen, and must be at most 28 characters."
  }
}

variable "node_count" {
  type        = number
  description = "Number of Harvester nodes. 1 for a single-node cluster, 3 for HA. Even counts are rejected because etcd needs a majority."

  validation {
    condition     = contains([1, 3, 5, 7], var.node_count)
    error_message = "node_count must be 1, 3, 5 or 7 so that etcd can keep a majority."
  }
}

variable "harvester_vip" {
  type        = string
  default     = ""
  description = "IPv4 address for the Harvester cluster VIP. Leave empty when public_network_enabled is true: the VIP is then the last host address of the public network block. On the default /31 public networking there is no reachable VIP, so only a single node makes sense."

  validation {
    condition     = var.harvester_vip == "" || can(cidrhost("${var.harvester_vip}/32", 0))
    error_message = "harvester_vip must be empty or a valid IPv4 address."
  }
}

variable "token" {
  type        = string
  description = "Cluster token. Nodes must present the same token to join. Generate one with: openssl rand -hex 32"
  sensitive   = true

  validation {
    condition     = length(var.token) >= 8 && can(regex("^[^[:space:]\"]+$", var.token))
    error_message = "token must be at least 8 characters and must not contain whitespace or double quotes."
  }
}

variable "harvester_version" {
  type        = string
  description = "Harvester release to install, for example v1.9.1. The tag must exist under https://releases.rancher.com/harvester/."

  validation {
    condition     = can(regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$", var.harvester_version))
    error_message = "harvester_version must look like v1.9.1 (leading v, three numeric parts)."
  }
}

variable "boot_artifacts_base_url" {
  type        = string
  default     = ""
  description = "Optional mirror that serves the Harvester vmlinuz, initrd, squashfs and ISO files under the same names as releases.rancher.com. Leave empty to fetch from https://releases.rancher.com/harvester/<version>. Set this when the iPXE build on the hardware cannot do HTTPS."
}

###############################################################################
# Node operating system
###############################################################################

variable "ssh_public_keys" {
  type        = list(string)
  description = "Public keys for the rancher user, either plain (ssh-ed25519 AAAA...) or base64-encoded. Each key is quoted on the kernel command line, so a trailing comment survives."

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "At least one SSH public key is required, otherwise the installed node has no key-based access."
  }

  validation {
    condition = alltrue([
      for k in var.ssh_public_keys :
      !can(regex("\"", k)) && (
        can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+|sk-[a-z0-9@.-]+)[[:space:]]+[A-Za-z0-9+/=]+", k)) ||
        can(regex("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+|sk-[a-z0-9@.-]+)[[:space:]]+[A-Za-z0-9+/=]+", try(base64decode(k), "")))
      )
    ])
    error_message = "Each entry must be an SSH public key, plain or base64-encoded, and must not contain double quotes."
  }
}

variable "ssh_password" {
  type        = string
  description = "rancher user password on every node. Needed to log in over the out-of-band serial console; Latitude's OOB is SSH to the serial port, and the OS still asks for a password. A SHA-512 hash (openssl passwd -6) is accepted."
  sensitive   = true

  validation {
    condition     = length(var.ssh_password) > 0 && can(regex("^[^[:space:]\"%]+$", var.ssh_password)) && !can(regex("\\$\\{", var.ssh_password))
    error_message = "ssh_password must not contain whitespace, double quotes, '%' or a dollar-brace sequence, because it is passed on the kernel command line."
  }
}

variable "ntp_servers" {
  type        = list(string)
  default     = ["0.suse.pool.ntp.org", "1.suse.pool.ntp.org"]
  description = "Fallback NTP servers written into the installed system."
}

variable "dns_nameservers" {
  type        = list(string)
  default     = ["1.1.1.1", "8.8.8.8"]
  description = "Fallback DNS servers written into the installed system."
}

###############################################################################
# Installer
###############################################################################

variable "management_interface_names" {
  type        = list(string)
  default     = []
  description = "Kernel names of the management NICs, for example [\"enp1s0f0\", \"enp1s0f1\"]. One entry for a single NIC, two or more to bond them. Empty starts the installer interactively so you can read the names from `ip -br link`."
  nullable    = false

  validation {
    condition     = alltrue([for n in var.management_interface_names : can(regex("^[a-zA-Z0-9_.:-]+$", n))])
    error_message = "Each management interface name must look like a Linux interface name."
  }
}

variable "management_method" {
  type        = string
  default     = "dhcp"
  description = "How the bonded management interface gets its address on a public network: dhcp (Latitude reserves one per MAC) or static (addresses derived from the block). DHCP is the network-intended model; static avoids the installer's default-route race but must not collide with another server's reservation."
  nullable    = false

  validation {
    condition     = contains(["dhcp", "static"], var.management_method)
    error_message = "management_method must be dhcp or static."
  }
}

variable "bond_mode" {
  type        = string
  default     = "802.3ad"
  description = "Linux bond mode used when more than one management interface is given. Latitude public networks require 802.3ad with LACP."
  nullable    = false
}

variable "public_network_enabled" {
  type        = bool
  default     = false
  description = "Create a public network and bond every node onto it. Required for an HA VIP: the default public networking gives each server its own /31, so a VIP cannot float."
  nullable    = false
}

variable "public_network_size" {
  type        = number
  default     = 28
  description = "Prefix size of the public network. /28 holds 11 servers and leaves room for a VIP. /29 holds 3 servers and none."
  nullable    = false

  validation {
    condition     = contains([26, 27, 28, 29], var.public_network_size)
    error_message = "public_network_size must be 26, 27, 28 or 29."
  }
}

variable "create_private_network" {
  type        = bool
  default     = true
  description = "Create a private VLAN for VM and storage traffic. The installer does not use it."
  nullable    = false
}

variable "install_device" {
  type        = string
  description = "Disk that Harvester is installed on, for example /dev/sda or /dev/nvme0n1. The installer wipes it."
  default     = "/dev/sda"

  validation {
    condition     = can(regex("^/dev/", var.install_device))
    error_message = "install_device must be an absolute /dev/ path."
  }
}

variable "data_disk" {
  type        = string
  default     = ""
  description = "Optional second disk for VM data, for example /dev/nvme1n1. Leave empty to keep VM data on install_device."
  nullable    = false

  validation {
    condition     = var.data_disk == "" || can(regex("^/dev/", var.data_disk))
    error_message = "data_disk must be empty or an absolute /dev/ path."
  }
}

variable "serial_console" {
  type        = string
  default     = "ttyS0"
  description = "Serial console the installer and the kernel log to. Latitude's out-of-band console is documented as ttyS0; some IPMI implementations present SOL as ttyS1. Set to tty0 to disable serial output."
  nullable    = false

  validation {
    condition     = can(regex("^tty(S[0-9]+|0)$", var.serial_console))
    error_message = "serial_console must look like ttyS0, ttyS1 or tty0."
  }
}

variable "install_automatic" {
  type        = bool
  default     = true
  description = "Run the installer unattended. Forced off when management_interface_name is empty, because the interface name must be known for an unattended install."
  nullable    = false
}

variable "install_skipchecks" {
  type        = bool
  default     = true
  description = "Pass harvester.install.skipchecks. Harvester's production checks want 16 vCPU and 64 GiB RAM; the testing minimum is 8 vCPU and 32 GiB. Warnings still land in /var/log/console.log. This does not bypass the UEFI check."
  nullable    = false
}

variable "install_debug" {
  type        = bool
  default     = false
  description = "Turn on installer debug logging."
  nullable    = false
}

###############################################################################
# Reliability and safety
###############################################################################

variable "allow_reinstall" {
  type        = bool
  default     = false
  description = "Allow Latitude to wipe and reinstall a server when its iPXE script or OS changes. Off by default so a template edit fails the plan instead of destroying a running cluster."
  nullable    = false
}

variable "enable_oob" {
  type        = bool
  default     = true
  description = "Open a Latitude out-of-band serial console for every node. Without it a failed install is invisible."
  nullable    = false
}

variable "oob_timeout_seconds" {
  type        = number
  default     = 180
  description = "How long to wait for each out-of-band connection to reach the connected state."
  nullable    = false

  validation {
    condition     = var.oob_timeout_seconds >= 30
    error_message = "oob_timeout_seconds must be at least 30."
  }
}

variable "cluster_wait_timeout_seconds" {
  type        = number
  default     = 2700
  description = "How long to wait for the first node to answer on the VIP before the join nodes are deployed. An install from the ISO typically takes 20 to 40 minutes."
  nullable    = false

  validation {
    condition     = var.cluster_wait_timeout_seconds >= 300
    error_message = "cluster_wait_timeout_seconds must be at least 300."
  }
}
