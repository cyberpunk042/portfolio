# Same bucket as bootstrap/, this root's prefix. tf-apply-staging can write
# under staging/ only (bootstrap/identities.tf).
#
#   terraform init -backend-config="bucket=$TF_STATE_BUCKET"
terraform {
  backend "gcs" {
    prefix = "staging"
  }
}
