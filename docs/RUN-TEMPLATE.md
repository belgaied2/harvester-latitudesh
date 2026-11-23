# Run template

Copy to `docs/RUN-YYYY-MM-DD.md` before a test run and fill it in as you go. The numbers here are what the blog post needs; a run without them has to be repeated.

## Setup

- Date:
- HCP Terraform workspace and run URL:
- Terraform version:
- Provider version:
- Harvester version:
- Plan and price per hour:
- Site:
- Project:
- Node count:
- VIP:

## Timings

| Step | Start | End | Minutes |
|---|---|---|---|
| `terraform apply` starts | | | |
| Node 1 reports `deploying` | | | |
| Node 1 answers on the VIP | | | |
| Node 2 joins | | | |
| Node 3 joins | | | |
| Cluster reports Ready | | | |
| `terraform apply` returns | | | |

## Evidence

- UEFI or legacy BIOS on first boot (console screenshot or the installer message):
- Interface name from `ip -br link`:
- Disk device from `lsblk`:
- Release artifacts fetched over HTTPS by iPXE: yes / no
- VIP claimable in the node subnet: yes / no

## Failures

Quote the exact error, the command that produced it, and what changed it.

```
```

## Cost

- Hours consumed:
- Invoice total:
- `terraform destroy` output:
- Servers left in the project: 0
