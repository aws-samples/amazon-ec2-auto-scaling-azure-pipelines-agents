# This is the main file to add resources

# Basic lookups for current account, region, and partition.
data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}

# Resolve the AMI ID dynamically from an AWS-managed SSM Public Parameter.
# The default value of var.ami_id_parameter_name points to the latest
# Amazon Linux 2023 (x86_64) image. Override the variable to use Windows
# Server, arm64, or any other published public parameter. Using a public
# parameter ensures every `terraform apply` picks up the most recent AMI
# without pinning an AMI ID into state.
data "aws_ssm_parameter" "ami" {
  name = var.ami_id_parameter_name
}

# AWS-managed policy granting the SSM Agent the permissions it needs
# (including ssmmessages:* and ssm:UpdateInstanceInformation) so the EC2
# instances can register with Systems Manager.
data "aws_iam_policy" "ssm_managed" {
  name = "AmazonSSMManagedInstanceCore"
}

# Trust policy for EC2 service principal (used by the instance profile role).
data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

# Trust policy for SSM service principal (used by the SSM Automation role).
data "aws_iam_policy_document" "ssm_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["ssm.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

# Trust policy for EventBridge service principal (used by the EventBridge rule role).
data "aws_iam_policy_document" "events_assume_role" {
  statement {
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    actions = ["sts:AssumeRole"]
  }
}

resource "random_id" "id" {
  byte_length = 8
}

# IAM role assumed by EventBridge rules to start SSM Automation runbooks.
resource "aws_iam_role" "event_bridge_rule_role" {
  name_prefix           = var.namespace
  assume_role_policy    = data.aws_iam_policy_document.events_assume_role.json
  force_detach_policies = true
}

resource "aws_iam_role_policy" "event_bridge_start_ssm_automation" {
  name = "Start-SSM-Automation-Policy"
  role = aws_iam_role.event_bridge_rule_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:StartAutomationExecution"
        ]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:document/${aws_ssm_document.azure_pipeline_scale_out.name}",
          "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:document/${aws_ssm_document.azure_pipeline_scale_in.name}",
          "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:automation-execution/*"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy" "event_bridge_pass_role" {
  name = "Pass-Role-SSM-Automation-Policy"
  role = aws_iam_role.event_bridge_rule_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "iam:PassRole"
        ]
        Resource = [
          aws_iam_role.aws_systems_manager_automation_role.arn
        ]
      }
    ]
  })
}

# IAM role assumed by SSM Automation runbooks during scale-in / scale-out.
resource "aws_iam_role" "aws_systems_manager_automation_role" {
  name_prefix           = var.namespace
  assume_role_policy    = data.aws_iam_policy_document.ssm_assume_role.json
  force_detach_policies = true
}

resource "aws_iam_role_policy" "ssm_automation_policy" {
  name = "SSM-Automation-Policy"
  role = aws_iam_role.aws_systems_manager_automation_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:DescribeInstanceInformation",
          "ssm:ListCommands",
          "ssm:ListCommandInvocations"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ssm:SendCommand"
        ]
        Resource = [
          "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}::document/AWS-RunPowerShellScript",
          "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.name}::document/AWS-RunShellScript"
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:SendCommand"]
        Resource = "arn:${data.aws_partition.current.partition}:ec2:*:*:instance/*"
      }
    ]
  })
}

# Allows the SSM Automation runbooks to resume the ASG lifecycle hook after
# the agent install / uninstall step completes. Without this, scale events
# stall at Pending:Wait or Terminating:Wait.
resource "aws_iam_role_policy" "ssm_automation_complete_lifecycle" {
  name = "SSM-Automation-Permission-to-CompleteLifecycle-Policy"
  role = aws_iam_role.aws_systems_manager_automation_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["autoscaling:CompleteLifecycleAction"]
        Resource = "arn:${data.aws_partition.current.partition}:autoscaling:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:autoScalingGroup:*:autoScalingGroupName/${aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name}"
      }
    ]
  })
}

# IAM role attached to the Azure DevOps agent EC2 instances via the instance
# profile. AmazonSSMManagedInstanceCore covers ssm:UpdateInstanceInformation,
# ssmmessages:*, and the s3 / kms permissions the SSM Agent needs.
resource "aws_iam_role" "ssm_instance_profile_role" {
  name_prefix        = var.namespace
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ssm_instance_profile_managed_core" {
  role       = aws_iam_role.ssm_instance_profile_role.name
  policy_arn = data.aws_iam_policy.ssm_managed.arn
}

resource "aws_iam_instance_profile" "ssm_instance_profile" {
  name = "ssm_instance_profile-${random_id.id.hex}"
  role = aws_iam_role.ssm_instance_profile_role.name
}

resource "aws_launch_template" "azure_dev_ops_agent_pool_asg_launch_template" {
  name_prefix   = var.namespace
  image_id      = data.aws_ssm_parameter.ami.value
  instance_type = var.instance_type
  iam_instance_profile {
    arn = aws_iam_instance_profile.ssm_instance_profile.arn
  }
  vpc_security_group_ids = var.security_group
  ebs_optimized          = true
  block_device_mappings {
    ebs {
      volume_size           = 50
      volume_type           = "gp3"
      delete_on_termination = true
    }
    device_name = "/dev/sda1"
  }
  tag_specifications {
    resource_type = "instance"
    tags = {
      AzurePoolName = var.azure_dev_ops_agent_pool_name
      Name          = "AzurePipelinesAgents"
    }
  }
}

