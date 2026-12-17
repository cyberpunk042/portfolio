# GitHub's OIDC issuer, trusted for the STS audience only. AWS validates the
# issuer's certificate itself, so no thumbprint is pinned.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
