# Same bucket as every root; this root's prefix, under its scope. tf-apply-ml
# writes under ml/ only (bootstrap/identities.tf).
#
#   terraform init -backend-config="bucket=$TF_STATE_BUCKET"
terraform {
  backend "gcs" {
    prefix = "ml/platform"
  }
}
