# Same bucket as bootstrap/, this root's prefix. tf-apply-production can write
# under production/ only (bootstrap/identities.tf).
#
#   terraform init -backend-config="bucket=$TF_STATE_BUCKET"
terraform {
  backend "gcs" {
    prefix = "production"
  }
}
