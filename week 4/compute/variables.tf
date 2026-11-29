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

variable "state_bucket" {
  type        = string
  description = "Remote state bucket from the bootstrap stack."
}

variable "state_region" {
  type    = string
  default = "eu-west-1"
}

variable "foundation_state_key" {
  type    = string
  default = "week4/foundation.tfstate"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "primary_asg" {
  type = object({ min = number, desired = number, max = number })
  default = { min = 2, desired = 2, max = 4 }
}

variable "standby_asg" {
  type = object({ min = number, desired = number, max = number })
  default = { min = 1, desired = 1, max = 1 } # warm size; failover script scales to 2/2/4
}
