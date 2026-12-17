# One repository for the application image. The pipeline pushes one tag per
# commit on main (the SHA) and deploys by digest, so tags never move.
resource "aws_ecr_repository" "app" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
  }
}

# Expire by count, never by age: production can run an image built weeks
# ago, and its rollback target must still exist. Only tagged images count;
# untagged objects here are the provenance attestations attached to images
# (OCI referrers), which a lifecycle rule must not remove on their own.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the ${var.image_retention_count} most recent images"
      selection = {
        tagStatus      = "tagged"
        tagPatternList = ["*"]
        countType      = "imageCountMoreThan"
        countNumber    = var.image_retention_count
      }
      action = { type = "expire" }
    }]
  })
}
