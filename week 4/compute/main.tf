data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = var.foundation_state_key
    region = var.state_region
  }
}

locals {
  f = data.terraform_remote_state.foundation.outputs
}

module "primary_compute" {
  source = "../modules/compute"
  name   = "${var.project}-primary"

  vpc_id                = local.f.primary_vpc_id
  public_subnet_ids     = local.f.primary_public_subnet_ids
  app_subnet_ids        = local.f.primary_app_subnet_ids
  alb_security_group_id = local.f.primary_alb_security_group_id
  app_security_group_id = local.f.primary_app_security_group_id
  instance_profile_name = local.f.ec2_ssm_instance_profile_name

  asg_min       = var.primary_asg.min
  asg_desired   = var.primary_asg.desired
  asg_max       = var.primary_asg.max
  instance_type = var.instance_type
  tags          = { Role = "primary" }

  providers = { aws = aws }
}

module "standby_compute" {
  source = "../modules/compute"
  name   = "${var.project}-standby"

  vpc_id                = local.f.standby_vpc_id
  public_subnet_ids     = local.f.standby_public_subnet_ids
  app_subnet_ids        = local.f.standby_app_subnet_ids
  alb_security_group_id = local.f.standby_alb_security_group_id
  app_security_group_id = local.f.standby_app_security_group_id
  instance_profile_name = local.f.ec2_ssm_instance_profile_name

  asg_min       = var.standby_asg.min
  asg_desired   = var.standby_asg.desired
  asg_max       = var.standby_asg.max
  instance_type = var.instance_type
  tags          = { Role = "standby" }

  providers = { aws = aws.standby }
}
