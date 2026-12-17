output "private_subnet_ids" {
  description = "Private subnets, one per zone: nodes, pods and internal load balancers."
  value       = aws_subnet.private[*].id
}

output "public_subnet_ids" {
  description = "Public subnets: internet-facing load balancers and NAT gateways."
  value       = aws_subnet.public[*].id
}

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}
