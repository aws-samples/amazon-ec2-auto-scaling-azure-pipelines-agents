output "auto_scaling_group" {
  description = "The name to the Auto Scaling group."
  value = aws_autoscaling_group.azure_dev_ops_agent_pool_asg.id
}

output "instance_profile_name" {
  description = "The name to the IAM instance profile."
  value = aws_iam_instance_profile.ssm_instance_profile.arn
}