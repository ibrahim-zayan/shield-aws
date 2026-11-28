provider "aws" {
  region              = var.primary_region
  allowed_account_ids = var.allowed_account_ids
  default_tags { tags = { Project = var.project, Week = "4", Layer = "data", ManagedBy = "Terraform" } }
}

provider "aws" {
  alias               = "standby"
  region              = var.standby_region
  allowed_account_ids = var.allowed_account_ids
  default_tags { tags = { Project = var.project, Week = "4", Layer = "data", Environment = "standby", ManagedBy = "Terraform" } }
}
