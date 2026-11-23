# Private network for VM and storage traffic. The installer does not use it:
# management stays on the DHCP-configured NIC.
resource "latitudesh_virtual_network" "mgmt" {
  description = "${var.hostname_prefix} Harvester private network"
  site        = var.site_id
  project     = var.project_id
}

resource "latitudesh_vlan_assignment" "mgmt_assignments" {
  count = var.node_count

  virtual_network_id = latitudesh_virtual_network.mgmt.id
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
