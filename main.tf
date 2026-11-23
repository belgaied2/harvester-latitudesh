locals {
  ipxe_create_rendered = templatefile("${path.module}/ipxe/install-create", {
    public_key        = var.ssh_public_key
    hostname          = "${var.hostname_prefix}-1"
    ssh_password      = var.ssh_password
    harvester_vip     = var.harvester_vip
    harvester_version = var.harvester_version
    token             = var.token
  })
  ipxe_join_rendered = [for i in range(var.node_count - 1) : templatefile("${path.module}/ipxe/install-join", {
    public_key        = var.ssh_public_key
    hostname          = "${var.hostname_prefix}-${i + 2}"
    ssh_password      = var.ssh_password
    harvester_vip     = latitudesh_server.create_server.primary_ipv4
    harvester_version = var.harvester_version
    token             = var.token

  })]
}

resource "latitudesh_server" "create_server" {

  hostname         = "${var.hostname_prefix}-1"
  operating_system = var.operating_system
  plan             = data.latitudesh_plan.plan.slug
  project          = var.project_id
  site             = var.site_id
  ipxe_url         = base64encode(local.ipxe_create_rendered)
  # ssh_keys         = [var.ssh_key_id]
  # user_data        = var.user_data_id
  # ipxe_url         = var.ipxe_url
  #billing = "hourly"

}

data "http" "create_server_mgmt_mac" {
  url = "https://api.latitude.sh/servers/${latitudesh_server.create_server.id}"
  request_headers = {
    Authorization = "Bearer ${var.latitudesh_auth_token}"
    Accept        = "application/vnd.api+json"
    Content-Type  = "application/vnd.api+json"
  }
}

locals {
  mac_address = jsondecode(data.http.create_server_mgmt_mac.body).data.attributes.interfaces[0].mac_address
}

resource "latitudesh_server" "join_servers" {

  count = var.node_count - 1

  hostname         = "${var.hostname_prefix}-${count.index + 2}"
  operating_system = var.operating_system
  plan             = data.latitudesh_plan.plan.slug
  project          = var.project_id
  site             = var.site_id
  ipxe_url         = base64encode(local.ipxe_join_rendered[count.index])
  # ssh_keys         = [var.ssh_key_id]
  # user_data        = var.user_data_id
  # ipxe_url         = var.ipxe_url
  #billing = "hourly"

}

resource "latitudesh_tag" "network_tags" {
  count = 2

  name        = var.network_tags[count.index]
  description = "Network tag for ${var.network_tags[count.index]}"
  color       = "#ff0000"
}

data "http" "create_oob" {
  count = var.node_count

  url = count.index == 0 ? "https://api.latitude.sh/servers/${latitudesh_server.create_server.id}/out_of_band_connection" : "https://api.latitude.sh/servers/${latitudesh_server.join_servers[count.index - 1].id}/out_of_band_connection"
  request_headers = {
    Authorization = "Bearer ${var.latitudesh_auth_token}"
    Accept        = "application/vnd.api+json"
    Content-Type  = "application/vnd.api+json"
  }
  request_body = jsonencode({
    data = {
      type = "out_of_band"
      attributes = {
        ssh_key_id = var.ssh_key_id
      }
    }
  })
  method = "POST"

  depends_on = [latitudesh_server.create_server, latitudesh_server.join_servers]

  lifecycle {

  }
}

resource "time_sleep" "wait_for_oob" {
  count = var.node_count

  depends_on      = [data.http.create_oob]
  create_duration = "30s"

  lifecycle {
    precondition {
      condition     = contains([200, 201, 204], data.http.create_oob[count.index].status_code)
      error_message = "Out of band connection creation failed for server ${count.index == 0 ? latitudesh_server.create_server.hostname : latitudesh_server.join_servers[count.index - 1].hostname}. Status code: ${data.http.create_oob[count.index].status_code}"
    }
  }

}

data "http" "get_oob_info" {
  count = var.node_count

  url = "https://api.latitude.sh/servers/${count.index == 0 ? latitudesh_server.create_server.id : latitudesh_server.join_servers[count.index - 1].id}/out_of_band_connection"
  request_headers = {
    Authorization = "Bearer ${var.latitudesh_auth_token}"
    Accept        = "application/vnd.api+json"
    Content-Type  = "application/vnd.api+json"
  }
  method = "GET"

  depends_on = [time_sleep.wait_for_oob]

}