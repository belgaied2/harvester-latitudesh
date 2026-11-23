terraform {
  # The workspace pins its own Terraform version for remote runs. This range
  # keeps the local CLI usable too, which is what the Local execution mode
  # requires.
  required_version = ">= 1.6.0"

  cloud {
    organization = "your-org"

    workspaces {
      name = "harvester-latitudesh"
    }
  }

  required_providers {
    latitudesh = {
      source  = "latitudesh/latitudesh"
      version = "~> 4.8"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }
}

# State lives in HCP Terraform, not on disk. It still contains the Latitude
# token, the cluster token, the node password and the rendered iPXE scripts,
# so workspace access is equivalent to holding those secrets.
#
# Execution mode matters more than the backend here. Local keeps `terraform
# apply` on this machine, where the 45-minute VIP wait and both shell
# provisioners run and can be watched. Remote moves them to HCP Terraform
# workers and consumes the workspace's run allowance.
