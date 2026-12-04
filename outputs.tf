output "primary_vault_arn" {
  value = aws_backup_vault.primary.arn
}

output "copy_vault_arn" {
  value = var.copy_enabled ? aws_backup_vault.copy[0].arn : null
}

output "plan_id" {
  value = aws_backup_plan.this.id
}

output "backup_role_arn" {
  value = aws_iam_role.backup.arn
}

output "sns_topic_arn" {
  value = aws_sns_topic.this.arn
}
