resource "latitudesh_virtual_network" "mgmt" {
  description      = "internal management"
  site             = var.site_id
  project          = var.project_id
  tags = [ for tag in latitudesh_tag.network_tags : tag.id ]
}


resource "latitudesh_vlan_assignment" "mgmt_assignments" {
  count = var.node_count

  virtual_network_id = latitudesh_virtual_network.mgmt.id
  server_id = count.index == 0 ? latitudesh_server.create_server.id : latitudesh_server.join_servers[count.index - 1].id

}