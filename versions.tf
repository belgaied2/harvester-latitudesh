terraform {
  required_version = ">= 1.6.0"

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

# State contains the Latitude token, the cluster token, the node password and
# the rendered iPXE scripts, so whatever backend you use, keep it private.
# See the State section in README.md for the optional HCP Terraform setup.
