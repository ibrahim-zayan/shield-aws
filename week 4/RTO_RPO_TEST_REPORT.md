
# Week 4: Testing Evidence, RTO/RPO Objectives & Terraform Validation Report

## Overview

This report consolidates the documented implementation and testing evidence for the **SHIELD Multi-Region AWS Warm Standby & Self-Healing Architecture** across:

- **Stockholm (`eu-north-1`) — Primary Region**
- **Ireland (`eu-west-1`) — Warm Standby Region**

Live AWS implementation and component-level testing were conducted during Weeks 1–3.

Week 4 focused on modular Terraform development, local configuration validation, documentation, and final delivery.

This report distinguishes verified component tests, recovery objectives, and recovery measurements that require further testing.

---

## 1. Infrastructure as Code (Terraform) Validation

All six Terraform stacks were initialized and validated locally using:

```bash
terraform init -backend=false -input=false
terraform validate
```

| Stack | Scope | Validation Status |
| :--- | :--- | :--- |
| `bootstrap` | Encrypted S3 Remote State & Locking | PASS |
| `foundation` | VPCs, Subnets, Security Groups & IAM | PASS |
| `data` | KMS, RDS, S3 CRR & AWS Backup | PASS |
| `compute` | ALBs, Launch Templates & Auto Scaling Groups | PASS |
| `self-healing` | Lambda, EventBridge, CloudWatch, SNS & SSM | PASS |
| `dns` | Route 53 Health Checks & Failover Routing | PASS |

**Overall Result: 6/6 stacks passed local validation with zero validation errors.**

Provider declaration warnings were reported in the foundation and compute stacks without preventing successful validation.

![Terraform Validation Summary](./screenshots/01-terraform-validate.png)

Local Terraform validation does not establish successful live deployment or runtime behavior.

---

## 2. RTO & RPO Recovery Objectives

### Definitions

- **Recovery Time Objective (RTO):** The maximum acceptable service recovery duration following a disruption.
- **Recovery Point Objective (RPO):** The maximum acceptable data-loss window measured in time.

### Recovery Targets & Evidence Status

| Metric | Target | Available Evidence |
| :--- | :--- | :--- |
| **Regional RTO** | < 15 minutes | Full timed regional failover not established |
| **Database RPO** | < 60 seconds | Read replica verified; idle ReplicaLag observed at 0 seconds |
| **S3 RPO** | < 60 seconds | Cross-region replication verified; exact replication duration not established |
| **Security Drift Remediation** | < 1 minute | Remediation workflow configured and documented |
| **EC2 Instance Recovery** | < 5 minutes | Automatic instance replacement verified |

An idle ReplicaLag measurement is not equivalent to a measured RPO during an outage under database write load.

Exact recovery durations require timestamped end-to-end tests.

---

## 3. Documented Implementation & Testing Evidence

### Phase 1: Core Infrastructure — Week 1

**Implemented Components:**

- Multi-AZ primary VPC architecture.
- Public and private subnet tiers.
- Primary Application Load Balancer.
- EC2 Auto Scaling Group.
- Private RDS MySQL database.
- Systems Manager management access.
- CloudWatch monitoring and CloudTrail auditing.
- AWS Budgets configuration.

**Reference:** [Week 1 Documentation](../Week1/)

---

### Phase 2: Operational & Security Self-Healing — Week 2

#### 2.1 Compute Self-Healing

**Scenario:** An EC2 instance becomes unhealthy or unavailable.

**Recovery Mechanism:**

- ALB target health checks detect unhealthy application targets.
- ASG monitors instance health and maintains the desired capacity.
- Unhealthy instances are replaced automatically.

**Result:** Automatic instance replacement was demonstrated and documented.

![ASG Activity History](../Week2/screenshots/Omar%27s%20task/ASGactivityhistory.png)

**Reference:** [Week 2 — Compute Self-Healing](../Week2/Week-2-Step-01.md)

#### 2.2 Service-Level Self-Healing

**Scenario:** The Apache HTTP service stops running on an EC2 instance.

**Recovery Mechanism:**

```text
CloudWatch Alarm
      ↓
EventBridge
      ↓
SSM Run Command
      ↓
Apache Service Restart
```

Recovery command:

```bash
sudo systemctl restart httpd || sudo poweroff
```

The command attempts to restart Apache. If the restart fails, the instance is powered off to allow escalation to instance replacement.

**Result:** Service restart without instance replacement and escalation behavior were verified in the documented service-level tests.

ELB health checks were disabled at the ASG level during the service-first test to allow service remediation before instance replacement.

