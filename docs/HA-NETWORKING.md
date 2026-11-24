# HA networking on Latitude.sh

Findings from the TOR bonding test, 2026-11-23. This is the design the repo needs to implement; it is not in the code yet.

## The constraint

Latitude's default public networking gives each server its own `/31`: the server and the gateway. Three nodes therefore sit on three separate Layer 2 segments, and Harvester's VIP, which floats by ARP inside one subnet, has nowhere to go. The project Elastic IP is a BGP address in another `/24` and cannot be moved between servers (`422 BGP_ELASTIC_IP_NOT_UPDATABLE`).

## The fix: a public network

A `latitudesh_public_network` is a routed block shared by servers bonded onto it. It is a preview feature, available only where the region advertises `public_network`: ASH, CHI, LAX2, LON2, MIA2, SYD2, TOR, TYO3, TYO4. AMS has `private_vlan` but not `public_network`.

Sizes: `/29` holds 3 servers ($32/mo), `/28` holds 11 ($64/mo). A `/29` leaves no address for a VIP, so HA needs a `/28`.

## What the test proved

One `f4.metal.small` in TOR, bonded onto a `/29` (`198.51.100.48/29`), ran Ubuntu 24.04. Latitude's own cloud-init and netplan show the intended configuration, and `/proc/net/bonding/bond0` confirms it live:

```yaml
bonds:
  bond0:
    interfaces: [eno1, eno2]
    parameters:
      mode: 802.3ad
      lacp-rate: fast
      mii-monitor-interval: 100
      transmit-hash-policy: layer3+4
    addresses: [198.51.100.52/29]
    gateway4: 198.51.100.49
```

- Bond mode is **802.3ad (LACP)**, not the installer default of `active-backup`.
- NIC names on `f4.metal.small` in TOR are **`eno1` and `eno2`**.
- Addressing is static in Latitude's images, but **DHCP is also served**: `DHCPOFFER of 198.51.100.52 from 198.51.100.50`, a reservation by MAC. A custom image can therefore use `method=dhcp`.
- A free address added to the bond by hand (`198.51.100.54/29`) answered on port 22 from the internet. The block is routed to the segment, so a VIP in the block will work.
- `m4.metal.small` is **not** public-network eligible in TOR: `422 NO_PUBLIC_NETWORK_ELIGIBLE_SERVERS`. `f4.metal.small` is.

## Target configuration

```
public network /28, e.g. 203.0.113.0/28     11 usable addresses
  gateway and DHCP server                     reserved by Latitude
  harv-1 .. harv-3                            DHCP reservations, one per bond MAC
  VIP                                         one free address in the block
```

Harvester kernel arguments per node:

```
harvester.install.management_interface.interfaces=name:eno1,name:eno2
harvester.install.management_interface.bond_options.mode=802.3ad
harvester.install.management_interface.bond_options.miimon=100
harvester.install.management_interface.bond_options.lacp_rate=fast
harvester.install.management_interface.bond_options.xmit_hash_policy=layer3+4
harvester.install.management_interface.method=dhcp
harvester.install.vip=<free address in the block>
harvester.install.vip_mode=static
```

The installer renders `bond_options` into an NM keyfile `[bond]` section verbatim, so every key above is accepted.

Join nodes use `harvester.server_url=https://<vip>:443`, which is reachable because all nodes share the segment. The VIP wait gate will work as written.

## Install test on the bonded server

The same `f4.metal.small` was reinstalled with the Harvester v1.9.1 installer, using MAC addresses instead of names:

```
harvester.install.management_interface.interfaces=hwAddr:02:00:00:00:00:01
harvester.install.management_interface.interfaces=hwAddr:02:00:00:00:00:02
```

Result:

- The kernel named the ports **`enp1s0f0` and `enp1s0f1`**, not `eno1`/`eno2`. Latitude's netplan `set-name` is why Ubuntu shows `eno*`; the installer resolved the MACs to the kernel names itself.
- `mgmt-bo` came up as `802.3ad`, `layer3+4`, MII up, with `mgmt-br` on top holding `198.51.100.52/29` from DHCP.
- Node Ready in about 9 minutes from the reinstall returning.
- kube-vip bound the VIP `198.51.100.54/32` to `mgmt-br` and it answered `302` on `/` from the internet.

A first attempt with `harvester.install.automatic=false` (interactive, nothing installed) ended in `failed_deployment`, so do not use the interactive mode on a bonded server for bring-up. A real unattended install works.

## Choosing the VIP address

Every public network size allocates all usable addresses to servers: `/29` is 3 servers, `/28` is 11. There is no address set aside for a VIP. With three nodes on a `/28`, DHCP will hand out the low addresses, so taking the last usable address of the block as the VIP works in practice. Verify after the apply that no server received it, and for a long-lived cluster ask support to reserve it.

## Cost

Three `f4.metal.small` in TOR at $1.09/h plus a `/28` at $64/mo is about **$3.36/hour**. Four hours is roughly $13.50.

## Open questions

