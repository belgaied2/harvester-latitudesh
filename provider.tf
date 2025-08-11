terraform {
  required_providers {
    latitudesh = {
      source = "latitudesh/latitudesh"
      version = "2.4.0"
    }
  }
}

provider "latitudesh" {
  # auth_token = "REDACTED-API-TOKEN"
  auth_token = var.latitudesh_auth_token
}