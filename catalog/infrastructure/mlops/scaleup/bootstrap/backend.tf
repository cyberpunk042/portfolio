# Partial configuration: the bucket name is supplied at init time.
#
#   terraform init -backend-config="bucket=<state bucket>"
#
# The bucket is created once with gcloud (README §6.1) and adopted by
# state.tf on the first apply.
terraform {
  backend "gcs" {
    prefix = "bootstrap"
  }
}
