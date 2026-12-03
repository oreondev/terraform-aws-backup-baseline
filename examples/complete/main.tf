terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = "eu-west-2"
}

# The copy vault lives in another region. Point this provider at a separate backup
# account (assume_role) for protection against account compromise.
provider "aws" {
  alias  = "copy"
  region = "eu-west-1"
  # assume_role { role_arn = "arn:aws:iam::<backup-account>:role/TerraformBackup" }
}

module "backup" {
  source = "../../"
  providers = {
    aws      = aws
    aws.copy = aws.copy
  }

  name                = "prod"
  notification_emails = ["platform@example.com"]
  selection_tag_key   = "Backup"
  selection_tag_value = "true"

  vault_lock_enabled             = true
  vault_lock_changeable_for_days = null # governance mode; set e.g. 3 to move to compliance mode (irreversible)

  daily_retention_days   = 35
  weekly_retention_days  = 90
  monthly_retention_days = 365
}

output "plan_id" {
  value = module.backup.plan_id
}
