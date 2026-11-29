# These feed Ibrahim's dns stack (terraform.tfvars)
output "primary_alb_dns_name" {
  value = module.primary_compute.alb_dns_name
}

output "primary_alb_zone_id" {
  value = module.primary_compute.alb_zone_id
}

output "standby_alb_dns_name" {
  value = module.standby_compute.alb_dns_name
}

output "standby_alb_zone_id" {
  value = module.standby_compute.alb_zone_id
}

# These feed the self-healing stack and the failover script
output "primary_asg_name" {
  value = module.primary_compute.asg_name
}

output "standby_asg_name" {
  value = module.standby_compute.asg_name
}

output "primary_alb_arn_suffix" {
  value = module.primary_compute.alb_arn_suffix
}

output "primary_target_group_arn_suffix" {
  value = module.primary_compute.target_group_arn_suffix
}

output "standby_alb_arn_suffix" {
  value = module.standby_compute.alb_arn_suffix
}

output "standby_target_group_arn_suffix" {
  value = module.standby_compute.target_group_arn_suffix
}
