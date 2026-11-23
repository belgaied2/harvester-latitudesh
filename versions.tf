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

  # State holds the Latitude API token, the cluster token and the node
  # password. Keep it off git and, for anything longer-lived than a test run,
  # put it in an encrypted backend:
  #
  # backend "s3" {
  #   bucket       = "my-tf-state"
  #   key          = "harvester-latitudesh/terraform.tfstate"
  #   region       = "eu-central-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}
