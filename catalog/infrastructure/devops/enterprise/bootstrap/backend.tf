# Partial configuration; the rest is given at init (README §6.2), so the same
# code serves any organisation:
#
#   terraform init -backend-config=bootstrap.s3.tfbackend
#
# with bootstrap.s3.tfbackend (not committed; it names your accounts):
#
#   bucket      = "<shared-services state bucket>"
#   region      = "ca-central-1"
#   assume_role = { role_arn = "arn:aws:iam::<shared-services>:role/OrganizationAccountAccessRole" }
#
# No `encrypt`/`kms_key_id`: the bucket's default encryption (SSE-KMS with
# the account's state key) applies to every object, whoever writes it.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    use_lockfile = true
  }
}
