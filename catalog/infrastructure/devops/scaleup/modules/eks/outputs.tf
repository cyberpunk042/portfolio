output "arn" {
  description = "Cluster ARN."
  value       = aws_eks_cluster.this.arn
}

output "endpoint" {
  description = "API server endpoint."
  value       = aws_eks_cluster.this.endpoint
}

output "name" {
  description = "Cluster name (EKS_CLUSTER)."
  value       = aws_eks_cluster.this.name
}
