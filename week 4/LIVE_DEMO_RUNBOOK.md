
# Week 4: SHIELD — Final Presentation & Live Demo Runbook

## Overview

This runbook defines the demonstration sequence, technical talking points, optional execution commands, and verification procedures for the **SHIELD Multi-Region AWS Warm Standby Disaster Recovery & Self-Healing Architecture**.

### AWS Regions

- **Primary:** Stockholm (`eu-north-1`)
- **Warm Standby:** Ireland (`eu-west-1`)

### Current Project Status

- Weeks 1–3: Manual AWS implementation and component-level testing completed.
- Week 4: Modular Terraform refactoring and local validation completed.
- AWS lab resource cleanup completed.

The default demonstration uses recorded implementation evidence, architecture diagrams, Terraform configurations, and test documentation.

Live resource provisioning is optional and requires authorization.

---

## Demo Flow

```text
Architecture
    ↓
Production Environment
    ↓
Operational & Security Self-Healing
    ↓
Warm Standby Disaster Recovery
    ↓
Cyber Recovery & Data Integrity
    ↓
Terraform Validation
    ↓
Results & Discussion
```

**Estimated Presentation Duration:** 15–20 minutes.

---

## Pre-Demo Preparation

Prepare the following resources before presenting:

- Final SHIELD presentation.
- GitHub repository.
- Architecture diagram.
- Week 1 infrastructure evidence.
- Week 2 self-healing evidence.
- Week 3 disaster recovery and cyber resilience documentation.
- Week 4 Terraform configurations.
- Terraform validation screenshot.
- RTO/RPO report and cleanup checklist.
- VS Code and Git Bash terminal.

Verify that Terraform is available locally:

```bash
terraform version
```

Verify repository status:

```bash
git status
```

If live AWS execution is requested, verify credentials:

```bash
aws sts get-caller-identity
```

AWS credentials are not required for presenting recorded evidence.

---

## Stage 1: Architecture & Production Baseline

**Goal:** Explain the overall infrastructure design and the normal production environment.

### Demonstration Steps

1. Open the complete SHIELD architecture diagram.
2. Explain the Primary Region in Stockholm.
3. Explain the Warm Standby Region in Ireland.
4. Describe public, private application, and private database network tiers.
5. Explain the request path from DNS resolution to the ALB and application instances.
6. Explain the role of RDS, S3, and Systems Manager.

![SHIELD Architecture](../architecture-diagram.png)

### Key Talking Points

- Multi-AZ infrastructure reduces the impact of localized failures.
- Private instances are managed using Systems Manager instead of routine SSH access.
- Security Groups enforce tier-to-tier access restrictions.
- The secondary region operates in a scaled-down Warm Standby configuration.
- The architecture diagram represents the complete target design.

**Reference:** [Week 1 Documentation](../Week1/)

---

## Stage 2: Operational & Security Self-Healing

**Goal:** Explain how SHIELD detects and remediates localized operational and security failures.

### Demo 2A: Compute Self-Healing

Present the recorded ASG replacement evidence.

```text
Unhealthy EC2 Instance
        ↓
Health Check Failure
        ↓
Auto Scaling Group
        ↓
Replacement EC2 Instance
```

![ASG Recovery Evidence](../Week2/screenshots/Omar%27s%20task/ASGactivityhistory.png)

**Reference:** [Compute Self-Healing](../Week2/Week-2-Step-01.md)

### Demo 2B: Service-Level Self-Healing

Explain the service recovery workflow:

```text
CloudWatch
    ↓
EventBridge
    ↓
SSM Run Command
    ↓
Apache Restart
```

Recovery command:

```bash
sudo systemctl restart httpd || sudo poweroff
```

Explain that an unsuccessful restart escalates recovery to instance replacement.

![SSM Service Recovery](../Week2/screenshots/Abdelrahman/05-ssm-run-command-success.png)

**Reference:** [Service-Level Self-Healing](../Week2/Week-2-Step-02.md)

### Demo 2C: Security Auto-Remediation

Explain how an unauthorized public SSH rule is detected and removed.

```text
CloudTrail
    ↓
EventBridge
    ↓
Lambda
    ↓
Revoke Unauthorized SSH Rule
```

Present the Lambda function and EventBridge configuration.

![Security Remediation Lambda](../Week2/screenshots/Ibrahim/step-03-lambda-overview.png)

Explain that `Quarantine-SG` is available for manual isolation of confirmed compromised instances.

**Reference:** [Security Auto-Remediation](../Week2/Week-2-Step-03.md)

---

## Stage 3: Warm Standby Disaster Recovery

**Goal:** Explain the regional recovery strategy and the responsibilities of each recovery component.

