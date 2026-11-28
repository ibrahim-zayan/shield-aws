variable "name" {
  type = string
}
variable "kms_key_arn" {
  type = string
}
variable "enable_lock" {
  type    = bool
  default = false
}
variable "min_retention_days" {
  type    = number
  default = 7
}
variable "tags" {
  type    = map(string)
  default = {}
}
