# Database Disaster Recovery: Failover & Scale-Up Runbook

**Project:** SHIELD Cloud, AWS Resilience & Disaster Recovery
**Owner:** Omar (Database DR & Scale-Up Automation, Week 3)
**Primary region:** Stockholm (`eu-north-1`)
**Standby region:** Ireland (`eu-west-1`)
**Pattern:** Warm Standby (cross-region RDS read replica + minimum-capacity Auto Scaling Group)

---

## 1. Purpose and Scope

This runbook describes how to recover the application's database tier in a second region if the primary region (Stockholm) becomes unavailable. It covers:

1. The warm-standby architecture and the resources involved.
2. Verification of Point-in-Time Recovery (PITR) on the primary database.
3. Build steps for the standby database replica.
4. The automated failover and scale-up script (`failover.sh`).
5. The step-by-step procedure to execute during a disaster.
6. Verification, rollback and cleanup.

Out of scope: Route 53 failover routing and the standby ALB (Hazem), S3 replication, KMS strategy and AWS Backup (Abdelrahman), ransomware simulation and restore (Ibrahim).

## 2. Recovery Targets (frozen before testing)

| Target | Value | How it is measured |
|---|---|---|
| **RPO** (maximum data loss) | Under 60 seconds | `ReplicaLag` CloudWatch metric on the replica |
| **RTO** (maximum time to recover) | Under 15 minutes | Total time reported by `failover.sh` (promotion + ASG scale-up + healthy instances) |

## 3. Architecture Summary

| Component | Region | Name / ID | Notes |
|---|---|---|---|
| Primary database | eu-north-1 | `db-primary` | MySQL 8.4.11, `db.t3.micro`, encrypted, Multi-AZ = False |
| Standby database (read replica) | eu-west-1 | `db-standby-replica` | Cross-region replica of `db-primary`, encrypted, not publicly accessible |
| Replica KMS key | eu-west-1 | `alias/shield-standby-rds` | Key must exist in the replica's region |
| DB subnet group | eu-west-1 | `shield-standby-db-subnet-group` | Default VPC `vpc-0e0d96671532099a9`, 3 subnets (1a, 1b, 1c) |
| Replica security group | eu-west-1 | `shield-standby-rds-sg` (`sg-0c8b39b3f100eebc2`) | Inbound: TCP 3306 from `sg-06d158a207b51d65c` only |
| Standby app security group | eu-west-1 | `standby-app-sg` (`sg-06d158a207b51d65c`) | Owned by Hazem |
| Standby Auto Scaling Group | eu-west-1 | `standby-asg` | Warm: 1/1/1 (min/desired/max). Full: 2/2/4 |

Replica endpoint (unchanged after promotion):
`db-standby-replica.clquueec226b.eu-west-1.rds.amazonaws.com`

**Normal state:** `db-primary` serves production. Changes replicate asynchronously to `db-standby-replica`. `standby-asg` runs one instance.
**Disaster state:** the replica is promoted to a standalone writable database and `standby-asg` scales to production size.

## 4. Prerequisites and Safety Rules

- AWS CLI access (CloudShell works) with permissions for RDS, Auto Scaling, EC2, KMS and CloudWatch.
- Do not modify Week 1 / Week 2 resources, the Quarantine security group, or the Lambda/SSM remediation workflows.
- **Never** open `0.0.0.0/0` on port 22 (or 3306). The Week 2 Lambda would treat it as an incident.
- **Promotion is irreversible.** Once `db-standby-replica` is promoted it cannot be turned back into a replica. Do not run the script with `DRY_RUN=false` outside a real disaster or an agreed test.
- The replica is billed hourly while it exists.

## 5. Phase A: Verify PITR on the Primary

PITR is available when the backup retention period is greater than 0.

```bash
aws rds describe-db-instances --region eu-north-1 \
  --db-instance-identifier db-primary \
  --query 'DBInstances[0].{Retention:BackupRetentionPeriod,LatestRestorable:LatestRestorableTime,Status:DBInstanceStatus}' \
  --output table
```

Expected: `Retention` of 1 or more, `LatestRestorable` within the last few minutes, `Status = available`.

**Known limitation:** the AWS account is on the Free Plan. An attempt to raise retention to 7 days failed with `FreeTierRestrictionError`, so retention stays at 1 day (restore window = last 24 hours). A production environment should use 7 days or more.

## 6. Phase B: Build the Warm Standby Replica (one-time setup)

Run each step in **eu-west-1** unless stated. Replace `<ACCOUNT_ID>` with the account ID.

### B1. Create the KMS key in the standby region

An encrypted replica needs a key in its own region. The primary's key cannot be used there.