### Normal Operation

| Component | Stockholm | Ireland |
| :--- | :--- | :--- |
| Application Load Balancer | Primary | Standby |
| EC2 Auto Scaling Group | Production capacity | `1/1/1` |
| RDS | Primary database | Cross-Region Read Replica |
| S3 | Primary bucket | Replicated bucket |
| DNS | Primary routing | Secondary failover routing |

### Route 53 Configuration

- HTTP Health Checks.
- Request interval: 10 seconds.
- Failure threshold: 2.
- Primary/Secondary Failover Routing.
- ALB alias TTL: 60 seconds.

Explain that Route 53 automatically changes DNS answers when the failover conditions are met.

Route 53 does not directly promote RDS or increase ASG capacity.

### Database Promotion & Scale-Up

The documented failover script is available in Appendix A of:

[Week 3 — Database DR & Scale-Up Runbook](../Week3/Step02.md)

The script performs:

1. RDS replica status verification.
2. Database promotion.
3. Waiting for the promoted database to become available.
4. ASG capacity update.
5. Healthy instance verification.
6. Execution duration reporting.

Database promotion and compute scale-up are sequential in the current script.

### Recovery Capacity

```text
Normal Warm Standby:

Min:     1
Desired: 1
Max:     1

Recovery Target:

Min:     2
Desired: 2
Max:     4
```

### Validation Status

The script was successfully validated in dry-run mode.

A complete live regional failover and measured end-to-end RTO require further testing.

**References:**

- [Standby Compute & Route 53](../Week3/Step01.md)
- [Database DR & Scale-Up](../Week3/Step02.md)

---

## Stage 4: Cyber Recovery & Data Integrity

**Goal:** Explain the difference between infrastructure availability and recovery from corrupted data.

### Data Protection Components

- S3 Versioning.
- Cross-Region Replication.
- Regional KMS encryption keys.
- Disabled Delete Marker Replication.
- AWS Backup.
- RDS automated backups and PITR.

![S3 Replication Verification](../Week3/screenshots/05-s3-crr-verified.png)

![AWS Backup Job Completed](../Week3/screenshots/08-backup-job-completed.png)

### Cyber Recovery Demonstration

Present the recorded S3 corruption recovery test:

1. Create an original test object.
2. Record its SHA-256 checksum.
3. Upload a corrupted version.
4. Verify cross-region replication.
5. Recover the clean previous version.
6. Calculate the recovered SHA-256 checksum.
7. Compare the original and recovered values.

![SHA-256 Verification](../Week3/screenshots/Ibrahim/s3-sha256-integrity-check.png)

**Verified Result:** The recovered object's SHA-256 checksum matched the original checksum.

The documented recovery test used S3 Versioning, not an AWS Backup restore or RDS PITR restore.

**References:**

- [Data Protection & Encryption](../Week3/Step03.md)
- [Cyber Recovery & Data Integrity](../Week3/Step04.md)

---

## Stage 5: Terraform Infrastructure as Code

**Goal:** Demonstrate the modular Terraform architecture and its validation results.

Open the `week 4/` directory in VS Code.

### Terraform Stacks

```text
bootstrap
foundation
data
compute
self-healing
dns
```

Explain:

- Root modules and reusable child modules.
- Regional provider configurations.
- Remote state storage.
- Stack dependencies.
- Infrastructure provisioning order.
- Reverse teardown order.

### Local Validation Demonstration

From the repository root:

```bash
cd "week 4"
```

Validate all six stacks:

```bash
for stack in bootstrap foundation data compute self-healing dns
do
  echo "======================================"
  echo "Validating: $stack"
  echo "======================================"

  (
    cd "$stack" || exit 1
    terraform init -backend=false -input=false &&
    terraform validate
  ) || exit 1
done
```

### Validation Evidence

![Terraform Validation Summary](./screenshots/01-terraform-validate.png)

**Result:** All six Terraform stacks passed local validation with zero validation errors.

Explain that `terraform validate` checks configuration validity but does not create AWS resources.

Live provisioning requires `terraform plan` and an approved `terraform apply`.

---

## Stage 6: Recovery Objectives & Results

Present the documented recovery objectives.

| Metric | Target |
| :--- | :--- |
| Regional RTO | < 15 minutes |
| Database RPO | < 60 seconds |
| S3 RPO | < 60 seconds |
| Security Remediation | < 1 minute |
| EC2 Replacement | < 5 minutes |

### Verified Outcomes