resource "aws_autoscaling_group" "azure_dev_ops_agent_pool_asg" {
  name_prefix         = var.namespace
  desired_capacity    = 1
  max_size            = var.scale_in_max_capacity
  min_size            = 1
  vpc_zone_identifier = var.subnets

  launch_template {
    id      = aws_launch_template.azure_dev_ops_agent_pool_asg_launch_template.id
    version = "$Latest"
  }
  depends_on = [aws_ssm_document.azure_pipeline_scale_out]
}

resource "aws_autoscaling_lifecycle_hook" "LifeCycleHookScaleIn" {
  autoscaling_group_name = aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name
  name                   = "LifeCycleHookScaleIn"
  default_result         = "ABANDON"
  lifecycle_transition   = "autoscaling:EC2_INSTANCE_TERMINATING"
}

resource "aws_autoscaling_lifecycle_hook" "LifeCycleHookScaleOut" {
  autoscaling_group_name = aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name
  name                   = "LifeCycleHookScaleOut"
  default_result         = "ABANDON"
  lifecycle_transition   = "autoscaling:EC2_INSTANCE_LAUNCHING"
}

resource "aws_ssm_document" "azure_pipeline_scale_in" {
  name            = "azure_pipeline_scale_in-${random_id.id.hex}"
  document_type   = "Automation"
  document_format = "YAML"
  content         = file("${path.root}/templatefiles/azure_pipeline_scale_in.yml")
}

resource "aws_ssm_document" "azure_pipeline_scale_out" {
  name            = "azure_pipeline_scale_out-${random_id.id.hex}"
  document_type   = "Automation"
  document_format = "YAML"
  content         = file("${path.root}/templatefiles/azure_pipeline_scale_out.yml")
}

resource "aws_autoscaling_schedule" "scheduled_action_out" {
  scheduled_action_name  = "scheduled_action_out-${random_id.id.hex}"
  min_size               = var.scale_out_min_capacity
  max_size               = var.scale_out_max_capacity
  desired_capacity       = var.scale_out_desired_capacity
  recurrence             = var.schedule_scale_out_cron
  autoscaling_group_name = aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name
}

resource "aws_autoscaling_schedule" "scheduled_action_in" {
  scheduled_action_name  = "scheduled_action_in-${random_id.id.hex}"
  min_size               = var.scale_in_min_capacity
  max_size               = var.scale_in_max_capacity
  desired_capacity       = var.scale_in_desired_capacity
  recurrence             = var.schedule_scale_in_cron
  autoscaling_group_name = aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name
}

resource "aws_cloudwatch_event_rule" "event_bridge_rule_scale_in" {
  name_prefix = var.namespace
  description = "Amazon EventBridge rule that triggers the scale-in SSM Automation runbook when an instance enters Terminating:Wait."
  event_pattern = jsonencode({
    source = [
      "aws.autoscaling"
    ]
    detail-type = [
      "EC2 Instance-terminate Lifecycle Action"
    ]
    detail = {
      AutoScalingGroupName = [
        aws_autoscaling_group.azure_dev_ops_agent_pool_asg.id
      ]
    }
  })
}

resource "aws_cloudwatch_event_target" "event_bridge_target_scale_in" {
  arn      = replace("${aws_ssm_document.azure_pipeline_scale_in.arn}", "document/", "automation-definition/")
  rule     = aws_cloudwatch_event_rule.event_bridge_rule_scale_in.name
  role_arn = aws_iam_role.event_bridge_rule_role.arn
  input_transformer {
    input_paths = {
      instanceid = "$.detail.EC2InstanceId"
    }
    input_template = <<EOF
{
  "InstanceId":"[<instanceid>]",
  "ASGName":"${aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name}",
  "AgentToken":"${var.azure_dev_ops_pat_parameter_name}",
  "AutomationAssumeRole":"${aws_iam_role.aws_systems_manager_automation_role.arn}"
}
EOF
  }
}

resource "aws_cloudwatch_event_rule" "event_bridge_rule_scale_out" {
  name_prefix = var.namespace
  description = "Amazon EventBridge rule that triggers the scale-out SSM Automation runbook when an instance enters Pending:Wait."
  event_pattern = jsonencode({
    source = [
      "aws.autoscaling"
    ]
    detail-type = [
      "EC2 Instance-launch Lifecycle Action"
    ]
    detail = {
      AutoScalingGroupName = [
        aws_autoscaling_group.azure_dev_ops_agent_pool_asg.id
      ]
    }
  })
}

resource "aws_cloudwatch_event_target" "event_bridge_rule_scale_out" {
  arn      = replace("${aws_ssm_document.azure_pipeline_scale_out.arn}", "document/", "automation-definition/")
  rule     = aws_cloudwatch_event_rule.event_bridge_rule_scale_out.name
  role_arn = aws_iam_role.event_bridge_rule_role.arn
  input_transformer {
    input_paths = {
      instanceid = "$.detail.EC2InstanceId"
    }
    input_template = <<EOF
{
  "InstanceId" : "<instanceid>",
  "ASGName" : "${aws_autoscaling_group.azure_dev_ops_agent_pool_asg.name}",
  "AgentURL" : "${var.azure_dev_ops_agent_url_parameter_name}",
  "AgentToken" : "${var.azure_dev_ops_pat_parameter_name}",
  "AgentPool" : "${var.azure_dev_ops_agent_pool_name}",
  "OrganizationURL" : "${var.azure_dev_ops_organization_url}",
  "AutomationAssumeRole" : "${aws_iam_role.aws_systems_manager_automation_role.arn}"
}
EOF
  }
}
