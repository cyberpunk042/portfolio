# TFLint for every root in this folder:
#   tflint --init && tflint --recursive --config "$PWD/.tflint.hcl"
config {
  call_module_type = "local"
}

# Core Terraform rules, all of them: unused declarations, missing types and
# descriptions, deprecated syntax, unpinned versions, naming convention.
plugin "terraform" {
  enabled = true
  preset  = "all"
}

# Azure rules: invalid SKUs, sizes, locations and names, caught before plan.
plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}
