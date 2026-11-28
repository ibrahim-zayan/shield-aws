# Network and security IDs come from the foundation stack (week4/foundation.tfstate).
data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = var.foundation_state_key
    region = var.state_region
  }
}

locals {
  f = data.terraform_remote_state.foundation.outputs
}

# ---------------- KMS ----------------
module "kms_primary" {
  source      = "../modules/kms"
  providers   = { aws = aws }
  alias_name  = "${var.project}-primary-data"
  description = "SHIELD primary data key (RDS, S3, Backup)"
  tags        = { Environment = "primary" }
}

module "kms_standby" {
  source      = "../modules/kms"
  providers   = { aws = aws.standby }
  alias_name  = "${var.project}-standby-data"
  description = "SHIELD standby data key (replica, S3 replica, Backup copy)"
  tags        = { Environment = "standby" }
}

# ---------------- RDS ----------------
module "rds_primary" {
  source                  = "../modules/rds"
  providers               = { aws = aws }
  name                    = "${var.project}-primary"
  subnet_ids              = local.f.primary_database_subnet_ids
  security_group_ids      = [local.f.primary_database_security_group_id]
  kms_key_arn             = module.kms_primary.key_arn
  instance_class          = var.db_instance_class
  engine_version          = var.db_engine_version
  multi_az                = var.db_multi_az
  backup_retention_period = var.db_backup_retention_days
  deletion_protection     = var.db_deletion_protection
  skip_final_snapshot     = var.db_skip_final_snapshot
  # AWS Backup selects resources by this tag.
  tags = { Environment = "primary", Backup = "true" }
}

module "rds_replica" {
  count                   = var.create_replica ? 1 : 0
  source                  = "../modules/rds"
  providers               = { aws = aws.standby }
  name                    = "${var.project}-standby"
  subnet_ids              = local.f.standby_database_subnet_ids
  security_group_ids      = [local.f.standby_database_security_group_id]
  kms_key_arn             = module.kms_standby.key_arn
  instance_class          = var.db_instance_class
  multi_az                = false
  backup_retention_period = var.db_backup_retention_days
  deletion_protection     = var.db_deletion_protection
  skip_final_snapshot     = var.db_skip_final_snapshot
  replicate_source_db     = module.rds_primary.arn
  tags                    = { Environment = "standby" }
}

# ---------------- S3 (primary -> standby replication) ----------------
module "s3_standby" {
  source      = "../modules/s3_data"
  providers   = { aws = aws.standby }
  bucket_name = var.standby_data_bucket_name
  kms_key_arn = module.kms_standby.key_arn
  tags        = { Environment = "standby" }
}

module "s3_primary" {
  source      = "../modules/s3_data"
  providers   = { aws = aws }
  bucket_name = var.primary_data_bucket_name
  kms_key_arn = module.kms_primary.key_arn
  replication_destination = {
    bucket_arn  = module.s3_standby.bucket_arn
    kms_key_arn = module.kms_standby.key_arn
  }
  tags = { Environment = "primary" }
}

# ---------------- AWS Backup ----------------
module "backup_vault_standby" {
  source             = "../modules/backup_vault"
  providers          = { aws = aws.standby }
  name               = "${var.project}-standby-vault"
  kms_key_arn        = module.kms_standby.key_arn
  enable_lock        = var.enable_vault_lock
  min_retention_days = var.vault_lock_min_retention_days
  tags               = { Environment = "standby" }
}

module "backup_vault_primary" {
  source             = "../modules/backup_vault"
  providers          = { aws = aws }
  name               = "${var.project}-primary-vault"
  kms_key_arn        = module.kms_primary.key_arn
  enable_lock        = var.enable_vault_lock
  min_retention_days = var.vault_lock_min_retention_days
  tags               = { Environment = "primary" }
}

module "backup_plan" {
  source                     = "../modules/backup_plan"
  providers                  = { aws = aws }
  name                       = var.project
  vault_name                 = module.backup_vault_primary.name
  copy_destination_vault_arn = module.backup_vault_standby.arn
  retention_days             = var.backup_retention_days
  copy_retention_days        = var.backup_copy_retention_days
  tags                       = { Environment = "primary" }
}
