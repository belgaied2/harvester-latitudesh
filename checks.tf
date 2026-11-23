# A warning, not a failure: empty means the installer boots into its TUI and
# the apply blocks until a human finishes the install.
check "management_interface_known" {
  assert {
    condition     = var.management_interface_name != ""
    error_message = "management_interface_name is empty, so harvester.install.automatic=false and the installer waits at its text menu. Read the name from `ip -br link` on the installer console, or from the live environment over SSH, then set it and apply again."
  }
}

# Public networking gives each server a /31, so a VIP on a different subnet
# cannot be carried between nodes. Warn rather than fail, because a single
# node installs fine with an unreachable VIP.
check "vip_on_public_networking" {
  assert {
    condition     = var.node_count == 1
    error_message = "node_count is greater than 1 with the VIP on Latitude public networking. Each node gets its own /31, so the VIP cannot float between them. Use the private VLAN for the management network, or node_count = 1."
  }
}
