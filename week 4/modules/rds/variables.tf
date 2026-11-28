variable "name" {
  type = string
}
variable "subnet_ids" {
  type = list(string)
}
variable "security_group_ids" {
  type = list(string)
}
variable "kms_key_arn" {
  type = string
}
variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}
variable "engine_version" {
  type    = string
  default = "8.4"
}
variable "multi_az" {
  type    = bool
  default = false
}
variable "backup_retention_period" {
  type    = number
  default = 7
}
variable "deletion_protection" {
  type    = bool
  default = false
}
variable "skip_final_snapshot" {
  type    = bool
  default = true
}
variable "replicate_source_db" {
  type        = string
  default     = null
  description = "ARN of the source instance. Set it to create a cross-region read replica."
}
variable "db_name" {
  type    = string
  default = "appdb"
}
variable "username" {
  type    = string
  default = "admin"
}
variable "tags" {
  type    = map(string)
  default = {}
}
