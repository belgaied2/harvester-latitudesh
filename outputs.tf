output "out_of_band_connection" {
  value = [ for i in range(var.node_count) : data.http.get_oob_info[i].response_body ]
  
}

output "create_server_ipv4" {
  value = latitudesh_server.create_server.primary_ipv4
  
}

output "create_server_mgmt_mac" {
  value = local.mac_address
}