variable "name" {
  type = string
}

variable "asg_name" {
  type = string
}

variable "alb_arn_suffix" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "alert_email" {
  type    = string
  default = ""
}

variable "cpu_threshold" {
  type    = number
  default = 70
}

variable "opt_in_tag_key" {
  type    = string
  default = "AutoRemediate"
}

variable "opt_in_tag_value" {
  type    = string
  default = "true"
}

# Config path needs an AWS Config recorder + the restricted-ssh rule (not created here)
variable "enable_config_path" {
  type    = bool
  default = false
}

variable "config_rule_name" {
  type    = string
  default = "restricted-ssh"
}

variable "tags" {
  type    = map(string)
  default = {}
}
