variable "name" {
  description = "Name for the vault, plan, role and topic."
  type        = string
  default     = "baseline"
}

variable "kms_key_arn" {
  description = "KMS key for the primary vault (null = AWS-managed key)."
  type        = string
  default     = null
}

variable "copy_enabled" {
  description = "Create a second vault with the aws.copy provider and copy every recovery point there."
  type        = bool
  default     = true
}

variable "copy_kms_key_arn" {
  description = "KMS key in the copy region/account (null = AWS-managed key)."
  type        = string
  default     = null
}

variable "vault_lock_enabled" {
  description = "Apply AWS Backup Vault Lock so recovery points cannot be deleted early."
  type        = bool
  default     = true
}

variable "vault_lock_min_retention_days" {
  type    = number
  default = 7
}

variable "vault_lock_max_retention_days" {
  type    = number
  default = 400
}

variable "vault_lock_changeable_for_days" {
  description = "null = governance mode (lock can be removed by an admin). A number = compliance mode after that many days, which is IRREVERSIBLE: no one, including AWS, can delete recovery points before min_retention_days."
  type        = number
  default     = null
}

variable "notification_emails" {
  description = "Emails that receive vault events (each must confirm the SNS subscription)."
  type        = list(string)
  default     = []
}

variable "vault_events" {
  description = "Vault events sent to SNS."
  type        = list(string)
  default     = ["BACKUP_JOB_FAILED", "BACKUP_JOB_EXPIRED", "COPY_JOB_FAILED", "RESTORE_JOB_COMPLETED", "RESTORE_JOB_FAILED"]
}

variable "include_s3" {
  description = "Attach the S3 backup/restore policies to the role (needed to back up S3 buckets)."
  type        = bool
  default     = false
}

variable "daily_schedule" {
  description = "Cron (UTC) for the daily rule."
  type        = string
  default     = "cron(0 3 * * ? *)"
}

variable "daily_retention_days" {
  type    = number
  default = 35
}

variable "weekly_schedule" {
  type    = string
  default = "cron(0 4 ? * SUN *)"
}

variable "weekly_retention_days" {
  type    = number
  default = 90
}

variable "monthly_enabled" {
  description = "Add a monthly rule that moves recovery points to cold storage."
  type        = bool
  default     = true
}

variable "monthly_schedule" {
  type    = string
  default = "cron(0 5 1 * ? *)"
}

variable "monthly_cold_storage_after_days" {
  type    = number
  default = 90
}

variable "monthly_retention_days" {
  description = "Must be at least monthly_cold_storage_after_days + 90."
  type        = number
  default     = 365
}

variable "selection_tag_key" {
  description = "Resources with this tag key/value are backed up."
  type        = string
  default     = "Backup"
}

variable "selection_tag_value" {
  type    = string
  default = "true"
}

variable "resource_arns" {
  description = "Optional explicit resource ARNs to back up as well as the tag selection."
  type        = list(string)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
