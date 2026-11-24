# Shared routed block for HA. Bonding every node onto one public network gives
# them a common Layer 2 segment, which is what the Harvester VIP needs. AMS
# does not offer this feature; see docs/HA-NETWORKING.md.
resource "latitudesh_public_network" "ha" {
  count = var.public_network_enabled ? 1 : 0

  project = var.project_id
  site    = var.site_id
  size    = var.public_network_size
}

# Private network for VM and storage traffic. The installer does not use it.
resource "latitudesh_virtual_network" "mgmt" {
  count = var.create_private_network ? 1 : 0

  description = "${var.hostname_prefix} Harvester private network"
  site        = var.site_id
  project     = var.project_id
}

resource "latitudesh_vlan_assignment" "mgmt_assignments" {
  count = var.create_private_network ? var.node_count : 0

  virtual_network_id = latitudesh_virtual_network.mgmt[0].id
  server_id          = local.node_ids[count.index]

  # The provider waits for the assignment to reach "connected"; the fabric
  # sometimes takes longer than its two-minute default.
  timeouts {
    create = "10m"
  }

  depends_on = [
    latitudesh_server.create_server,
    latitudesh_server.join_servers,
  ]
}