- Automatic EC2 instance replacement.
- Service-level Apache recovery.
- SSM recovery escalation.
- Security remediation configuration.
- Cross-region RDS replication.
- Failover script dry-run validation.
- S3 Cross-Region Replication.
- KMS encryption.
- Completed S3 backup job.
- Successful clean S3 object recovery.
- SHA-256 integrity verification.
- Six locally validated Terraform stacks.

Exact full regional recovery measurements require a timed end-to-end test.

**Reference:** [Testing & RTO/RPO Report](./RTO_RPO_TEST_REPORT.md)

---

## Optional Live Deployment

Execute this section only if a live AWS demonstration is explicitly requested and approved.

### Step 1: Preflight Checks

- Verify AWS account identity.
- Verify AWS permissions.
- Review AWS service quotas.
- Review resource names and Terraform variables.
- Configure the backend.
- Confirm estimated costs.
- Obtain approval before provisioning.

```bash
aws sts get-caller-identity
terraform version
```

### Step 2: Deployment Order

Deploy the stacks in the following order:

```text
bootstrap
    ↓
foundation
    ↓
data
    ↓
compute
    ↓
self-healing
    ↓
dns
```

For each configured stack:

```bash
terraform init

terraform plan
```

Review the complete execution plan.

Only after approval:

```bash
terraform apply
```

Wait for each dependency stack to complete successfully before moving to the next stack.

---

## Optional Live Failover Test

A complete live failover test requires an active and verified AWS environment.

### Prerequisites

- Healthy Primary and Standby ALBs.
- Valid Route 53 configuration.
- Available RDS primary and read replica.
- Verified application-to-database connectivity.
- Active S3 replication.
- Timestamped database and S3 verification data.
- Approved outage simulation.
- Approved database promotion procedure.

### Step 1: Prepare the Failover Script

Extract the script from Appendix A of:

[Week 3 — Database DR Runbook](../Week3/Step02.md)

Save it locally as:

```text
failover.sh
```

Make the script executable in Git Bash:

```bash
chmod +x failover.sh
```

### Step 2: Execute a Dry Run

```bash
ASG_NAME=standby-asg DRY_RUN=true ./failover.sh
```

Review the output before authorizing live execution.

### Step 3: Simulate a Primary Outage

Perform an approved and controlled application outage simulation in the isolated lab environment.

Record the exact UTC outage timestamp.

Monitor Route 53 health status and DNS responses.

Scaling the Primary ASG to zero requires reviewing its minimum capacity setting and active scaling policies.

### Step 4: Execute the Recovery Script

Only after confirming the outage scenario and approving irreversible database promotion:

```bash
ASG_NAME=standby-asg DRY_RUN=false ./failover.sh
```

### Step 5: Verify Recovery

Confirm:

- RDS replica promotion completed.
- The promoted database is available for reads and writes.
- Standby ASG reached the target capacity.
- Standby ALB has healthy targets.
- DNS answers point to Ireland.
- Application requests succeed.
- Database verification records are available.
- Replicated S3 objects remain accessible.

Record the complete service recovery timestamp.

### Step 6: Calculate Actual Recovery Measurements

```text
Actual Recovery Time =
Recovery Timestamp - Outage Timestamp

Actual Data Loss Window =
Outage Timestamp - Latest Recovered Data Timestamp
```

Compare the measured values with the defined recovery objectives.

The script execution duration alone is not sufficient to establish full regional RTO.

### Step 7: Failback Considerations

RDS Read Replica promotion breaks the original replication relationship.

Failback requires a separate database recovery or replication procedure.

Changing Route 53 records alone does not safely restore the original database topology.

---

## Post-Demo Cleanup

If AWS resources were created during an approved live demonstration, remove them in reverse dependency order.

```text
dns
    ↓
self-healing
    ↓
compute
    ↓
data
    ↓
foundation
    ↓
bootstrap
```

Review all destruction plans before executing them.

```bash
terraform plan -destroy
```

For approved stack teardown:

```bash
terraform destroy
```

Review additional cleanup requirements for:

- RDS replicas and primary instances.
- Load Balancers.
- VPC Interface Endpoints.
- Versioned S3 buckets.
- AWS Backup recovery points.
- KMS key deletion schedules.
- Remote state resources.

**Reference:** [Cleanup Checklist](./CLEANUP_CHECKLIST.md)

---

## Final Discussion

Conclude the presentation by highlighting:

- Operational resilience through automated self-healing.
- Regional disaster recovery through Warm Standby architecture.
- Data protection through replication, encryption, and backups.
- Cyber recovery through clean-version restoration and SHA-256 verification.
- Infrastructure reproducibility through modular Terraform.

**SHIELD — Digital Egypt Pioneers Initiative (DEPI)**

**Cloud Security & Infrastructure**
