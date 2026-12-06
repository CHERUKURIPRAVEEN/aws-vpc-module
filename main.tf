/*
* AWS VPC Module
* Managed by Praveen Cherukuri
*/
#-------------------------------------------- LOCALS ---------------------------------------------#

locals {
  # Resolve NAT gateway mode with backward compatibility.
  effective_nat_gateway_mode = (
    var.nat_gateway_mode != null
    ? var.nat_gateway_mode
    : (
      var.create_nat_gateway
      ? (var.single_nat_gateway ? "single" : "per_az")
      : "none"
    )
  )

  # Identify legacy configuration.

  use_legacy_nat_configuration = (
    var.nat_gateway_mode == null
  )

  # Identify private subnet availability zones.

  private_subnet_azs = toset([
    for subnet in var.private_subnets :
    subnet.availability_zone
  ])

  # Select the first public subnet AZ for single NAT mode.

  single_nat_gateway_az = try(
    var.public_subnets[0].availability_zone,
    null
  )

  # Determine NAT gateway deployment locations.

  nat_gateway_azs = (
    local.effective_nat_gateway_mode == "single" ? {

      for subnet in slice(
        var.public_subnets,
        0,
        min(1, length(var.public_subnets))
      ) :
      subnet.availability_zone => subnet

    } :

    local.effective_nat_gateway_mode == "per_az" ? {

      for subnet in var.public_subnets :
      subnet.availability_zone => subnet

      if(
        local.use_legacy_nat_configuration ||
        contains(
          local.private_subnet_azs,
          subnet.availability_zone
        )
      )

    } : {}
  )

  # Map private route tables to their NAT gateways.

  private_nat_routes = (
    local.effective_nat_gateway_mode == "single" ? {

      for subnet in var.private_subnets :
      subnet.availability_zone => local.single_nat_gateway_az

      if local.single_nat_gateway_az != null

    } :

    local.effective_nat_gateway_mode == "per_az" ? {

      for subnet in var.private_subnets :
      subnet.availability_zone => subnet.availability_zone

      if contains(
        keys(local.nat_gateway_azs),
        subnet.availability_zone
      )

    } : {}
  )
}

locals {
  # Combine public and private subnet configurations.
  validation_subnets = concat(
    [
      for subnet in var.public_subnets : {
        type              = "public"
        availability_zone = subnet.availability_zone
        cidr_block        = subnet.cidr_block
      }
    ],
    [
      for subnet in var.private_subnets : {
        type              = "private"
        availability_zone = subnet.availability_zone
        cidr_block        = subnet.cidr_block
      }
    ]
  )

  # Identify subnets outside the VPC CIDR.
  subnets_outside_vpc = [
    for subnet in local.validation_subnets :
    "${subnet.type}:${subnet.availability_zone}:${subnet.cidr_block}"

    if !try(
      can(cidrnetmask(subnet.cidr_block)) &&
      can(cidrnetmask(var.cidr_block)) &&

      tonumber(split("/", subnet.cidr_block)[1]) >=
      tonumber(split("/", var.cidr_block)[1]) &&

      cidrhost(
        format(
          "%s/%s",
          cidrhost(subnet.cidr_block, 0),
          split("/", var.cidr_block)[1]
        ),
        0
      ) == cidrhost(var.cidr_block, 0),

      false
    )
  ]

  # Generate unique subnet pairs for overlap validation.
  subnet_pairs = flatten([
    for first_index, first_subnet in local.validation_subnets : [
      for second_index, second_subnet in local.validation_subnets : {
        first  = first_subnet
        second = second_subnet
      }
      if first_index < second_index
    ]
  ])

  # Detect overlapping public and private subnet CIDRs.
  overlapping_subnets = [
    for pair in local.subnet_pairs :

    "${pair.first.type}:${pair.first.cidr_block} overlaps ${pair.second.type}:${pair.second.cidr_block}"

    if try(
      can(cidrnetmask(pair.first.cidr_block)) &&
      can(cidrnetmask(pair.second.cidr_block)) &&

      cidrhost(
        format(
          "%s/%s",
          cidrhost(pair.first.cidr_block, 0),
          min(
            tonumber(split("/", pair.first.cidr_block)[1]),
            tonumber(split("/", pair.second.cidr_block)[1])
          )
        ),
        0
      ) ==

      cidrhost(
        format(
          "%s/%s",
          cidrhost(pair.second.cidr_block, 0),
          min(
            tonumber(split("/", pair.first.cidr_block)[1]),
            tonumber(split("/", pair.second.cidr_block)[1])
          )
        ),
        0
      ),

      false
    )
  ]

  # Preserve existing user tag precedence.
  effective_vpc_tags = merge(
    {
      Name             = upper(var.vpc_name)
      application_code = var.application_code
      environment_code = var.environment_code
      environment      = var.environment
      application      = var.application
    },
    var.tags
  )

  # Identify missing or empty required tags.
  missing_required_tags = [
    for key in var.required_tag_keys :
    key
    if !try(
      length(trimspace(local.effective_vpc_tags[key])) > 0,
      false
    )
  ]
}

