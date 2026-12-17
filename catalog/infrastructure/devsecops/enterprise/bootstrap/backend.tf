# Partial configuration, given at init (README §6.3): the bucket is in the
# security account and the administrator signs in to the management account,
# so the backend assumes the security account's administrator role.
#
#   terraform init \
#     -backend-config=bucket=<state bucket> -backend-config=region=<region> \
#     -backend-config='assume_role={role_arn="arn:aws:iam::<security>:role/OrganizationAccountAccessRole"}'
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    use_lockfile = true
  }
}