![SSM Run Command Execution History](../Week2/screenshots/Abdelrahman/05-ssm-run-command-success.png)

![Apache Service Recovery](../Week2/screenshots/Abdelrahman/06-terminal-httpd-recovery.png)

**Reference:** [Week 2 — Service-Level Self-Healing](../Week2/Week-2-Step-02.md)

#### 2.3 Security Auto-Remediation

**Scenario:** An unauthorized public IPv4 SSH rule is added to a protected Security Group.

**Remediation Workflow:**

```text
Security Group Modification
      ↓
AWS CloudTrail
      ↓
Amazon EventBridge
      ↓
AWS Lambda
      ↓
Revoke Unauthorized SSH Rule
```

The Python/boto3 Lambda function is designed to revoke unauthorized TCP/22 ingress from `0.0.0.0/0`.

A dedicated `Quarantine-SG` is available for manual isolation when an instance is confirmed compromised.

Automatic instance quarantine is not performed by the current Lambda function.

**Result:** Lambda, EventBridge integration, IAM permissions, and the remediation configuration were documented.

![Lambda Remediation Function](../Week2/screenshots/Ibrahim/step-03-lambda-overview.png)

![EventBridge Rule](../Week2/screenshots/Ibrahim/step-03-eventbridge-rule.png)

**Reference:** [Week 2 — Security Remediation](../Week2/Week-2-Step-03.md)

#### 2.4 Monitoring & Notifications

CloudWatch, EventBridge, and Amazon SNS were configured to support monitoring and incident notifications.

**Reference:** [Week 2 — Notifications & Reporting](../Week2/Week-2-Step-04.md)

---

### Phase 3: Warm Standby Disaster Recovery — Week 3

#### 3.1 Standby Compute

The standby environment in Ireland was deployed with:

- Standby Application Load Balancer.
- Scaled-down EC2 Auto Scaling Group.
- Static application test page.

| Capacity | Normal Standby | Recovery Target |
| :--- | :--- | :--- |
| Minimum | 1 | 2 |
| Desired | 1 | 2 |
| Maximum | 1 | 4 |

The manually deployed standby environment used the default VPC.

**Reference:** [Week 3 — Standby Compute & Route 53](../Week3/Step01.md)

#### 3.2 Route 53 Failover

| Parameter | Configuration |
| :--- | :--- |
| Health Check Protocol | HTTP |
| Health Check Path | `/` |
| Request Interval | 10 seconds |
| Failure Threshold | 2 |
| Routing Policy | Failover |
| Primary Destination | Stockholm ALB |
| Secondary Destination | Ireland ALB |
| ALB Alias TTL | 60 seconds |

The configured interval and failure threshold imply a nominal detection window of approximately 20 seconds.

Actual outage detection and DNS convergence may vary.

The demonstration hosted zone was not delegated to a registered public domain. DNS verification therefore uses direct queries to the Route 53 authoritative name servers.

#### 3.3 Database Disaster Recovery

- Cross-Region RDS Read Replica deployed in Ireland.
- Asynchronous replication configured.
- Idle ReplicaLag observed at 0 seconds.
- Automated backups and PITR enabled.
- Backup retention configured for one day in the manually deployed lab.
- Database promotion and ASG scale-up script prepared and dry-run validated.

The Week 3 runbook documents a Single-AZ primary RDS instance.

The final target architecture includes Multi-AZ database high availability.

**Reference:** [Week 3 — Database DR & Scale-Up Runbook](../Week3/Step02.md)

---

### Phase 4: Data Protection & Cyber Resilience — Week 3

#### 4.1 S3 Cross-Region Replication

S3 Versioning and Cross-Region Replication were configured between Stockholm and Ireland.

- Source bucket: `shield-primary-data`
- Destination bucket: `shield-standby-data`
- Regional KMS encryption.
- Destination re-encryption using the standby KMS key.
- Delete Marker Replication disabled.

**Result:** Cross-region object replication and destination encryption were verified.

![S3 Cross-Region Replication Verified](../Week3/screenshots/05-s3-crr-verified.png)

#### 4.2 AWS Backup

AWS Backup was configured with backup vaults and backup policies.

The documented S3 backup configuration includes:

- Daily scheduled backups.
- Seven-day retention.
- Cross-region recovery point copying.
- A completed on-demand S3 backup job.

![AWS Backup Job Completed](../Week3/screenshots/08-backup-job-completed.png)

**Reference:** [Week 3 — Data Protection & Encryption](../Week3/Step03.md)

