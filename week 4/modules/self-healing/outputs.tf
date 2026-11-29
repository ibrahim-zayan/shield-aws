output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "ssh_lambda_name" {
  value = aws_lambda_function.ssh.function_name
}
