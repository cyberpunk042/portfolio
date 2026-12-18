# Same bucket as every root; this root's prefix, under its scope.
# tf-apply-serving writes under serving/ only (bootstrap/identities.tf).
#
#   terraform init -backend-config="bucket=$TF_STATE_BUCKET"
terraform {
  backend "gcs" {
    prefix = "serving/platform"
  }
}
