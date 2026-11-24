# Blocks the join nodes until the first node answers on the cluster VIP.
# A failed wait taints this resource, so the next apply retries it instead of
# silently deploying join nodes against a dead cluster.
resource "terraform_data" "wait_for_cluster" {
  count = var.node_count > 1 ? 1 : 0

  # input carries the VIP, which is only known after the public network is
  # created. Using it in the provisioner command keeps the value out of plan
  # time, where it would render empty and poll "https://".
  input            = local.vip
  triggers_replace = latitudesh_server.create_server.id

  provisioner "local-exec" {
    command = "\"${path.module}/scripts/wait-for-harvester.sh\" \"https://${self.input}\" \"${var.cluster_wait_timeout_seconds}\" 20"
  }

  depends_on = [latitudesh_server.create_server]
}

# Out-of-band serial console, one per node. A failed install is invisible
# without it, and the console is also where the installer prints a legacy-BIOS
# refusal.
resource "terraform_data" "oob" {
  count = var.enable_oob ? var.node_count : 0

  triggers_replace = local.node_ids[count.index]

  provisioner "local-exec" {
    command = "\"${path.module}/scripts/enable-oob.sh\" \"${self.triggers_replace}\""

    environment = {
      LATITUDESH_TOKEN      = var.latitudesh_auth_token
      LATITUDESH_SSH_KEY_ID = var.ssh_key_id
      OOB_TIMEOUT           = tostring(var.oob_timeout_seconds)
    }
  }

  depends_on = [
    latitudesh_server.create_server,
    latitudesh_server.join_servers,
  ]
}

# Read back the console details once the connection reports connected.
data "http" "oob_info" {
  count = var.enable_oob ? var.node_count : 0

  url = "https://api.latitude.sh/servers/${local.node_ids[count.index]}/out_of_band_connection"

  request_headers = {
    Authorization = "Bearer ${var.latitudesh_auth_token}"
    Accept        = "application/vnd.api+json"
    Content-Type  = "application/vnd.api+json"
  }

  depends_on = [terraform_data.oob]
}
