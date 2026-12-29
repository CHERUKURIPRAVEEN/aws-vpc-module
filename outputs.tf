output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.vpc.id
}

output "public_subnets" {
  value = { for k, v in aws_subnet.public : k => v.id }
}

output "private_subnets" {
  value = { for k, v in aws_subnet.private : k => v.id }
}

# Internet Gateway Outputs
output "aws_internet_gateway_id" {
  description = "ID of the Internet Gateway attached to the VPC"
  value       = aws_internet_gateway.internet_gateway.id
}

# Route Table Outputs
output "aws_route_table_public_id" {
  description = "Public route table ID"
  value       = aws_route_table.public_route_table.id
}

output "aws_route_table_private_ids" {
  description = "Map of private route table IDs by availability zone"

  value = {
    for az, rt in aws_route_table.private_route_table :
    az => rt.id
  }
}

# NAT Gateway Outputs
output "nat_gateway_mode" {
  description = "Effective NAT gateway deployment mode."
  value       = local.effective_nat_gateway_mode
}

output "nat_gateway_count" {
  description = "Number of NAT gateways managed by this module."
  value       = length(aws_nat_gateway.nat_gateway)
}

output "nat_gateway_ids" {
  description = "Map of NAT gateway IDs by availability zone."

  value = {
    for az, nat in aws_nat_gateway.nat_gateway :
    az => nat.id
  }
}

output "nat_gateway_public_ips" {
  description = "Map of NAT gateway public IP addresses by availability zone."

  value = {
    for az, nat in aws_nat_gateway.nat_gateway :
    az => nat.public_ip
  }
}

output "private_nat_routes" {
  description = "Mapping of private route table availability zones to NAT gateway availability zones."
  value       = local.private_nat_routes
}