#-------------------------------------------- VPC ---------------------------------------------#
resource "aws_vpc" "vpc" {
  cidr_block           = var.cidr_block
  enable_dns_hostnames = var.enable_dns_hostnames
  tags = merge(
    {
      "Name"           = upper(var.vpc_name),
      application_code = var.application_code,
      environment_code = var.environment_code,
      environment      = var.environment,
      application      = var.application
    }, var.tags
  )
}

#-------------------------------------------- Public Subnets ---------------------------------------------#
resource "aws_subnet" "public" {
  for_each                            = { for subnets in var.public_subnets : subnets.availability_zone => subnets }
  vpc_id                              = aws_vpc.vpc.id
  cidr_block                          = each.value.cidr_block
  availability_zone                   = each.value.availability_zone
  private_dns_hostname_type_on_launch = var.private_dns_hostname_type_on_launch
  map_public_ip_on_launch             = var.map_public_ip_on_launch
  tags = merge({
    "Name" = upper("${aws_vpc.vpc.id}-subnet-public-${each.value.availability_zone}")
    }, var.tags
  )
}

#-------------------------------------------- Private Subnets ---------------------------------------------#
resource "aws_subnet" "private" {
  for_each                            = { for subnets in var.private_subnets : subnets.availability_zone => subnets }
  vpc_id                              = aws_vpc.vpc.id
  cidr_block                          = each.value.cidr_block
  availability_zone                   = each.value.availability_zone
  private_dns_hostname_type_on_launch = var.private_dns_hostname_type_on_launch
  tags = merge({
    "Name" = upper("${aws_vpc.vpc.id}-subnet-private-${each.value.availability_zone}")
    }, var.tags
  )
}

#-------------------------------------------- Internet Gateway ---------------------------------------------#
resource "aws_internet_gateway" "internet_geteway" {
  vpc_id = aws_vpc.vpc.id
  tags = merge({
    "Name" = upper("${aws_vpc.vpc.id}-igw")
    }, var.tags
  )
}

#-------------------------------------------- Elastic IP ---------------------------------------------#
resource "aws_eip" "eip" {
  for_each = local.nat_gateway_azs

  domain = "vpc"

  tags = merge({
    Name = upper("${aws_vpc.vpc.id}-eip-${each.key}")
  }, var.tags)

  depends_on = [aws_internet_gateway.internet_geteway]
}

#-------------------------------------------- NAT Gateway ---------------------------------------------#
resource "aws_nat_gateway" "nat_gateway" {
  for_each = local.nat_gateway_azs

  subnet_id     = aws_subnet.public[each.key].id
  allocation_id = aws_eip.eip[each.key].id

  tags = merge({
    Name = upper("${aws_vpc.vpc.id}-nat-${each.key}")
  }, var.tags)

  depends_on = [aws_internet_gateway.internet_geteway]
}

resource "aws_route" "private_nat_route" {
  for_each = local.private_nat_routes

  route_table_id         = aws_route_table.private_route_table[each.key].id
  nat_gateway_id         = aws_nat_gateway.nat_gateway[each.value].id
  destination_cidr_block = "0.0.0.0/0"
}

#-------------------------------------------- Public Route Table ---------------------------------------------#
resource "aws_route_table" "public_route_table" {
  vpc_id = aws_vpc.vpc.id
  tags = merge({
    "Name" = upper("${aws_vpc.vpc.id}-public-route-table)")
    }, var.tags
  )
}

#-------------------------------------------- Public Route Table Association ---------------------------------------------#
resource "aws_route_table_association" "public_route_table_association" {
  for_each       = { for az in var.public_subnets : az.availability_zone => az }
  route_table_id = aws_route_table.public_route_table.id
  subnet_id      = aws_subnet.public[each.value.availability_zone].id
}

resource "aws_route" "public_route" {
  route_table_id         = aws_route_table.public_route_table.id
  gateway_id             = aws_internet_gateway.internet_geteway.id
  destination_cidr_block = "0.0.0.0/0"
}

#-------------------------------------------- Private Route Table ---------------------------------------------#
resource "aws_route_table" "private_route_table" {
  for_each = { for subnets in var.private_subnets : subnets.availability_zone => subnets }
  vpc_id   = aws_vpc.vpc.id
  tags = merge({
    "Name" = upper("${aws_vpc.vpc.id}-private-route-table)")
    }, var.tags
  )
}

#-------------------------------------------- Private Route Table Association ---------------------------------------------#
resource "aws_route_table_association" "private_route_table_association" {
  for_each       = { for az in var.private_subnets : az.availability_zone => az }
  route_table_id = aws_route_table.private_route_table[each.value.availability_zone].id
  subnet_id      = aws_subnet.private[each.value.availability_zone].id
}