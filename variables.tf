variable "region" {
  description = "region details"
  type        = string
  default     = "us-east-1"
}

variable "application" {
  description = "Application tag value for the EC2 instance. Minimum of 8 characters."
  type        = string

  validation {
    condition     = length(var.application) <= 7
    error_message = "application value should be maximum of 7 characters"
  }
}

variable "application_code" {
  description = "Application code for the EC2 instance. Minimum of 8 characters."
  type        = string

  validation {
    condition     = length(var.application_code) <= 3
    error_message = "application code should be maximum of 3 characters"
  }
}

variable "environment" {
  description = "Environment of the EC2 instance. Possible values: 'Dev','Qa','Stage','PreProd','Production'"
  type        = string
  default     = "Dev"

  validation {
    condition     = contains(["Dev", "Qa", "Stage", "PreProd", "Production"], var.environment)
    error_message = "Environment should be 'Dev','Qa','Stage','PreProd','Production'"
  }
}

variable "environment_code" {
  description = "Environment code for the EC2 instance. Possible values: 'Dev','Qa','Stage','PreProd','Production'"
  type        = string
  default     = "A1"

  validation {
    condition     = length(var.environment_code) == 2
    error_message = "Environment code like 'A1','S1','S2','SX','P1','P2','PX','PR','PD'"
  }
}

variable "tags" {
  description = "default tags"
  type        = map(string)
  default = {
    "env" = "NP"
  }
}

variable "vpc_name" {
  description = "vpc name"
  type        = string
  default     = "VPC_BY_TF"

  validation {
    condition     = length(var.vpc_name) <= 10
    error_message = "VPC name must not exceed 10 characters."
  }

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.vpc_name))
    error_message = "VPC name should contain only alphanumeric characters, hyphens, and underscores."
  }
}

variable "cidr_block" {
  description = "IPv4 CIDR block for the VPC. Supported prefix lengths are /16 through /28."
  type        = string

  validation {
    condition = try(
      can(cidrnetmask(var.cidr_block)) &&
      tonumber(split("/", var.cidr_block)[1]) >= 16 &&
      tonumber(split("/", var.cidr_block)[1]) <= 28,
      false
    )

    error_message = "VPC CIDR must be a valid IPv4 CIDR block with a prefix length between /16 and /28."
  }
}

variable "enable_dns_hostnames" {
  description = "dns hostname enable"
  type        = bool
  default     = false
}


variable "public_subnets" {
  description = "List of public subnets with availability zone and IPv4 CIDR block."

  type = list(object({
    availability_zone = string
    cidr_block        = string
  }))

  default  = []
  nullable = false

  # Validate IPv4 CIDR and subnet size.
  validation {
    condition = alltrue([
      for subnet in var.public_subnets :
      try(
        can(cidrnetmask(subnet.cidr_block)) &&
        tonumber(split("/", subnet.cidr_block)[1]) >= 16 &&
        tonumber(split("/", subnet.cidr_block)[1]) <= 28,
        false
      )
    ])

    error_message = "Each public subnet must have a valid IPv4 CIDR with a prefix length between /16 and /28."
  }

  # Prevent duplicate availability zones.
  validation {
    condition = length(var.public_subnets) == length(distinct([
      for subnet in var.public_subnets :
      subnet.availability_zone
    ]))

    error_message = "Duplicate availability zones are not allowed in public_subnets."
  }

  # Validate availability zone and region consistency.
  validation {
    condition = alltrue([
      for subnet in var.public_subnets :
      try(
        startswith(subnet.availability_zone, var.region) &&
        can(regex(
          "^[a-z]$|^-[a-z0-9-]+$",
          substr(
            subnet.availability_zone,
            length(var.region),
            -1
          )
        )),
        false
      )
    ])

    error_message = "All public subnet availability zones must belong to the configured AWS region."
  }
}

variable "private_dns_hostname_type_on_launch" {
  description = "Private host name on launch"
  type        = string
  default     = "ip-name"
}

variable "map_public_ip_on_launch" {
  description = "Public IP on launch"
  type        = bool
  default     = false
}

