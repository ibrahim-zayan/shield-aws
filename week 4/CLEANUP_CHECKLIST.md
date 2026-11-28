# Cleanup Checklist: data & storage layer (SHIELD)

Do this only after the final demo and after screenshots/evidence are saved.
Order matters: delete dependents first, and check each item in the Console afterwards.

## 0) Before deleting
- [ ] All screenshots, RTO/RPO tables and logs are saved outside AWS.
- [ ] Team agreed (Ibrahim/Omar/Abdelrahman) that nobody still needs the data stack.
- [ ] Cost Explorer reviewed (see "Cost review" below) and a screenshot saved.

## 1) Databases (highest cost, hourly billing)
- [ ] eu-west-1: RDS read replica `shield-aws-standby-mysql` deleted.
- [ ] eu-north-1: RDS `shield-aws-primary-mysql` deleted (turn off deletion protection first if it was enabled).
- [ ] RDS manual snapshots deleted (RDS > Snapshots > Manual) in both regions.
- [ ] Automated backups retained after deletion removed (RDS > Automated backups > Retained).
- [ ] Secrets Manager secret created for the master password deleted (or scheduled).

## 2) AWS Backup
- [ ] Backup plan `shield-aws-daily` and its resource assignment deleted.
- [ ] All recovery points deleted in vaults `shield-aws-primary-vault` (eu-north-1) and `shield-aws-standby-vault` (eu-west-1).
- [ ] Vault Lock removed (governance mode) before deleting the vaults. Needs a privileged user.
- [ ] Both vaults deleted.

## 3) S3
- [ ] Replication rule removed from the primary bucket.
- [ ] Both data buckets emptied INCLUDING old versions and delete markers (versioning is on), then deleted.

## 4) KMS
- [ ] Customer-managed keys `alias/shield-aws-primary-data` and `alias/shield-aws-standby-data` scheduled for deletion (7-day window). Only after RDS, S3 and Backup that use them are gone.

## 5) Other leftovers that keep billing
- [ ] Standby ALB, ASG, EC2 instances (compute owner).
- [ ] NAT gateways and Elastic IPs (network owner).
- [ ] Route 53 hosted zone `shield-demo.com` and health check `primary-alb-hc`.
- [ ] CloudWatch log groups for RDS (`/aws/rds/instance/...`).

## 6) Cost review (Cost Explorer)
1. Billing > Cost Explorer > Launch.
2. Date range: project start to today, Granularity: Daily.
3. Group by **Service**, then screenshot. Expect RDS, EC2-Other (NAT/EBS), Backup, KMS, S3, Route 53.
4. Group by **Region** (eu-north-1 vs eu-west-1) and screenshot. Shows the cost of the standby side.
5. Filter Tag `Project = shield-aws` and screenshot the total.
6. Check Budgets alerts did not fire; note the final total in the report.

## 7) Final verification (the day after)
- [ ] Cost Explorer shows no new charges for RDS, EC2-Other and Backup.
- [ ] Resource Explorer / Tag Editor search for tag `Project = shield-aws` returns nothing.
