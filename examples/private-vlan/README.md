# Private VLAN with a Tailscale router

Reference configuration for the design validated on 2026-11-24. It creates three Harvester nodes in DAL on an existing private VLAN, with static addresses, a VIP on the VLAN, and a router VM as gateway.

## Prerequisites

1. A private VLAN in DAL, created once:
   ```sh
   resource "latitudesh_virtual_network" "harvester" {
     description = "harvester-vlan"
     site        = "DAL"
     project     = "<project>"
   }
   ```
   Note the VLAN id and VID.

2. A `vm-micro` in the same site attached to that VLAN at `10.10.0.2/24`, running Tailscale as a subnet router and masquerading `10.10.0.0/24` to its public interface. The provider has no VM network-attachment resource, so the attach is an API call (`POST /virtual_machines/<id>/network_attachments` with `address: 10.10.0.2/24`).

3. The VLAN is L2 only. There is no DHCP and no gateway until the router provides one.

## Apply

Set the required inputs in `terraform.tfvars`: `project_id`, `ssh_key_id`, `vlan_id`, `vlan_vid`, `ssh_public_key`, `cluster_token` and `node_password`. Pass the Latitude API token through the environment.

```sh
terraform init
export TF_VAR_token='<your-latitude-api-token>'
terraform apply
```

Nodes install unattended. The iPXE script sleeps 300 seconds first so the `latitudesh_vlan_assignment` exists on the switch before the installer configures the VLAN interface.

## After apply

The cluster is reachable at `https://10.10.0.100` from any tailnet device that accepts the `10.10.0.0/24` route.

See `docs/HA-NETWORKING.md` and `docs/RUN-2026-11-24-VLAN.md` for the full design and test results.
