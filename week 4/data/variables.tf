variable "project" {
  type    = string
  default = "shield-aws"
}
variable "allowed_account_ids" {
  type        = list(string)
  description = "Set to the approved AWS account ID(s)."
}
variable "primary_region" {
  type    = string
  default = "eu-north-1"
}
variable "standby_region" {
  type    = string
  default = "eu-west-1"
}

# ---- foundation remote state (written by the network/security stack) ----
variable "state_bucket_name" {
  type        = string
  description = "Terraform state bucket created by the bootstrap stack."
}
variable "state_region" {
  type    = string
  default = "eu-west-1"
}
variable "foundation_state_key" {
  type    = string
  default = "week4/foundation.tfstate"
}

# ---- RDS ----
variable "db_engine_version" {
  type    = string
  default = "8.4"
}
variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}
variable "db_multi_az" {
  type    = bool
  default = true
}
variable "db_backup_retention_days" {
  type        = number
  default     = 7
  description = "Must be > 0 for point-in-time recovery. The AWS Free Plan may only allow 1."
}
variable "db_deletion_protection" {
  type    = bool
  default = false
}
variable "db_skip_final_snapshot" {
  type    = bool
  default = true
}
variable "create_replica" {
  type    = bool
  default = true
}

# ---- S3 ----
variable "primary_data_bucket_name" {
  type = string
}
variable "standby_data_bucket_name" {
  type = string
}

# ---- AWS Backup ----
variable "backup_retention_days" {
  type    = number
  default = 35
}
variable "backup_copy_retention_days" {
  type    = number
  default = 35
}
variable "enable_vault_lock" {
  type        = bool
  default     = true
  description = "Governance-mode Vault Lock (no changeable_for_days, so it can still be removed by a privileged user)."
}
variable "vault_lock_min_retention_days" {
  type    = number
  default = 7
}
