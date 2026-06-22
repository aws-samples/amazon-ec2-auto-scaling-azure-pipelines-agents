variable azure_dev_ops_agent_url_parameter_name {
  description = "(Required) The name of the String Systems Manager Parameter that contains the URL to download the Azure DevOps Build Agent."
  type = string
}

variable azure_dev_ops_pat_parameter_name {
  description = "(Required) The name of the SecureString Systems Manager Parameter that contains the Azure DevOps Agent personal access token (PAT)."
  type = string
}

variable azure_dev_ops_agent_pool_name {
  description = "(Required) pool name for the Azure DevOps Pipelines agents to join."
  type = string
}

variable azure_dev_ops_organization_url {
  description = "(Required) URL of the server. For example: https://dev.azure.com/myorganization or https://my-azure-devops-server/tfs."
  type = string
}

variable "ami_id_parameter_name" {
  description = <<-EOT
    Name of the AWS-managed SSM Public Parameter that resolves to the AMI ID for
    the EC2 instances. The variable holds only the parameter name (no
    `resolve:ssm:` prefix). Default is the latest Amazon Linux 2023 (x86_64)
    image. Override examples:
      Windows Server 2022:
        /aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base
      Amazon Linux 2023 arm64:
        /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64
  EOT
  type        = string
  default     = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

variable instance_type {
  description = "Amazon EC2 instance type for the instances"
  type = string
  default = "t3.medium"
}

variable subnets {
  description = "A list of subnets for the Auto Scaling group"
  type = list(string)
}

variable security_group {
  description = "List of Security Groups to add to EC2 instance"
  type = list(string)
}

variable schedule_scale_out_cron {
  description = "The cron expression to use for the scheduled scaling out event in UTC. For more information about this format, see http://crontab.org/."
  type = string
  default = "0 7 * * *"
}

variable scale_out_max_capacity {
  description = "The auto scaling Max Size when scale out."
  type = string
}

variable scale_out_min_capacity {
  description = "The auto scaling Min Size when scale out."
  type = string
}

variable scale_out_desired_capacity {
  description = "The auto scaling Desired Capacity when scale out."
  type = string
}

variable schedule_scale_in_cron {
  description = "The cron expression to use for the scheduled scale in event in UTC. For more information about this format, see http://crontab.org/."
  type = string
  default = "0 19 * * *"
}

variable scale_in_max_capacity {
  description = "The auto scaling Max Size when scale in."
  type = string
}

variable scale_in_min_capacity {
  description = "The auto scaling Min Size when scale in."
  type = string
}

variable scale_in_desired_capacity {
  description = "The auto scaling Desired Capacity when scale in."
  type = string
}

variable "namespace" {
  description = "Name prefix applied to resources created by this module."
  type        = string
  default     = "AzurePipelinesAgentsBlog"
}

variable "region" {
  description = "AWS region in which to deploy the Azure Pipelines agents stack. Defaults to the value of the AWS_REGION / AWS_DEFAULT_REGION environment variable when left null."
  type        = string
  default     = null
}