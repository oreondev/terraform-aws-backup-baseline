# Restore test runbook

Run this within a month of applying the module, then every six months. Time every step; the total is your measured recovery time for the service you pick.

## 0. Choose the target

Pick one tier-1 service's data store (usually the primary database). Note its resource ARN and the recovery point you will use (`aws backup list-recovery-points-by-backup-vault --backup-vault-name <vault>`).

## 1. Prepare an isolated place to restore into

- A separate account, or at least a separate VPC with no route to production.
- Security groups that allow only your test client.
- A name for the restored resource that cannot be mistaken for production (e.g. `restore-test-2026-10-26`).

## 2. Start the restore

```
aws backup start-restore-job \
  --recovery-point-arn <arn> \
  --iam-role-arn <module output backup_role_arn> \
  --metadata file://restore-metadata.json   # engine-specific: DB instance id, subnet group, instance class...
```

Record the start time. Watch with `aws backup describe-restore-job --restore-job-id <id>` until `COMPLETED`. Record the completion time; this is the raw restore duration.

## 3. Verify

- Connect from the test client and run three checks the business cares about: row counts of the key tables, the most recent record's timestamp (does it match the RPO?), one real query the application runs.
- For an application-level test, point a staging copy of the application at the restored database and log in.

Record what passed and what did not.

## 4. Clean up

Delete the restored resource and any snapshots the restore created. Confirm nothing was left running (`aws backup list-restore-jobs`, the console for the service).

## 5. Write it down

In the disaster recovery plan, section 8 (test log): date, scenario, target vs actual RTO and RPO, what failed, what was fixed. If the restore took longer than the RTO, that is the next piece of engineering work, not a footnote.

## Also test the copy vault

Once a year, run the same procedure from the copy vault in the other region or account. That is the backup you will use in the scenario that matters most.
