# AWS VPC Terraform Module

Reusable IPv4 networking module with public and private subnets, route tables and configurable NAT gateways.

[Source repository](https://github.com/CHERUKURIPRAVEEN/aws-vpc-module) · [Version tags](https://github.com/CHERUKURIPRAVEEN/aws-vpc-module/tags)

## Features

- Public and private subnets keyed by availability zone.
- Internet gateway, shared public route table and private route tables per AZ.
- NAT modes: none, single, per_az, plus legacy compatibility.
- Default VPC security group with empty ingress and egress.
- Mandatory tags and AZ-specific private route table names.

## Requirements

| Dependency | Version |
| --- | --- |
| Terraform | `1.12.2` |
| hashicorp/aws | `6.42.0` |

Configure AWS authentication in the calling environment using an authorized role or AWS IAM Identity Center profile. Keep credentials out of Terraform files. The example uses `master` to match the documented source; pin a tested Git tag or commit for production.

## Usage

```hcl
provider "aws" {
  region = "us-east-1"
}

module "vpc" {
  source = "git::https://github.com/CHERUKURIPRAVEEN/aws-vpc-module.git?ref=master"

  application      = "KUBE"
  application_code = "K8S"
  environment      = "Dev"
  environment_code = "A1"
  project          = "K8S"
  owner            = "infra@veen.com"
  app_owner        = "apps@veen.com"
  description      = "Kubernetes development infrastructure"
  region           = "us-east-1"
  tags             = { env = "NP" }
  vpc_name             = "DEV-K8S-VPC"
  cidr_block           = "10.18.0.0/16"
  enable_dns_hostnames = true
  public_subnets = [
    { availability_zone = "us-east-1a", cidr_block = "10.18.1.0/24" },
    { availability_zone = "us-east-1b", cidr_block = "10.18.2.0/24" }
  ]
  private_subnets = [
    { availability_zone = "us-east-1a", cidr_block = "10.18.10.0/24" },
    { availability_zone = "us-east-1b", cidr_block = "10.18.11.0/24" }
  ]
  nat_gateway_mode = "single"
}
```

All example values are illustrative; replace them with values appropriate to your AWS account.

## Common inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `region` | `string` | `us-east-1` | AWS region input; keep the caller provider in the same region. |
| `application` | `string` | Required | Application label, maximum 7 characters. |
| `application_code` | `string` | Required | Application identifier, maximum 3 characters. |
| `environment` | `string` | `Dev` | Dev, Qa, Stage, PreProd or Production. |
| `environment_code` | `string` | `A1` | Exactly two characters. |
| `project` | `string` | `""` | Project label, maximum 7 characters. |
| `owner` | `string` | Required | Owner email in the `@veen.com` domain. |
| `app_owner` | `string` | Required | Application owner email in the `@veen.com` domain. |
| `description` | `string` | Required | Purpose of the resources. Minimum 10 characters. |
| `tags` | `map(string)` | `{ env = "NP" }` | Additional tags; mandatory tags take precedence. |

## Module-specific inputs

| Name | Type | Default | Description |
| --- | --- | --- | --- |
| `vpc_name` | `string` | `VPC_BY_TF` | Up to 15 alphanumeric, hyphen or underscore characters. |
| `cidr_block` | `string` | Required | IPv4 VPC CIDR, /16–/28. |
| `enable_dns_hostnames` | `bool` | `false` | Enable VPC DNS hostnames. |
| `public_subnets` | `list(object)` | `[]` | Public subnet AZ and CIDR pairs. |
| `private_subnets` | `list(object)` | `[]` | Private subnet AZ and CIDR pairs. |
| `private_dns_hostname_type_on_launch` | `string` | `ip-name` | Subnet private DNS hostname type. |
| `map_public_ip_on_launch` | `bool` | `false` | Automatic public IP assignment for public subnets. |
| `nat_gateway_mode` | `string` | `null` | none, single, per_az; null selects legacy behavior. |
| `create_nat_gateway` | `bool` | `false` | Legacy NAT enable switch. |
| `single_nat_gateway` | `bool` | `true` | Legacy single NAT switch. |

## Outputs

| Name | Description |
| --- | --- |
| `vpc_id` | VPC ID |
| `public_subnets` | Map of AZ to public subnet ID |
| `private_subnets` | Map of AZ to private subnet ID |
| `nat_gateway_mode` | Effective NAT mode |
| `nat_gateway_count` | Number of NAT gateways |
| `nat_gateway_ids` | Map of AZ to NAT gateway ID |
| `nat_gateway_public_ips` | Map of AZ to NAT public IP |
| `private_nat_routes` | Map of private route AZ to NAT gateway AZ |

## Resources managed

- VPC and default security group management.
- Public/private subnets and route table associations.
- Internet gateway and public default route.
- Public/private route tables, optional Elastic IPs, NAT gateways and private NAT routes.

## Configuration and operational notes

### NAT gateway modes

| Mode | Behavior | Considerations |
| --- | --- | --- |
| `none` | No NAT gateways or private NAT default routes | No internet egress through NAT |
| `single` | NAT gateway in first public subnet; all private route tables use it | Lower gateway count, cross-AZ charges and shared AZ failure dependency |
| `per_az` | NAT in public subnet AZs that have private subnets; local private routes | Higher gateway count, AZ-local egress |
| `null` | Legacy flags determine mode | Legacy per-AZ behavior creates NAT in all public subnet AZs |

Explicit mode overrides both legacy flags. NAT requires public subnets; per-AZ mode requires a matching public subnet for each private subnet AZ. NAT gateways and public IPv4 addresses can incur charges. Changing modes may replace or delete resources; review the plan.

### Subnet and naming rules

Each subnet object has `availability_zone` and `cidr_block` strings. Use unique AZs within each subnet list, non-overlapping CIDRs within the VPC range, and actual AZs in the caller region. The module checks CIDR prefix length and AZ format/region consistency; this does not guarantee AWS availability or non-overlap.

| Resource | Name pattern (uppercase) |
| --- | --- |
| VPC | `<VPC_NAME>` |
| Public subnet | `<VPC_ID>-SUBNET-PUBLIC-<AZ>` |
| Private subnet | `<VPC_ID>-SUBNET-PRIVATE-<AZ>` |
| Public route table | `<VPC_ID>-PUBLIC-ROUTE-TABLE` |
| Private route table | `<VPC_ID>-PRIVATE-ROUTE-TABLE-<AZ>` |

A public route does not automatically grant an instance a public IP. Attach workload-specific security groups; the default SG is intentionally restricted. The caller provider must match `region`, which is used for subnet validation. VPC flow logs and VPC endpoints are not created by this module.

## Tagging convention

Mandatory tags: `application`, `application_code`, `environment`, `environment_code`, `project`, `owner`, `app_owner`, `description`. For resources using the common tag merge, custom tags are applied first, mandatory tags next, and the generated `Name` last.  Set the `env` custom tag explicitly for production; it is not derived automatically from `environment`.

## Validation and deployment

Run from the calling root module directory with valid AWS credentials:

```bash
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

Optional static checks (install and configure the tools first):

```bash
tflint --init
tflint --recursive
checkov -d .
```

Review all changes before applying. Keep state protected and separated by environment. Test upgrades in non-production before promoting a version. These commands are guidance, not a claim that the example has been deployed or passed scans.

## Maintainer

Praveen Cherukuri · [GitHub](https://github.com/CHERUKURIPRAVEEN)
