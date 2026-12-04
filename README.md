# terraform-aws-backup-baseline

[![Terraform Registry](https://img.shields.io/badge/registry-oreondev%2Fbackup--baseline%2Faws-7B42BC?logo=terraform)](https://registry.terraform.io/modules/oreondev/backup-baseline/aws)

An AWS Backup baseline that a small team can apply in an afternoon: a locked vault, a cross-region (or cross-account) copy of every recovery point, daily/weekly/monthly rules with sensible retention, tag-based selection, failure notifications, and a restore-test runbook, because a backup that has never been restored is a hypothesis.

## What it creates

| Piece | Default |
|---|---|
| Primary backup vault | In the module's region, optional KMS key |
| Copy vault | In the `aws.copy` provider's region/account; every daily and weekly recovery point is copied there |
| Vault Lock | On, governance mode (set `vault_lock_changeable_for_days` for compliance mode, which is irreversible) |
| Plan rules | Daily 03:00 UTC, 35 days · Weekly Sunday 04:00, 90 days · Monthly 1st 05:00, cold storage after 90 days, kept 365 days |
| Selection | Everything tagged `Backup = true`, plus optional explicit ARNs |
| IAM role | Service role with the AWS-managed backup/restore policies (S3 policies optional) |
| Notifications | SNS topic + email for failed backup/copy jobs and completed/failed restores |

## Usage

```hcl
provider "aws" { region = "eu-west-2" }
provider "aws" {
  alias  = "copy"
  region = "eu-west-1"
  # assume_role { role_arn = "arn:aws:iam::<backup-account>:role/TerraformBackup" }
}

module "backup" {
  source    = "oreondev/backup-baseline/aws"
  version   = "~> 0.1"
  providers = { aws = aws, aws.copy = aws.copy }

  name                = "prod"
  notification_emails = ["platform@example.com"]
}
```

Then tag what you want backed up: `Backup = true` on RDS instances and clusters, EBS volumes, EFS file systems, DynamoDB tables, S3 buckets (set `include_s3 = true`) and EC2 instances. New resources with the tag are picked up automatically.

Cross-account copies need the copy vault's access policy to allow the source account; use a separate backup account where you can, because an attacker or a mistake with admin rights in production cannot then reach the copies.

## The restore test (do this in the first month)

See [RUNBOOK.md](RUNBOOK.md). Short version: pick the most important database, restore its latest recovery point into an isolated VPC or account, time it, verify the data, delete the restored copy, and write the duration into your disaster recovery plan. Repeat every six months. The free [disaster recovery plan template](https://www.oreonit.com/disaster-recovery-plan-template-for-cloud-teams/) has the section for it.

## Inputs

See `variables.tf`; every input has a description. The ones to think about: `vault_lock_changeable_for_days` (compliance mode is permanent), the retention periods (your compliance regime may require longer), and `copy_enabled` (leave it on).

## Validation

`terraform fmt -check`, then `init -backend=false` and `validate` on the example in CI. `tflint` and `trivy config` run as well; HIGH and CRITICAL findings fail the build, and the one accepted finding (if any) carries a `trivy:ignore` comment with its reason.

## Why this exists

Most disaster recovery reviews we run find backups that live in the same account as production, can be deleted by the same credentials, and have never been restored. This module is the baseline that fixes the first two; the runbook fixes the third. If you would like the whole plan written and tested, that is our [fixed-price disaster recovery service](https://www.oreonit.com/disaster-recovery-planning-services/).

## Licence

MIT. Maintained by [Oreon IT](https://www.oreonit.com/).
