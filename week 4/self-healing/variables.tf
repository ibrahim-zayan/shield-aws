variable "project" {
  type    = string
  default = "shield-aws"
}

variable "allowed_account_ids" {
  type = list(string)
}

variable "primary_region" {
  type    = string
  default = "eu-north-1"
}

variable "standby_region" {
  type    = string
  default = "eu-west-1"
}

variable "state_bucket" {
  type = string
}

variable "state_region" {
  type    = string
  default = "eu-west-1"
}

variable "compute_state_key" {
  type    = string
  default = "week4/compute.tfstate"
}

variable "alert_email" {
  type    = string
  default = ""
}
