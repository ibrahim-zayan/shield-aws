data "terraform_remote_state" "compute" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = var.compute_state_key
    region = var.state_region
  }
}

locals {
  c = data.terraform_remote_state.compute.outputs
}

module "primary_self_healing" {
  source = "../modules/self-healing"
  name   = "${var.project}-primary"

  asg_name                = local.c.primary_asg_name
  alb_arn_suffix          = local.c.primary_alb_arn_suffix
  target_group_arn_suffix = local.c.primary_target_group_arn_suffix
  alert_email             = var.alert_email
  tags                    = { Role = "primary" }

  providers = { aws = aws }
}

module "standby_self_healing" {
  source = "../modules/self-healing"
  name   = "${var.project}-standby"

  asg_name                = local.c.standby_asg_name
  alb_arn_suffix          = local.c.standby_alb_arn_suffix
  target_group_arn_suffix = local.c.standby_target_group_arn_suffix
  alert_email             = var.alert_email
  tags                    = { Role = "standby" }

  providers = { aws = aws.standby }
}
