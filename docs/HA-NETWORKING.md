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

## Cost

Three `f4.metal.small` in TOR at $1.09/h plus a `/28` at $64/mo is about **$3.36/hour**. Four hours is roughly $13.50.

## Open questions

- The VIP address is chosen by hand. Latitude's DHCP could in principle hand it to a future server on the same network. For a short-lived cluster this is acceptable; for a long-lived one, ask support to exclude it.
- Whether the LACP hash policy on the switch matches `layer3+4` only affects flow distribution, not link state.
- The extra `/29` used for this test must be deleted, and the test server with it, or both keep billing.
