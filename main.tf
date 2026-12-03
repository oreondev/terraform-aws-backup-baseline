terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = ">= 5.0"
      configuration_aliases = [aws.copy]
    }
  }
}

# ──────────────────────────────────────────────────────────────────────────────
# Vaults: a primary vault in this region and, when copy_enabled, a second vault in
# the region of the aws.copy provider (ideally in a separate backup account) so a
# compromised or deleted production account does not take its backups with it.
# ──────────────────────────────────────────────────────────────────────────────

resource "aws_backup_vault" "primary" {
  name        = var.name
  kms_key_arn = var.kms_key_arn
  tags        = var.tags
}

resource "aws_backup_vault_lock_configuration" "primary" {
  count               = var.vault_lock_enabled ? 1 : 0
  backup_vault_name   = aws_backup_vault.primary.name
  min_retention_days  = var.vault_lock_min_retention_days
  max_retention_days  = var.vault_lock_max_retention_days
  changeable_for_days = var.vault_lock_changeable_for_days
}

resource "aws_backup_vault" "copy" {
  count       = var.copy_enabled ? 1 : 0
  provider    = aws.copy
  name        = "${var.name}-copy"
  kms_key_arn = var.copy_kms_key_arn
  tags        = var.tags
}

resource "aws_backup_vault_lock_configuration" "copy" {
  count               = var.copy_enabled && var.vault_lock_enabled ? 1 : 0
  provider            = aws.copy
  backup_vault_name   = aws_backup_vault.copy[0].name
  min_retention_days  = var.vault_lock_min_retention_days
  max_retention_days  = var.vault_lock_max_retention_days
  changeable_for_days = var.vault_lock_changeable_for_days
}

# ──────────────────────────────────────────────────────────────────────────────
# Notifications: failed backup/copy jobs and completed/failed restores to SNS + email.
# ──────────────────────────────────────────────────────────────────────────────

# Encryption is optional because the publishing AWS service must be allowed to
# use the key, which only a customer managed key can grant. Set sns_kms_key_id.
#trivy:ignore:AWS-0095
resource "aws_sns_topic" "this" {
  name              = "${var.name}-backup-events"
  kms_master_key_id = var.sns_kms_key_id
  tags              = var.tags
}

data "aws_iam_policy_document" "sns" {
  statement {
    sid     = "AllowBackupToPublish"
    actions = ["SNS:Publish"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
    resources = [aws_sns_topic.this.arn]
  }
}

resource "aws_sns_topic_policy" "this" {
  arn    = aws_sns_topic.this.arn
  policy = data.aws_iam_policy_document.sns.json
}

resource "aws_sns_topic_subscription" "email" {
  for_each  = toset(var.notification_emails)
  topic_arn = aws_sns_topic.this.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_backup_vault_notifications" "primary" {
  backup_vault_name   = aws_backup_vault.primary.name
  sns_topic_arn       = aws_sns_topic.this.arn
  backup_vault_events = var.vault_events
}

# ──────────────────────────────────────────────────────────────────────────────
# IAM role AWS Backup assumes to back up and restore the selected resources.
# ──────────────────────────────────────────────────────────────────────────────

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["backup.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "backup" {
  name               = "${var.name}-backup-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "backup" {
  for_each = toset(concat([
    "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup",
    "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores",
    ], var.include_s3 ? [
    "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Backup",
    "arn:aws:iam::aws:policy/AWSBackupServiceRolePolicyForS3Restore",
  ] : []))
  role       = aws_iam_role.backup.name
  policy_arn = each.value
}

# ──────────────────────────────────────────────────────────────────────────────
# Plan: daily (with cross-region/account copy), weekly, optional monthly to cold storage.
# ──────────────────────────────────────────────────────────────────────────────

resource "aws_backup_plan" "this" {
  name = var.name

  rule {
    rule_name         = "daily"
    target_vault_name = aws_backup_vault.primary.name
    schedule          = var.daily_schedule
    start_window      = 60
    completion_window = 360

    lifecycle {
      delete_after = var.daily_retention_days
    }

    dynamic "copy_action" {
      for_each = var.copy_enabled ? [1] : []
      content {
        destination_vault_arn = aws_backup_vault.copy[0].arn
        lifecycle {
          delete_after = var.daily_retention_days
        }
      }
    }
  }

  rule {
    rule_name         = "weekly"
    target_vault_name = aws_backup_vault.primary.name
    schedule          = var.weekly_schedule
    start_window      = 60
    completion_window = 720

    lifecycle {
      delete_after = var.weekly_retention_days
    }

    dynamic "copy_action" {
      for_each = var.copy_enabled ? [1] : []
      content {
        destination_vault_arn = aws_backup_vault.copy[0].arn
        lifecycle {
          delete_after = var.weekly_retention_days
        }
      }
    }
  }

  dynamic "rule" {
    for_each = var.monthly_enabled ? [1] : []
    content {
      rule_name         = "monthly"
      target_vault_name = aws_backup_vault.primary.name
      schedule          = var.monthly_schedule
      start_window      = 60
      completion_window = 720

      lifecycle {
        cold_storage_after = var.monthly_cold_storage_after_days
        delete_after       = var.monthly_retention_days
      }
    }
  }

  tags = var.tags
}

# Everything tagged selection_tag_key = selection_tag_value is backed up.
resource "aws_backup_selection" "by_tag" {
  name         = "${var.name}-by-tag"
  plan_id      = aws_backup_plan.this.id
  iam_role_arn = aws_iam_role.backup.arn

  selection_tag {
    type  = "STRINGEQUALS"
    key   = var.selection_tag_key
    value = var.selection_tag_value
  }
}

# Optional explicit ARNs on top of the tag selection.
resource "aws_backup_selection" "by_arn" {
  count        = length(var.resource_arns) > 0 ? 1 : 0
  name         = "${var.name}-by-arn"
  plan_id      = aws_backup_plan.this.id
  iam_role_arn = aws_iam_role.backup.arn
  resources    = var.resource_arns
}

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