```bash
KEY_ID=$(aws kms create-key --region eu-west-1 \
  --description "SHIELD standby RDS encryption key" \
  --tags TagKey=Project,TagValue=SHIELD \
  --query KeyMetadata.KeyId --output text)
aws kms create-alias --region eu-west-1 \
  --alias-name alias/shield-standby-rds --target-key-id $KEY_ID
aws kms list-aliases --region eu-west-1 \
  --query "Aliases[?AliasName=='alias/shield-standby-rds']" --output table
```

### B2. Create the DB subnet group

```bash
SUBNETS=$(aws ec2 describe-subnets --region eu-west-1 \
  --filters Name=vpc-id,Values=vpc-0e0d96671532099a9 \
  --query 'Subnets[].SubnetId' --output text)
aws rds create-db-subnet-group --region eu-west-1 \
  --db-subnet-group-name shield-standby-db-subnet-group \
  --db-subnet-group-description "SHIELD standby DB subnet group" \
  --subnet-ids $SUBNETS --tags Key=Project,Value=SHIELD \
  --query 'DBSubnetGroup.{Name:DBSubnetGroupName,VPC:VpcId,Status:SubnetGroupStatus}' \
  --output table
```

### B3. Create the replica security group and allow the standby app only

```bash
SG_ID=$(aws ec2 create-security-group --region eu-west-1 \
  --group-name shield-standby-rds-sg \
  --description "SHIELD standby RDS replica SG" \
  --vpc-id vpc-0e0d96671532099a9 \
  --tag-specifications 'ResourceType=security-group,Tags=[{Key=Project,Value=SHIELD}]' \
  --query GroupId --output text)

aws ec2 authorize-security-group-ingress --region eu-west-1 \
  --group-id $SG_ID \
  --ip-permissions 'IpProtocol=tcp,FromPort=3306,ToPort=3306,UserIdGroupPairs=[{GroupId=sg-06d158a207b51d65c,Description="MySQL from standby app SG"}]'
```

### B4. Create the cross-region read replica

```bash
aws rds create-db-instance-read-replica \
  --region eu-west-1 \
  --db-instance-identifier db-standby-replica \
  --source-db-instance-identifier arn:aws:rds:eu-north-1:<ACCOUNT_ID>:db:db-primary \
  --source-region eu-north-1 \
  --db-instance-class db.t3.micro \
  --db-subnet-group-name shield-standby-db-subnet-group \
  --vpc-security-group-ids <SG_ID of shield-standby-rds-sg> \
  --kms-key-id alias/shield-standby-rds \
  --no-publicly-accessible \
  --tags Key=Project,Value=SHIELD
```

Creation takes roughly 10 to 30 minutes. Check status:

```bash
aws rds describe-db-instances --region eu-west-1 \
  --db-instance-identifier db-standby-replica \
  --query 'DBInstances[0].{Status:DBInstanceStatus,ReplicaOf:ReadReplicaSourceDBInstanceIdentifier,Endpoint:Endpoint.Address}' \
  --output table
```

Expected final state: `Status = available`, `ReplicaOf` points to `db-primary`.

### B5. Check replication lag (RPO evidence)

```bash
aws cloudwatch get-metric-statistics --region eu-west-1 \
  --namespace AWS/RDS --metric-name ReplicaLag \
  --dimensions Name=DBInstanceIdentifier,Value=db-standby-replica \
  --start-time $(date -u -d '15 minutes ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 60 --statistics Average Maximum --output table
```

Values of `-1.0` appear while the replica is still initialising. Observed idle lag after initialisation: **0 seconds**. Lag under write load must be measured during testing.

## 7. The Failover & Scale-Up Script

The script is saved as `failover.sh` (full source in Appendix A). It performs these steps and prints a timestamp for each:

| Step | Action | Command used |
|---|---|---|
| 0 | Check replica status | `describe-db-instances` |
| 1 | Promote the replica to a standalone writable primary and wait until available | `promote-read-replica`, `wait db-instance-available` |
| 2 | Print the database endpoint | `describe-db-instances` |
| 3 | Scale the standby ASG from warm to full capacity | `update-auto-scaling-group` |
| 4 | Poll until the number of `InService` and `Healthy` instances reaches the desired count (max about 10 minutes) | `describe-auto-scaling-groups` |
| 5 | Print total elapsed time and compare it with the RTO target (900 seconds) | n/a |

**Safe mode:** `DRY_RUN=true` is the default. In this mode the script only reads state and prints the commands it would run. A real run needs `DRY_RUN=false` to be set explicitly.

Configuration variables (environment variables with defaults):

