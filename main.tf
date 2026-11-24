# First node: installs Harvester in create mode and hosts the cluster VIP.
resource "latitudesh_server" "create_server" {
  hostname           = local.node_hostnames[0]
  operating_system   = "ipxe"
  plan               = data.latitudesh_plan.plan.slug
  project            = var.project_id
  site               = var.site_id
  billing            = "hourly"
  ipxe               = base64encode(local.ipxe_scripts[local.node_hostnames[0]])
  public_network_id  = var.public_network_enabled ? latitudesh_public_network.ha[0].id : null
  allow_reinstall    = var.allow_reinstall
  persistent_netboot = false

  timeouts = {
    create = "45m"
  }
}

# Remaining nodes: installed in join mode against the VIP.
resource "latitudesh_server" "join_servers" {
  count = var.node_count - 1

  hostname           = local.node_hostnames[count.index + 1]
  operating_system   = "ipxe"
  plan               = data.latitudesh_plan.plan.slug
  project            = var.project_id
  site               = var.site_id
  billing            = "hourly"
  ipxe               = base64encode(local.ipxe_scripts[local.node_hostnames[count.index + 1]])
  public_network_id  = var.public_network_enabled ? latitudesh_public_network.ha[0].id : null
  allow_reinstall    = var.allow_reinstall
  persistent_netboot = false

  timeouts = {
    create = "45m"
  }

  # A join node boots its installer the moment Latitude deploys it. Booting it
  # before the VIP answers guarantees a failed join, so the whole group waits
  # until the first node reports in.
  depends_on = [terraform_data.wait_for_cluster]
}