- The VIP address is chosen by hand. Latitude's DHCP could in principle hand it to a future server on the same network. For a short-lived cluster this is acceptable; for a long-lived one, ask support to exclude it.
- Whether the LACP hash policy on the switch matches `layer3+4` only affects flow distribution, not link state.
- The extra `/29` used for this test must be deleted, and the test server with it, or both keep billing.

## HA run, 2026-11-24

Three `f4.metal.small` nodes on a `/28` (`203.0.113.64/28`), VIP `.78`.

Result:

- Node 1 installed and became `Ready` on Harvester v1.9.1. The VIP answered `/ping` with 200 and `/` with 302.
- The two join nodes were created and took addresses from the block (`.69`, `.70`), then stayed in `deploying` for over 30 minutes with no ports answering. They never appeared in the cluster.
- The `/28` could not be released after deleting the servers: `422 PUBLIC_NETWORK_NOT_RELEASABLE`, "configured on the switches". It needs a support ticket, like the `/29` before it.

What blocked the run, in order of discovery:

1. **The kernel command line is limited to 2048 bytes.** With both an RSA and an ED25519 key in `ssh_public_keys`, the line measured 2135 characters and the trailing `harvester.os.dns_nameservers` arguments were dropped. Static networking requires DNS, so the installer refused the config: `Invalid configuration: DNS servers are required for static IP address`. One key brings the line to 1706 characters and the install proceeds.
2. **The gate polled an empty URL.** `local.vip` is only known after the public network exists, but a provisioner command string is evaluated at plan time. It rendered `https://`. Passing the VIP through `terraform_data.input` and using `self.input` fixes it.
3. **DHCP races the installer's default-route check.** On the first attempt the installer logged `No default route found` about a minute after boot, while the bond's lease landed later. Static addressing avoids the race but conflicts in principle with Latitude's per-MAC DHCP reservations.
4. **The installer UI and logs run on `tty1`, not `ttyS0`,** even with `harvester.install.tty=ttyS0`. The out-of-band serial console therefore shows nothing; the graphical Remote Access KVM is the only view.
5. **Provisioning is unreliable under load.** Parallel joins sat in `deploying` indefinitely, and an earlier reinstall on another server sat in `disk_erasing` until it failed. Node 1 always provisioned in 5 to 14 minutes.

Recommendation for the next attempt: keep one SSH key and DHCP management on the bond (the address Latitude reserves per MAC), retry the install if the route check loses the race, and use the KVM console for diagnosis. Static management works only if the addresses are known to match the reservations, which the API does not expose before deployment.

## Working design: private VLAN with a Tailscale router VM

This supersedes the public-network attempt. Verified end to end on 2026-11-24 in DAL.

```
private VLAN 2123, 10.10.0.0/24
  harvester-router   vm-micro, enp1s0 public, enp2s0 10.10.0.2
                     Tailscale subnet router for 10.10.0.0/24
                     nft masquerade for 10.10.0.0/24 -> enp1s0
  harv-1..3          f4.metal.small, standard public /31 only for the live installer
                     management on enp1s0f0, VLAN 2123, static 10.10.0.11-13
                     default via 10.10.0.2
  VIP                10.10.0.100, kube-vip on the VLAN
```

Why it works:

- The VLAN gives all nodes one Layer 2 segment, so the VIP floats by ARP.
- The router gives twice: it advertises `10.10.0.0/24` into the tailnet (access from anywhere on the tailnet), and it masquerades the VLAN to its public interface (internet for Harvester).
- No `/28` fee. The only extra cost is the `vm-micro` at $0.02/hour.
- The VLAN tag has to exist on the switch port before the installer configures the interface. A `sleep 300` at the top of the iPXE script covers that, because Terraform creates the `latitudesh_vlan_assignment` right after the server and the installer only starts after the sleep.

Kernel arguments that matter:

```
harvester.install.management_interface.method=static
harvester.install.management_interface.ip=10.10.0.11
harvester.install.management_interface.subnet_mask=255.255.255.0
harvester.install.management_interface.gateway=10.10.0.2
harvester.install.management_interface.interfaces=name:enp1s0f0
harvester.install.management_interface.vlan_id=2123
harvester.install.vip=10.10.0.100
harvester.install.vip_mode=static
```

`enp1s0f0` is the private port on these machines; `enp1s0f1` carries the standard public address used by the live installer. The installer creates `mgmt-br.2123` on top of the private port.

Test results:

- Three nodes `Ready` on Harvester v1.9.1, RKE2 `v1.36.6+rke2r1`, all `control-plane,etcd`.
- etcd: three members. Longhorn: three schedulable nodes.
- VIP `/ping` returns 200 from a Mac on the tailnet.
- Egress from `harv-2`: `curl ifconfig.me` returns the router's public address.
- Failover: powering off the VIP holder moved the VIP to `harv-2` in about 35 seconds, with a few seconds of blips while ARP converged. The node rejoined automatically.

Known issue on this run: Fleet's `fleet-migrate-gitrepo-helm-url-regex` job failed during a Helm upgrade (`Job Failed. failed: 2/1`), leaving one pod in `Error`. The Harvester UI and API were unaffected. That is a Rancher/Fleet problem, not the network design.
