locals {
  base_url = var.boot_artifacts_base_url != "" ? trimsuffix(var.boot_artifacts_base_url, "/") : "https://releases.rancher.com/harvester/${var.harvester_version}"

  # Node N is <prefix>-N. Order matters: index 0 is the create node, the rest join.
  node_hostnames = concat(
    ["${var.hostname_prefix}-1"],
    [for i in range(var.node_count - 1) : "${var.hostname_prefix}-${i + 2}"],
  )

  node_ids = concat(
    [latitudesh_server.create_server.id],
    latitudesh_server.join_servers[*].id,
  )

  # Harvester v1.9 aborts an automatic install when no management interface is
  # given, and the interface name cannot be discovered before the node boots.
  # An empty name therefore means "boot the installer interactively so the
  # operator can read the name off the console".
  install_automatic = var.install_automatic && var.management_interface_name != ""

  # Keys may arrive plain or base64-encoded; the kernel command line wants the
  # literal key, trimmed so a base64 blob's trailing newline does not leak in.
  ssh_public_keys = [
    for k in var.ssh_public_keys : trimspace(
      can(regex("^(ssh-|ecdsa-|sk-)", k)) ? k : base64decode(k)
    )
  ]

  os_args = concat(
    [for k in local.ssh_public_keys : "harvester.os.ssh_authorized_key=\"${k}\""],
    ["harvester.os.password=\"${var.ssh_password}\""],
    [for s in var.ntp_servers : "harvester.os.ntp_servers=${s}"],
    [for s in var.dns_nameservers : "harvester.os.dns_nameservers=${s}"],
  )

  install_args = concat(
    [
      "harvester.install.automatic=${local.install_automatic}",
      "harvester.install.skipchecks=${var.install_skipchecks}",
      "harvester.install.device=${var.install_device}",
      "harvester.install.iso_url=${local.base_url}/harvester-${var.harvester_version}-amd64.iso",
      "harvester.install.tty=${var.serial_console},115200n8",
      "harvester.install.management_interface.method=dhcp",
      "harvester.scheme_version=1",
      "harvester.token=${var.token}",
    ],
    var.install_debug ? ["harvester.install.debug=true"] : [],
    var.data_disk != "" ? ["harvester.install.data_disk=${var.data_disk}"] : [],
    var.management_interface_name != "" ? ["harvester.install.management_interface.interfaces=name:${var.management_interface_name}"] : [],
  )

  kernel_args = concat(
    [
      "ip=dhcp",
      "net.ifnames=1",
      "rd.cos.disable",
      "rd.noverifyssl",
      "root=live:${local.base_url}/harvester-${var.harvester_version}-rootfs-amd64.squashfs",
      "console=tty1",
      "console=${var.serial_console},115200n8",
    ],
    local.install_args,
  )

  node_specs = merge(
    { "${var.hostname_prefix}-1" = { mode = "create", server_url = "" } },
    {
      for i in range(var.node_count - 1) : "${var.hostname_prefix}-${i + 2}" => {
        mode       = "join"
        server_url = "https://${var.harvester_vip}:443"
      }
    },
  )

  node_kernel_args = {
    for host, spec in local.node_specs : host => join(" \\\n  ", concat(
      local.kernel_args,
      ["harvester.install.mode=${spec.mode}"],
      spec.mode == "create" ? [
        "harvester.install.vip=${var.harvester_vip}",
        "harvester.install.vip_mode=static",
      ] : [],
      # A single-node cluster needs a replica count of one, otherwise Longhorn
      # keeps every volume degraded and no VM can start.
      spec.mode == "create" && var.node_count == 1 ? [
        "harvester.install.harvester.storage_class.replica_count=1",
      ] : [],
      spec.mode == "join" ? ["harvester.server_url=${spec.server_url}"] : [],
      ["harvester.os.hostname=${host}"],
      local.os_args,
    ))
  }

  # The rendered scripts carry the cluster token and the node password, so the
  # whole collection is marked sensitive and never printed in a plan.
  ipxe_scripts = sensitive({
    for host, args in local.node_kernel_args : host => templatefile("${path.module}/ipxe/harvester.ipxe.tftpl", {
      base_url    = local.base_url
      version     = var.harvester_version
      kernel_args = args
    })
  })
}