| Variable | Default | Meaning |
|---|---|---|
| `REPLICA_ID` | `db-standby-replica` | Replica to promote |
| `STANDBY_REGION` | `eu-west-1` | Region of replica and ASG |
| `ASG_NAME` | empty (ASG steps are skipped) | Set to `standby-asg` |
| `FULL_MIN` / `FULL_DESIRED` / `FULL_MAX` | 2 / 2 / 4 | Full production capacity |
| `DRY_RUN` | `true` | Safe mode switch |

### Dry-run evidence

```bash
ASG_NAME=standby-asg DRY_RUN=true ./failover.sh
```

Result: the script read the replica (`available`, replica of `db-primary`), printed the `promote-read-replica` command and the `update-auto-scaling-group ... --min-size 2 --desired-capacity 2 --max-size 4` command, and executed neither. The elapsed time shown in a dry run is **not** an RTO measurement.

## 8. Disaster Procedure (execute during a real failover)

**Trigger:** the primary region (`eu-north-1`) is unavailable or `db-primary` cannot be recovered in place, and the team lead approves failover.

1. **Declare the incident.** Note the start time (UTC) and notify the team. Confirm Route 53 failover (Hazem) has moved or is moving user traffic to the standby region.
2. **Open CloudShell in `eu-west-1`** (Ireland). Make sure the console region is Europe (Ireland).
3. **Check the replica before promoting:**
   ```bash
   aws rds describe-db-instances --region eu-west-1 --db-instance-identifier db-standby-replica \
     --query 'DBInstances[0].{Status:DBInstanceStatus,ReplicaOf:ReadReplicaSourceDBInstanceIdentifier}' --output table
   aws cloudwatch get-metric-statistics --region eu-west-1 --namespace AWS/RDS --metric-name ReplicaLag \
     --dimensions Name=DBInstanceIdentifier,Value=db-standby-replica \
     --start-time $(date -u -d '15 minutes ago' +%Y-%m-%dT%H:%M:%SZ) --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
     --period 60 --statistics Maximum --output table
   ```
   Record the last known lag. This is the data-loss window (RPO) for this incident.
4. **Run the script for real** (only after approval):
   ```bash
   ASG_NAME=standby-asg DRY_RUN=false ./failover.sh
   ```
5. **Read the output.** Confirm: promotion finished, the endpoint printed, `healthy instances: 2 / 2` (or more), and the final line `RTO MET` or `RTO MISSED`. Save the full output.
6. **Verify the database accepts writes** from a standby app instance (via Session Manager):
   ```sql
   SELECT @@read_only;   -- expected 0
   ```
7. **Verify the application.** Confirm the standby ALB target group shows healthy targets and the application loads through the standby entry point.
8. **Record the evidence:** start and end times, RPO (last lag), RTO (script total), instance health.

## 9. Data Integrity Check

Compare record counts before the test (on `db-primary`) and after promotion (on the promoted database):

```sql
SELECT COUNT(*) FROM <table_name>;
```

Record both numbers per important table. A difference should be explainable by writes made during the lag window.

## 10. Rollback and Cleanup

### 10.1 Before the script is run
Nothing to roll back. The dry run changes nothing.

### 10.2 After a test or an incident
Promotion cannot be undone. To return to the warm-standby state:

1. **Scale the standby ASG back to warm size:**
   ```bash
   aws autoscaling update-auto-scaling-group --region eu-west-1 \
     --auto-scaling-group-name standby-asg --min-size 1 --desired-capacity 1 --max-size 1
   ```
2. **Remove the promoted database** (only after the team confirms it is not needed; this deletes data):
   ```bash
   aws rds delete-db-instance --region eu-west-1 \
     --db-instance-identifier db-standby-replica --skip-final-snapshot
   ```
   Use a final snapshot instead of `--skip-final-snapshot` if the data must be kept.
3. **Rebuild the replica** with the command in section B4 (about 20 minutes), then confirm `ReplicaLag` returns to 0.
4. **Confirm** the replica security group rule (3306 from `standby-app-sg` only) is still in place.

### 10.3 Cleanup of the whole standby database stack (end of project)
Delete in this order, in `eu-west-1`: the replica, the DB subnet group, the replica security group (after the replica is gone), and finally schedule the KMS key for deletion only if no snapshot or replica still depends on it. Check with the team lead first. Stop billing by deleting the replica as soon as it is not needed.

### 10.4 Failing back to Stockholm
Not covered in this runbook. After a real disaster, return to the original region by building a new replica from the promoted database and promoting it back, or by restoring from backup. The team should agree on the approach.

## 11. Optional Secondary Recovery Path: PITR Restore (not yet tested)

