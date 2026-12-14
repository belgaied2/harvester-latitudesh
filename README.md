# Harvester on Latitude.sh

Terraform that buys bare-metal servers on [Latitude.sh](https://www.latitude.sh/) and installs Harvester over iPXE, unattended. Written against Harvester v1.9.0 and v1.9.1 and the Latitude Terraform provider v4.8.0, November 2026.

## Status

UEFI is confirmed on `m4.metal.small` in AMS, and a single-node install completed on 2026-11-23: Harvester v1.9.1, node Ready, `https://<node-ip>/ping` answering. iPXE fetched the kernel, initrd and root squashfs over HTTPS.

A three-node HA cluster came up on a private VLAN with a Tailscale router on 2026-11-24: all nodes Ready, etcd quorum, Longhorn on every node, VIP failover in about 35 seconds, and egress through the router. See `docs/RUN-2026-11-24-VLAN.md`. An earlier attempt on a public `/28` brought node 1 up but the joins never finished provisioning; that path is documented for reference only.

## Harvester v1.9 refuses legacy BIOS

Harvester 1.8 made UEFI mandatory for new PXE installs, and v1.9 enforces it in code. `addInstallPanel` runs the BIOS preflight check before it reads any configuration and returns when `/sys/firmware/efi` is missing. The console shows:

```
Legacy BIOS systems are no longer supported. Please reconfigure the system to use UEFI prior to installation.
```

`harvester.install.skipchecks=true` does not bypass this. It only silences the CPU, memory and disk warnings.

Before burning an hour on an install, watch the first boot on the out-of-band console. If the installer stops with that message, reboot into firmware setup from the same console (DEL or ESC during POST), set boot mode to UEFI, disable CSM, save, and let the server reinstall. Hardware with no UEFI option cannot run Harvester 1.8 or later. Pin `harvester_version = "v1.7.x"` for those machines.

## Running below the minimum

Harvester documents 8 vCPU and 32 GiB for testing, and 16 vCPU and 64 GiB for production. A 6-core plan such as `m4.metal.small` installs anyway: this repo sets `install_skipchecks = true`, so the installer logs the warning to `/var/log/console.log` and carries on. Say so in anything you publish from such a run, because the cluster works but is not a supported size. The UEFI check is the one preflight that `skipchecks` does not touch.

## Networking, and why the VIP does not answer

Latitude gives each server a public `/31`: the server address and the gateway, nothing else. Three nodes therefore sit on three separate Layer 2 segments, and a Harvester VIP that floats by ARP inside one subnet has nowhere to go. The project's Elastic IP is a BGP address in a different `/24`, and Latitude refuses to move it between servers:

```
422 BGP_ELASTIC_IP_NOT_UPDATABLE
```

Latitude expects the server to announce that address over BGP. Harvester does not speak BGP for its VIP.

Three shapes are possible. The private VLAN is the one that was validated for HA:

- **Private VLAN with a router (recommended, validated).** A `vm-micro` joins the VLAN and runs Tailscale as a subnet router, so the cluster is reachable from the tailnet, and it masquerades the VLAN to its public address for egress. Nodes use static addresses on the VLAN, the VIP sits in the same subnet, and the installer receives `vlan_id` plus the private port name. No public network fee. The reference configuration and results are in `docs/HA-NETWORKING.md` and `docs/RUN-2026-11-24-VLAN.md`.
- **Public network.** Set `public_network_enabled = true` in a region that offers the feature. Latitude bonds both NICs and reserves one address per MAC, and the VIP is the last host of the block. Node 1 worked; the joins did not finish provisioning in this environment.
- **Single node on standard networking.** DHCP on the public NIC, UI on the node's own IP. Set `node_count = 1`.

## What it builds

```
latitudesh_plan            resolve the plan name to a slug
latitudesh_server.create   node 1, iPXE script with install.mode=create
terraform_data.wait       poll the VIP until node 1 answers
latitudesh_server.join[]   nodes 2..N, install.mode=join against the VIP
latitudesh_virtual_network + vlan_assignment   private network for VM traffic
terraform_data.oob[]       out-of-band serial console per node
```

Each node gets one iPXE script rendered by Terraform. The script carries the Harvester kernel, initrd, root filesystem and ISO URLs plus every installer setting, so the cluster needs no config server, no TFTP tree and no DHCP customisation. The script holds the cluster token and the node password, which is why Terraform marks it sensitive and hides it from plan output.

## Requirements

| Item | Detail |
|---|---|
| Harvester hardware minimum | 8 vCPU, 32 GiB RAM, 250 GiB disk for testing; 16 vCPU and 64 GiB for production |
| Latitude plan | One that meets the above. Plan slugs and stock change, so check the dashboard. `f4.metal.small` (12 cores, 96 GiB, 2 × 960 GB NVMe) bills at $1.09/h on demand in AMS and US regions in November 2026; the $0.55/h on the pricing page is the monthly commitment. |
| Nodes | 1 or 3. Three gives HA and an etcd majority. |
| VIP | A free IPv4 in the management subnet. Latitude public networking is a `/31` per server, so a public VIP cannot float between nodes; see Networking. |
| UEFI | Required. Confirmed present on `m4.metal.small` in AMS. |
| Local tools | Terraform 1.6 or later, `curl`, `bash` |
| State | Local state by default; optional HCP Terraform (see State below) |
| Latitude API token | Passed as `TF_VAR_latitudesh_auth_token`, never committed |

## Quick start

```sh
# Export your Latitude API token. Never put it in a file that can be committed.
export TF_VAR_latitudesh_auth_token='<your-latitude-api-token>'

cp terraform.tfvars.example terraform.tfvars
$EDITOR terraform.tfvars      # project, site, plan, keys, VIP, token
terraform init
terraform plan
terraform apply
```

The password for the `rancher` user is required because Latitude's out-of-band console is a serial login: you need it to get a shell when an install fails. A SHA-512 hash from `openssl passwd -6` is accepted.

### First run: discover the NIC name

The installer needs the Linux name of the management NIC, and no API reports it. Leave `management_interface_names` empty for the first boot. Terraform then renders the script with `harvester.install.automatic=false`, the installer starts in its TUI, and you can read the name on the console:

```sh
ip -br link
```

Set `management_interface_names`, set `allow_reinstall = true`, and apply again. From then on the install runs unattended. Expect the first node to take 20 to 40 minutes; the join nodes start on their own once the VIP answers.

## State

By default Terraform keeps state in `terraform.tfstate`, which is gitignored. That file contains the Latitude token, the cluster token, the node password and the rendered iPXE scripts, so keep it out of the repository and out of any public share.

To use HCP Terraform instead, copy `cloud.tf.example` to `cloud.tf` (gitignored), fill in your organization, then run:

```sh
terraform login    # once per machine
terraform init
```

Use Local execution mode for the first bring-up: `terraform plan` and `terraform apply` run on your machine, where you can watch the 45-minute VIP wait and both shell provisioners. Remote execution moves them onto HCP Terraform workers and consumes the workspace's run allowance on every template tweak.

State still holds the Latitude token, the cluster token, the node password and the rendered iPXE scripts. State access is access to all four.

## Variables

| Variable | Default | Notes |
|---|---|---|
| `latitudesh_auth_token` | none | Sensitive. Pass through the environment. |
| `project_id`, `site_id` | none | Project and site slug, for example `AMS`. |
| `latitudesh_plan_name` | none | Plan name, for example `c3.large.x86`. |
| `hostname_prefix` | none | Node N is `<prefix>-N`. 28 characters maximum. |
| `node_count` | 3 | 1, 3, 5 or 7. |
| `harvester_version` | `v1.9.1` | Must exist under `releases.rancher.com/harvester/`. |
| `harvester_vip` | none | Free IPv4 in the management subnet. On Latitude public networking no such address exists, so a single node is the supported shape; see Networking. |
| `token` | none | Cluster join token. `openssl rand -hex 32`. |
| `ssh_key_id` | none | Latitude SSH key used for the out-of-band console. |
| `ssh_public_keys` | none | Keys for `rancher`. No trailing comment, because the key travels on the kernel command line. |
| `ssh_password` | none | `rancher` password, used by the serial console. |
| `management_interface_names` | `[]` | Empty list means interactive install, for discovery. |
| `install_device` | `/dev/sda` | The disk the installer wipes. NVMe-only plans such as `f4.metal.small` need `/dev/nvme0n1`. |
| `data_disk` | `""` | Optional second disk for VM data. |
| `serial_console` | `ttyS0` | Latitude documents SOL on `ttyS0`. Try `ttyS1` if the console stays blank. |
| `install_skipchecks` | `true` | Skips the CPU, memory and disk preflight. Does not skip the UEFI check. |
| `install_automatic` | `true` | Forced off when the interface name is empty. |
| `allow_reinstall` | `false` | Off means a template change fails the plan instead of wiping a running cluster. |
| `enable_oob` | `true` | Serial console per node. |
| `cluster_wait_timeout_seconds` | `2700` | How long node 1 has to answer on the VIP. |
| `boot_artifacts_base_url` | `""` | Point at an HTTP mirror if the iPXE build cannot do HTTPS. |

## Troubleshooting

**Installer stops with `Legacy BIOS systems are no longer supported`**
The firmware boots in BIOS mode. Change it to UEFI in firmware setup through the out-of-band console, then reinstall. No kernel argument works around this.

**Serial console stays blank**
The kernel logs to `console=ttyS0` by default here. Some IPMI implementations present SOL as `ttyS1`: set `serial_console = "ttyS1"` and reapply with `allow_reinstall = true`. Hit Enter in the console first, some BMCs keep the session quiet until then. The kernel also writes to `tty1`, so the graphical Remote Access console in the Latitude dashboard shows the same output when the serial side is misconfigured.

**iPXE fails at the kernel line**
If it reports `Connection refused`, `Operation not permitted` or a TLS error on `https://releases.rancher.com`, the iPXE build on that hardware has no HTTPS support. Mirror the four files (`vmlinuz-amd64`, `initrd-amd64`, `rootfs-amd64.squashfs`, `amd64.iso`) over HTTP and set `boot_artifacts_base_url` to that directory.

**Installer reports the device is not found**
`install_device` does not match the disk layout. Boot once with `install_debug = true` and read `lsblk` from the installer console. Plans with NVMe usually need `/dev/nvme0n1`.

**Installer asks for the interface instead of running**
`management_interface_names` is still empty. That is the discovery path on purpose. Run `ip -br link` and set it.

**Join nodes fail with a connection error**
The wait script did not see the VIP answer within `cluster_wait_timeout_seconds`. Check node 1's console and `/var/log/console.log`, then apply again. A failed wait taints the gate, so the next apply retries it rather than deploying join nodes.

**The VIP never answers**
Expected on public networking. Each node is on its own `/31` and the Elastic IP is BGP-routed, so nothing carries the VIP between nodes. Reach a single node on its own address, `https://<node-ipv4>`, and accept the certificate warning. For a floating VIP, see Networking.

**`terraform apply` fails on an iPXE change**
That is `allow_reinstall = false` doing its job. Set it to `true` for the duration of the test, then set it back.

## Cost

Bare metal bills by the hour and there is no free tier. Three `f4.metal.small` nodes bill at **$3.27/hour** on demand ($1.09 each) in AMS and US regions in November 2026, so a four-hour run costs about $13 and a forgotten cluster costs $78 a day.

Stock is per site, and a plan with three units in one region can have one in another. Check before ordering:

```sh
TOKEN="$TF_VAR_latitudesh_auth_token"
curl -s -H "Authorization: Bearer $TOKEN" https://api.latitude.sh/plans |
  jq -r '.data[] | .attributes as $a | $a.regions[] |
    select(.locations.in_stock | index("AMS")) |
    "\($a.name)\t\(.locations.in_stock_count.AMS) in stock\t$\(.pricing.USD.hour)/h\t\($a.specs.cpu.cores) cores"'
```

```sh
terraform destroy
```

Confirm the project shows zero servers in the Latitude dashboard afterwards. `terraform destroy` removes servers, the virtual network and the VLAN assignments.

## Security

- No credentials are stored in the repository. Pass the API token as `TF_VAR_latitudesh_auth_token`; `*.tfvars`, state files and `cloud.tf` are gitignored.
- State contains the Latitude token, the cluster token, the node password and the rendered iPXE scripts. Keep it private whether it lives in a local state file or in an HCP Terraform workspace.
- The validated HA design keeps the Harvester UI on the private VLAN behind the Tailscale router. A single node on default public networking serves the UI on its own public address. Restrict access to the Harvester UI and the join port at the firewall if the cluster is not a throwaway.

## File layout

```
versions.tf        Terraform and provider version pins
cloud.tf.example   optional HCP Terraform backend configuration
provider.tf        Latitude provider
variables.tf       inputs and validation
data.tf            plan lookup
locals.tf          kernel arguments and iPXE rendering
main.tf            servers
networking.tf      private network and VLAN assignments
bootstrap.tf       VIP wait and out-of-band consoles
outputs.tf         URLs, node addresses, console commands
ipxe/              the boot script template
scripts/           VIP wait and out-of-band helpers
```

## License

MIT. See [LICENSE](LICENSE).
