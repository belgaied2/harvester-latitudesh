locals {
  oob_attributes = [
    for d in data.http.oob_info : jsondecode(d.response_body).data.attributes
  ]
}

output "harvester_url" {
  description = "Harvester UI. On a public network this is the VIP. On the default /31 networking a single node is reachable on its own address, and a multi-node VIP is not routable."
  value       = var.public_network_enabled || var.node_count > 1 ? "https://${local.vip}" : "https://${latitudesh_server.create_server.primary_ipv4}"
}

output "harvester_vip" {
  description = "Cluster VIP. Join nodes were pointed at https://<vip>:443."
  value       = local.vip
}

output "nodes" {
  description = "Per-node ID, public IPv4 and network interfaces as reported by Latitude."
  value = {
    for i, host in local.node_hostnames : host => {
      id         = local.node_ids[i]
      ipv4       = i == 0 ? latitudesh_server.create_server.primary_ipv4 : latitudesh_server.join_servers[i - 1].primary_ipv4
      interfaces = i == 0 ? latitudesh_server.create_server.interfaces : latitudesh_server.join_servers[i - 1].interfaces
    }
  }
}

output "console_commands" {
  description = "Out-of-band serial console for each node. Run the command, then hit Enter for a login prompt."
  value = {
    for i, host in local.node_hostnames : host => var.enable_oob ? format(
      "ssh %s@%s -p %s",
      try(local.oob_attributes[i].username, "root"),
      try(local.oob_attributes[i].access_ip, "pending"),
      try(local.oob_attributes[i].port, "2222"),
    ) : "out-of-band console disabled"
  }
}
