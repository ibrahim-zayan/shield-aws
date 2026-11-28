locals {
  is_replica = var.replicate_source_db != null
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db-subnets"
  subnet_ids = var.subnet_ids
  tags       = merge(var.tags, { Name = "${var.name}-db-subnets" })
}

resource "aws_db_instance" "this" {
  #checkov:skip=CKV_AWS_293:Controlled by var.deletion_protection; false by default so the demo can be cleaned up
  #checkov:skip=CKV_AWS_353:Performance Insights adds cost; not needed for the demo
  #checkov:skip=CKV_AWS_118:Enhanced monitoring adds cost; CloudWatch metrics and logs are enabled
  #checkov:skip=CKV_AWS_157:Primary uses var.multi_az; the standby replica is intentionally single-AZ (warm standby cost control)
  identifier     = "${var.name}-mysql"
  instance_class = var.instance_class

  # Replicas inherit engine, credentials and database name from the source.
  engine                      = local.is_replica ? null : "mysql"
  engine_version              = local.is_replica ? null : var.engine_version
  db_name                     = local.is_replica ? null : var.db_name
  username                    = local.is_replica ? null : var.username
  manage_master_user_password = local.is_replica ? null : true
  master_user_secret_kms_key_id = local.is_replica ? null : var.kms_key_arn
  replicate_source_db         = var.replicate_source_db

  allocated_storage     = local.is_replica ? null : 20
  max_allocated_storage = 50
  storage_type          = "gp3"
  storage_encrypted     = true
  kms_key_id            = var.kms_key_arn

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false
  multi_az               = var.multi_az

  # > 0 enables automated backups and point-in-time recovery (PITR).
  backup_retention_period = var.backup_retention_period
  backup_window           = "01:00-02:00"
  copy_tags_to_snapshot   = true

  iam_database_authentication_enabled = true
  auto_minor_version_upgrade          = true
  enabled_cloudwatch_logs_exports     = ["error", "slowquery"]

  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-mysql-final"

  tags = merge(var.tags, { Name = "${var.name}-mysql" })
}
