variable "bucket_name" {
  type = string
}
variable "kms_key_arn" {
  type = string
}
variable "force_destroy" {
  type    = bool
  default = false
}
variable "noncurrent_version_expiration_days" {
  type    = number
  default = 90
}
variable "replication_destination" {
  type = object({
    bucket_arn  = string
    kms_key_arn = string
  })
  default     = null
  description = "Set on the source bucket to replicate objects to the standby bucket."
}
variable "tags" {
  type    = map(string)
  default = {}
}
