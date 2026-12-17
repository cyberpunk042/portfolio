# The build identity of the application pipeline: pushes to one ECR
# repository, from main only (release.yml `build` job, no environment).
module "build_role" {
  source = "../modules/github-oidc-role"

  name                     = "build"
  description              = "Image build and push for ${var.app_repository.owner}/${var.app_repository.name} (main)."
  repository               = var.app_repository
  subject_format           = var.subject_format
  subject_contexts         = ["ref:refs/heads/main"]
  oidc_provider_arn        = local.oidc_provider_arn
  permissions_boundary_arn = local.permissions_boundary_arn

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Registry login; the action has no resource-level permissions.
        Sid      = "Login"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        # Push the image and its attestation (OCI referrer) to this
        # repository only. No delete: images leave by lifecycle policy.
        Sid    = "PushToAppRepository"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:CompleteLayerUpload",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = aws_ecr_repository.app.arn
      },
    ]
  })
}
