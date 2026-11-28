resource "aws_backup_vault" "this" {
  name        = var.name
  kms_key_arn = var.kms_key_arn
  tags        = var.tags
}

# Governance mode: changeable_for_days is intentionally NOT set
# (setting it would switch the lock to compliance mode, which cannot be undone).
resource "aws_backup_vault_lock_configuration" "this" {
  count              = var.enable_lock ? 1 : 0
  backup_vault_name  = aws_backup_vault.this.name
  min_retention_days = var.min_retention_days
}
