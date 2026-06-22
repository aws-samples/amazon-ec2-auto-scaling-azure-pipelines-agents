# Terraform and AWS provider configuration.
#
# The AWS region is intentionally not hard-coded here. Set it through the
# AWS_REGION (or AWS_DEFAULT_REGION) environment variable, the active AWS
# profile, or by passing -var="region=..." on the command line.

terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Management = "Terraform"
      Blog       = "AzurePipelinesAgents"
    }
  }
}