If the primary region is healthy but the data is logically corrupted, restore `db-primary` to a point before the corruption into a **new** instance:

```bash
aws rds restore-db-instance-to-point-in-time --region eu-north-1 \
  --source-db-instance-identifier db-primary \
  --target-db-instance-identifier db-primary-restored \
  --restore-time <YYYY-MM-DDTHH:MM:SSZ>
```

Use `--use-latest-restorable-time` instead of `--restore-time` to restore to the most recent point. Retention is 1 day, so the restore time must be within the last 24 hours. This procedure has not been executed yet and must be validated before being relied on.

## 12. Test Status and Known Limitations

| Item | Status |
|---|---|
| PITR enabled (1-day retention) | Verified |
| Cross-region replica built and replicating (lag 0 s at idle) | Verified |
| Replica reachable only from `standby-app-sg` on 3306 | Verified |
| `failover.sh` dry run | Passed |
| Real failover (promotion + ASG scale-up) and measured RTO | **Not yet executed** (planned test, needs team approval; each run requires rebuilding the replica) |
| RPO under write load | Not yet measured |
| Runbook executed by another team member | Pending |

**Known limitations:**
- Free Plan limits backup retention to 1 day.
- `db-primary` is Single-AZ.
- Replica lag was measured while the database was idle.
- The project asks for three recorded runs per scenario. Only the dry run is done so far.

## Appendix A: `failover.sh`

```bash
#!/bin/bash
# SHIELD DR: promote standby DB replica + scale up standby ASG
set -u
REPLICA_ID="${REPLICA_ID:-db-standby-replica}"
STANDBY_REGION="${STANDBY_REGION:-eu-west-1}"
ASG_NAME="${ASG_NAME:-}"
FULL_MIN="${FULL_MIN:-2}"
FULL_DESIRED="${FULL_DESIRED:-2}"
FULL_MAX="${FULL_MAX:-4}"
DRY_RUN="${DRY_RUN:-true}"
RTO_TARGET=900

log(){ echo "[$(date -u +%H:%M:%S)] $*"; }
run(){ if [ "$DRY_RUN" = "true" ]; then log "DRY-RUN would run: $*"; else "$@"; fi; }

START=$(date +%s)
log "=== SHIELD failover started (DRY_RUN=$DRY_RUN) ==="

log "Step 0: checking replica status"
aws rds describe-db-instances --region "$STANDBY_REGION" --db-instance-identifier "$REPLICA_ID" \
  --query 'DBInstances[0].{Status:DBInstanceStatus,ReplicaOf:ReadReplicaSourceDBInstanceIdentifier}' --output table || exit 1

log "Step 1: promoting replica to standalone primary"
run aws rds promote-read-replica --region "$STANDBY_REGION" --db-instance-identifier "$REPLICA_ID"
if [ "$DRY_RUN" != "true" ]; then
  aws rds wait db-instance-available --region "$STANDBY_REGION" --db-instance-identifier "$REPLICA_ID"
fi
T1=$(date +%s); log "DB promotion step took $((T1-START))s"

NEW_ENDPOINT=$(aws rds describe-db-instances --region "$STANDBY_REGION" --db-instance-identifier "$REPLICA_ID" \
  --query 'DBInstances[0].Endpoint.Address' --output text)
log "DB endpoint: $NEW_ENDPOINT"

log "Step 2: scaling standby ASG to full capacity"
if [ -z "$ASG_NAME" ]; then
  log "ASG_NAME not set - skipping ASG steps"
else
  run aws autoscaling update-auto-scaling-group --region "$STANDBY_REGION" --auto-scaling-group-name "$ASG_NAME" \
    --min-size "$FULL_MIN" --desired-capacity "$FULL_DESIRED" --max-size "$FULL_MAX"
  if [ "$DRY_RUN" != "true" ]; then
    log "Step 3: waiting for healthy instances"
    for i in $(seq 1 40); do
      N=$(aws autoscaling describe-auto-scaling-groups --region "$STANDBY_REGION" --auto-scaling-group-names "$ASG_NAME" \
        --query "length(AutoScalingGroups[0].Instances[?LifecycleState=='InService'&&HealthStatus=='Healthy'])" --output text)
      log "healthy instances: $N / $FULL_DESIRED"
      [ "$N" -ge "$FULL_DESIRED" ] && break
      sleep 15
    done
  fi
fi

END=$(date +%s); TOTAL=$((END-START))
log "=== DONE. Total time: ${TOTAL}s (RTO target: ${RTO_TARGET}s) ==="
[ "$TOTAL" -le "$RTO_TARGET" ] && log "RTO MET" || log "RTO MISSED"
```