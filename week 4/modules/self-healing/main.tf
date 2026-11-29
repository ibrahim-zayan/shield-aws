data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ---------- SNS ----------
resource "aws_sns_topic" "alerts" {
  name = "${var.name}-alerts"
  tags = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ---------- CloudWatch alarms ----------
resource "aws_cloudwatch_metric_alarm" "unhealthy_hosts" {
  alarm_name          = "${var.name}-unhealthy-hosts"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  dimensions = {
    TargetGroup  = var.target_group_arn_suffix
    LoadBalancer = var.alb_arn_suffix
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "${var.name}-high-cpu"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 2
  threshold           = var.cpu_threshold
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  dimensions = {
    AutoScalingGroupName = var.asg_name
  }
  alarm_actions = [aws_sns_topic.alerts.arn]
  tags          = var.tags
}

# ---------- SSH remediation Lambda ----------
data "archive_file" "ssh" {
  type        = "zip"
  source_file = "${path.module}/lambda/ssh_remediation.py"
  output_path = "${path.module}/lambda/ssh_remediation.zip"
}

resource "aws_cloudwatch_log_group" "ssh" {
  name              = "/aws/lambda/${var.name}-ssh-remediation"
  retention_in_days = 14
  tags              = var.tags
}

resource "aws_iam_role" "ssh" {
  name = "${var.name}-ssh-remediation-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy" "ssh" {
  name = "${var.name}-ssh-remediation-policy"
  role = aws_iam_role.ssh.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "DescribeSecurityGroups"
        Effect   = "Allow"
        Action   = ["ec2:DescribeSecurityGroups", "ec2:DescribeSecurityGroupRules"]
        Resource = "*"
      },
      {
        Sid      = "RevokeOnlyOnOptedInGroups"
        Effect   = "Allow"
        Action   = ["ec2:RevokeSecurityGroupIngress"]
        Resource = "arn:aws:ec2:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:security-group/*"
        Condition = {
          StringEquals = { "ec2:ResourceTag/${var.opt_in_tag_key}" = var.opt_in_tag_value }
        }
      },
      {
        Sid      = "PublishAlerts"
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Sid      = "WriteLambdaLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.ssh.arn}:*"
      }
    ]
  })
}

resource "aws_lambda_function" "ssh" {
  function_name    = "${var.name}-ssh-remediation"
  role             = aws_iam_role.ssh.arn
  runtime          = "python3.12"
  handler          = "ssh_remediation.handler"
  filename         = data.archive_file.ssh.output_path
  source_code_hash = data.archive_file.ssh.output_base64sha256
  timeout          = 30

  environment {
    variables = {
      OPT_IN_TAG_KEY   = var.opt_in_tag_key
      OPT_IN_TAG_VALUE = var.opt_in_tag_value
      SNS_TOPIC_ARN    = aws_sns_topic.alerts.arn
    }
  }

  depends_on = [aws_cloudwatch_log_group.ssh]
  tags       = var.tags
}

# ---------- EventBridge: CloudTrail fast path ----------
resource "aws_cloudwatch_event_rule" "ssh_cloudtrail" {
  name        = "${var.name}-sg-ingress-added"
  description = "Security group ingress rule added (CloudTrail fast path)"
  event_pattern = jsonencode({
    source        = ["aws.ec2"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource = ["ec2.amazonaws.com"]
      eventName   = ["AuthorizeSecurityGroupIngress"]
    }
  })
  tags = var.tags
}

resource "aws_cloudwatch_event_target" "ssh_cloudtrail" {
  rule = aws_cloudwatch_event_rule.ssh_cloudtrail.name
  arn  = aws_lambda_function.ssh.arn
}

resource "aws_lambda_permission" "ssh_cloudtrail" {
  statement_id  = "AllowEventBridgeCloudTrail"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ssh.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.ssh_cloudtrail.arn
}

# ---------- EventBridge: AWS Config path (optional) ----------
resource "aws_cloudwatch_event_rule" "ssh_config" {
  count       = var.enable_config_path ? 1 : 0
  name        = "${var.name}-ssh-config-noncompliant"
  description = "AWS Config restricted-ssh became NON_COMPLIANT"
  event_pattern = jsonencode({
    source        = ["aws.config"]
    "detail-type" = ["Config Rules Compliance Change"]
    detail = {
      configRuleName = [var.config_rule_name]
      resourceType   = ["AWS::EC2::SecurityGroup"]
      newEvaluationResult = {
        complianceType = ["NON_COMPLIANT"]
      }
    }
  })
  tags = var.tags
}

resource "aws_cloudwatch_event_target" "ssh_config" {
  count = var.enable_config_path ? 1 : 0
  rule  = aws_cloudwatch_event_rule.ssh_config[0].name
  arn   = aws_lambda_function.ssh.arn
}

resource "aws_lambda_permission" "ssh_config" {
  count         = var.enable_config_path ? 1 : 0
  statement_id  = "AllowEventBridgeConfig"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ssh.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.ssh_config[0].arn
}
