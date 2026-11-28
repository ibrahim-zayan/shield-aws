variable "name" {
  type = string
}
variable "vault_name" {
  type = string
}
variable "copy_destination_vault_arn" {
  type = string
}
variable "retention_days" {
  type    = number
  default = 35
}
variable "copy_retention_days" {
  type    = number
  default = 35
}
variable "schedule" {
  type    = string
  default = "cron(0 3 * * ? *)"
}
variable "tag_key" {
  type    = string
  default = "Backup"
}
variable "tag_value" {
  type    = string
  default = "true"
}
variable "tags" {
  type    = map(string)
  default = {}
}
