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
  install_automatic = var.install_automatic && length(var.management_interface_names) > 0

  # On a public network the VIP is the last host address of the block. Every
  # other usable address belongs to a server, so this is the only free one.
  vip = var.public_network_enabled ? cidrhost(latitudesh_public_network.ha[0].ipv4, 14) : var.harvester_vip

  # Static addressing removes the installer's startup race: it checks for a
  # default route before the bond's DHCP lease lands. The block, gateway and
  # per-node addresses are all known once the public network exists.
  mgmt_method  = var.public_network_enabled ? "static" : "dhcp"
  network_cidr = var.public_network_enabled ? latitudesh_public_network.ha[0].ipv4 : ""
  network_mask = var.public_network_enabled ? cidrnetmask(latitudesh_public_network.ha[0].ipv4) : ""
  network_gw   = var.public_network_enabled ? cidrhost(latitudesh_public_network.ha[0].ipv4, 1) : ""
  node_static_ip = {
    for i, host in local.node_hostnames : host => var.public_network_enabled ? cidrhost(latitudesh_public_network.ha[0].ipv4, 4 + i) : ""
  }

  management_args = concat(
    [for n in var.management_interface_names : "harvester.install.management_interface.interfaces=name:${n}"],
    length(var.management_interface_names) > 1 ? [
      "harvester.install.management_interface.bond_options.mode=${var.bond_mode}",
      "harvester.install.management_interface.bond_options.miimon=100",
      "harvester.install.management_interface.bond_options.lacp_rate=fast",
      "harvester.install.management_interface.bond_options.xmit_hash_policy=layer3+4",
    ] : [],
  )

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
      "harvester.install.management_interface.method=${local.mgmt_method}",
      "harvester.scheme_version=1",
      "harvester.token=${var.token}",
    ],
    var.install_debug ? ["harvester.install.debug=true"] : [],
    var.data_disk != "" ? ["harvester.install.data_disk=${var.data_disk}"] : [],
    local.management_args,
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
        server_url = "https://${local.vip}:443"
      }
    },
  )

  node_kernel_args = {
    for host, spec in local.node_specs : host => join(" \\\n  ", concat(
      local.kernel_args,
      ["harvester.install.mode=${spec.mode}"],
      spec.mode == "create" ? [
        "harvester.install.vip=${local.vip}",
        "harvester.install.vip_mode=static",
      ] : [],
      # A single-node cluster needs a replica count of one, otherwise Longhorn
      # keeps every volume degraded and no VM can start.
      spec.mode == "create" && var.node_count == 1 ? [
        "harvester.install.harvester.storage_class.replica_count=1",
      ] : [],
      spec.mode == "join" ? ["harvester.server_url=${spec.server_url}"] : [],
      var.public_network_enabled && var.management_method == "static" ? [
        "harvester.install.management_interface.ip=${local.node_static_ip[host]}",
        "harvester.install.management_interface.subnet_mask=${local.network_mask}",
        "harvester.install.management_interface.gateway=${local.network_gw}",
      ] : [],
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
