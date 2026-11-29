output "primary_sns_topic_arn" {
  value = module.primary_self_healing.sns_topic_arn
}

output "standby_sns_topic_arn" {
  value = module.standby_self_healing.sns_topic_arn
}

output "primary_ssh_lambda_name" {
  value = module.primary_self_healing.ssh_lambda_name
}
