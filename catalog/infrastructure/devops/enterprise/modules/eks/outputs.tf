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

output "admin_access" {
  description = "Cluster-admin principals → access policy ARN."
  value       = { for arn, a in aws_eks_access_policy_association.admin : arn => a.policy_arn }
}

output "cluster_security_group_id" {
  description = "Security group EKS created for the control plane (and, in Auto Mode, the nodes)."
  value       = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
}
