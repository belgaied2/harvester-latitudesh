terraform {
  required_providers {
    latitudesh = {
      source = "latitudesh/latitudesh"
      version = "1.3.1"
    }
  }
}

provider "latitudesh" {
  # auth_token = "REDACTED-API-TOKEN"
  auth_token = var.latitudesh_auth_token
}