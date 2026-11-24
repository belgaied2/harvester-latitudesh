# A warning, not a failure: empty means the installer boots into its TUI and
# the apply blocks until a human finishes the install.
check "management_interface_known" {
  assert {
    condition     = length(var.management_interface_names) > 0
    error_message = "management_interface_names is empty, so harvester.install.automatic=false and the installer waits at its text menu. Read the names from `ip -br link` on the installer console, then set them and apply again."
  }
}

# Public networking gives each server a /31, so a VIP on a different subnet
# cannot be carried between nodes. Warn rather than fail, because a single
# node installs fine with an unreachable VIP.
check "vip_on_public_networking" {
  assert {
    condition     = var.public_network_enabled || var.node_count == 1
    error_message = "node_count is greater than 1 without a public network. Each node gets its own /31, so the VIP cannot float between them. Set public_network_enabled = true in a region that supports it, or use node_count = 1."
  }
}

check "bond_for_public_network" {
  assert {
    condition     = !var.public_network_enabled || length(var.management_interface_names) >= 2
    error_message = "A Latitude public network bonds both server NICs, so management_interface_names should list both ports, for example [\"enp1s0f0\", \"enp1s0f1\"]."
  }
}