#### 4.3 Cyber Recovery & Data Integrity

**Scenario:** A test S3 object is modified to simulate ransomware-related data corruption.

**Recovery Procedure:**

1. Create a test object.
2. Calculate and record its original SHA-256 checksum.
3. Simulate corruption by uploading a modified version.
4. Allow the modified version to replicate.
5. Identify a clean previous object version in Ireland.
6. Recover the clean version.
7. Calculate its SHA-256 checksum.
8. Compare the recovered checksum with the trusted original checksum.

**Result:** The recovered object's SHA-256 checksum matched the original checksum.

![Standby Bucket Version History](../Week3/screenshots/Ibrahim/s3-standby-version-history.png)

![SHA-256 Integrity Verification](../Week3/screenshots/Ibrahim/s3-sha256-integrity-check.png)

![Restored S3 Object Version](../Week3/screenshots/Ibrahim/s3-final-restored-versions.png)

This test verifies clean S3 version recovery and data integrity.

The test did not perform an RDS PITR restore or restore the test object from an AWS Backup recovery point.

**Reference:** [Week 3 — Cyber Resilience Testing](../Week3/Step04.md)

---

## 4. Regional Failover Workflow

The full regional recovery procedure consists of two separate control paths.

### Automatic DNS Failover

Route 53 evaluates the Primary endpoint health and returns the Secondary endpoint when the configured failover conditions are met.

### Operator-Triggered Recovery Automation

The database and compute recovery script is initiated by an operator.

The script performs the following operations sequentially:

1. Verify the standby database status.
2. Promote the RDS Read Replica.
3. Wait for the database to become available.
4. Request standby ASG capacity changes from `1/1/1` to `2/2/4`.
5. Wait for the required instances to become healthy.
6. Report script execution duration.

The `ASG_NAME` variable must be configured to enable the ASG scale-up steps.

### Expected Recovery Phases

| Stage | Component | Measurement Status |
| :--- | :--- | :--- |
| Outage Detection | Route 53 Health Checks | Configuration verified; exact outage detection duration not measured |
| Database Promotion | RDS Read Replica | Dry run validated |
| Compute Scale-Out | Standby ASG | Dry run validated |
| DNS Traffic Shift | Route 53 Failover Routing | Configured; full timed failover not established |
| Application Verification | ALB, EC2, RDS | End-to-end test required |
| Data Verification | RDS & S3 | Component-level evidence available |

Database promotion and ASG scale-out are sequential in the documented script, not parallel.

A complete regional RTO measurement must include application availability and successful database read/write operations.

---

## 5. Historical Draft Measurements

The earlier Week 4 draft contained the following recovery figures:

| Metric | Historical Draft Figure | Evidence Status |
| :--- | :--- | :--- |
| Regional RTO | 6 min 40 sec | Not independently established |
| RDS RPO | 4 seconds | Not independently established |
| S3 RPO | 22 seconds | Not independently established |
| Security Remediation | 8 seconds | Not independently established |
| EC2 Replacement | 2 min 35 sec | Not independently established |

These values are retained for documentation traceability.

They should not be presented as verified measurements unless the corresponding timestamped test logs or equivalent evidence are available.

---

## 6. End-to-End Measurement Procedure

For a future authorized failover test:

1. Establish a healthy production baseline.
2. Insert timestamped database verification records.
3. Upload timestamped S3 test objects.
4. Record the outage start time.
5. Trigger the regional failure simulation.
6. Execute database promotion and standby scale-up.
7. Verify DNS routing and ALB target health.
8. Verify successful application reads and writes.
9. Record the complete service recovery time.
10. Identify the latest recovered database record and S3 object.

### Measurement Formulas

```text
Actual Recovery Time =
Service Recovery Timestamp - Outage Start Timestamp

Actual Data Loss Window =
Outage Start Timestamp - Latest Recovered Data Timestamp
```

Compare the measured values against the defined RTO and RPO targets.

---

## 7. Cost Review & Resource Cleanup

The team completed the AWS lab resource cleanup following project completion.

The teardown procedure is documented in:

[Resource Cleanup Checklist](./CLEANUP_CHECKLIST.md)

A future live deployment requires cost review and approval before provisioning additional AWS resources.

---

## 8. Final Validation Summary

SHIELD demonstrates documented component-level infrastructure recovery, cross-region replication, data protection, and cyber recovery capabilities.

The final modular Terraform codebase passed local validation across all six infrastructure stacks.

Full live Terraform deployment and timed end-to-end regional failover measurements remain separate validation activities.
