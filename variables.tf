variable "hostname_prefix" {
  type = string
  description = "prefix for hostnames of the Harvester nodes" 
}

variable "project_id" {
  type = string
  description = "Project ID (in Lattitude.sh) to use for the Harvester nodes"
}

# variable "region_id" {
#   type = string
#   description = "Region (in Lattitude.sh) to use for the Harvester nodes"
# }

variable "site_id" {
  type = string
  description = "Site ID (in Lattitude.sh) to use for the Harvester nodes"
  
}

variable "operating_system" {
  type = string
  description = "Operating system to use for the Harvester nodes"
}

variable "node_count" {
  type = number
  description = "Number of Harvester nodes to create"
  
}

variable "latitudesh_plan_name" {
  type = string
  description = "Name of the Lattitude.sh plan to use for the Harvester nodes"
}

variable "ssh_public_key" {
  type = string
  description = "SSH public key to use for the Harvester nodes"
  
}

variable "ssh_password" {
  type = string
  description = "SSH password to use for the Harvester nodes"
  
}

variable "harvester_version" {
  type = string
  description = "Version of Harvester to use"
  
}

variable "harvester_vip" {
  type = string
  description = "VIP for the Harvester cluster"
  
}

variable "token" {
  type = string
  description = "Token to use for the Harvester nodes"
  default = "harvestertoken"
  
}

variable "network_tags" {
  type = list(string)
  description = "List of network tags to use for the Harvester nodes"
  default = ["internal", "management"]
  
}

variable "latitudesh_auth_token" {
  type = string
  description = "Lattitude.sh auth token"
  
}