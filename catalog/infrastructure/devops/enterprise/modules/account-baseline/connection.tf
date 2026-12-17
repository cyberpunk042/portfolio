# The account's one connection to GitHub, through the AWS Connector for
# GitHub app. Created PENDING; an administrator completes the handshake in
# the console and chooses which repositories the app may read (README §6.3).
# Used by the in-VPC runner (CodeBuild) and by Argo CD (the EKS capability):
# neither holds a GitHub token. The platform roots find it by name and
# refuse to plan until it is AVAILABLE.
resource "aws_codeconnections_connection" "github" {
  count = var.github_connection ? 1 : 0

  name          = "github"
  provider_type = "GitHub"
}