variable "private_subnets" {
  description = "List of private subnets with availability zone and IPv4 CIDR block."

  type = list(object({
    availability_zone = string
    cidr_block        = string
  }))

  default  = []
  nullable = false

  # Validate IPv4 CIDR and subnet size.
  validation {
    condition = alltrue([
      for subnet in var.private_subnets :
      try(
        can(cidrnetmask(subnet.cidr_block)) &&
        tonumber(split("/", subnet.cidr_block)[1]) >= 16 &&
        tonumber(split("/", subnet.cidr_block)[1]) <= 28,
        false
      )
    ])

    error_message = "Each private subnet must have a valid IPv4 CIDR with a prefix length between /16 and /28."
  }

  # Prevent duplicate availability zones.
  validation {
    condition = length(var.private_subnets) == length(distinct([
      for subnet in var.private_subnets :
      subnet.availability_zone
    ]))

    error_message = "Duplicate availability zones are not allowed in private_subnets."
  }

  # Validate availability zone and region consistency.
  validation {
    condition = alltrue([
      for subnet in var.private_subnets :
      try(
        startswith(subnet.availability_zone, var.region) &&
        can(regex(
          "^[a-z]$|^-[a-z0-9-]+$",
          substr(
            subnet.availability_zone,
            length(var.region),
            -1
          )
        )),
        false
      )
    ])

    error_message = "All private subnet availability zones must belong to the configured AWS region."
  }
}

#-------------------------------------------- NAT Gateway ---------------------------------------------#
variable "nat_gateway_mode" {
  description = "NAT gateway deployment mode. Supported values are none, single and per_az. If null, legacy NAT gateway variables are used."
  type        = string
  default     = null
  nullable    = true

  # Validate supported NAT gateway modes.
  validation {
    condition = var.nat_gateway_mode == null ? true : contains(
      ["none", "single", "per_az"],
      var.nat_gateway_mode
    )

    error_message = "nat_gateway_mode must be none, single or per_az."
  }

  # Validate public subnet availability.
  validation {
    condition = (
      (
        var.nat_gateway_mode != null
        ? var.nat_gateway_mode
        : (
          var.create_nat_gateway
          ? (var.single_nat_gateway ? "single" : "per_az")
          : "none"
        )
      ) == "none" ||
      length(var.public_subnets) > 0
    )

    error_message = "At least one public subnet is required when using zonal NAT gateways."
  }

  # Validate private and public subnet AZ mapping.
  validation {
    condition = (
      (
        var.nat_gateway_mode != null
        ? var.nat_gateway_mode
        : (
          var.create_nat_gateway
          ? (var.single_nat_gateway ? "single" : "per_az")
          : "none"
        )
      ) != "per_az" ||
      alltrue([
        for subnet in var.private_subnets :
        contains(
          [
            for public_subnet in var.public_subnets :
            public_subnet.availability_zone
          ],
          subnet.availability_zone
        )
      ])
    )

    error_message = "Each private subnet AZ must have a corresponding public subnet AZ when using per_az NAT mode."
  }
}

variable "create_nat_gateway" {
  description = "Legacy input. Enable NAT gateway creation. Ignored when nat_gateway_mode is explicitly configured."
  type        = bool
  default     = false
  nullable    = false
}

variable "single_nat_gateway" {
  description = "Legacy input. Create a single NAT gateway instead of one NAT gateway per public subnet AZ. Ignored when nat_gateway_mode is explicitly configured."
  type        = bool
  default     = true
  nullable    = false
}

# variable "create_nat_gateway" {
#   description = "Enable NAT gateway creation for private subnet internet connectivity."
#   type        = bool
#   default     = false
#   nullable    = false

#   validation {
#     condition = (
#       !var.create_nat_gateway ||
#       length(var.public_subnets) > 0
#     )

#     error_message = "At least one public subnet is required when NAT gateway is enabled."
#   }

#   validation {
#     condition = (
#       !var.create_nat_gateway ||
#       var.single_nat_gateway ||
#       alltrue([
#         for subnet in var.private_subnets :
#         contains(
#           [
#             for public_subnet in var.public_subnets :
#             public_subnet.availability_zone
#           ],
#           subnet.availability_zone
#         )
#       ])
#     )

#     error_message = "Each private subnet AZ must have a corresponding public subnet AZ when single_nat_gateway is false."
#   }
# }

# variable "single_nat_gateway" {
#   description = "Use a single NAT gateway for all private subnets. If false, create one NAT gateway per public subnet AZ."
#   type        = bool
#   default     = true
#   nullable    = false
# }

variable "required_tag_keys" {
  description = "Additional tag keys that must be present in the effective VPC tags with non-empty values."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for key in var.required_tag_keys :
      length(trimspace(key)) > 0
    ])

    error_message = "Required tag keys must not be empty."
  }
}