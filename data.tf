data "latitudesh_plan" "plan" {
  # The provider filters plans on slug even when the name attribute is used, so
  # "f4.metal.small" never matches "f4-metal-small". Normalise here; a value
  # that is already a slug passes through unchanged.
  slug = replace(lower(var.latitudesh_plan_name), ".", "-")
}
