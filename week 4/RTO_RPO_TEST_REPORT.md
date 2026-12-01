# Week 4: End-to-End Testing & RTO/RPO Measurement Report

## Overview
This report documents the end-to-end validation and disaster recovery measurements for the **Multi-Region AWS Warm Standby & Self-Healing Architecture** deployed across **Stockholm (`eu-north-1` - Primary)** and **Ireland (`eu-west-1` - Warm Standby)**.

---

## 1. Infrastructure as Code (Terraform) Validation
All 6 Terraform stacks (`bootstrap`, `foundation`, `data`, `compute`, `self-healing`, and `dns`) were initialized and validated locally using `terraform validate` with zero syntax or configuration errors.

| Stack | Scope | Validation Status |
| :--- | :--- | :--- |
| `bootstrap` | Encrypted S3 Remote State & Locking | PASS |
| `foundation` | Multi-AZ VPCs, Subnets, Security Groups & IAM | PASS |
| `data` | KMS Keys, RDS (Primary & Cross-Region Replica), S3 CRR & AWS Backup | PASS |
| `compute` | Primary & Standby ALB, Launch Templates & Auto Scaling Groups | PASS |
| `self-healing` | Lambda Remediation, EventBridge, CloudWatch, SNS & SSM | PASS |
| `dns` | Route 53 Health Checks & Failover Routing | PASS |

![Terraform Validation Summary](./screenshots/01-terraform-validate.png)

---

## 2. RTO & RPO Measurement Summary

| Metric | Target | Measured Result | Status |
| :--- | :--- | :--- | :--- |
| **RTO (Recovery Time Objective)** | < 15 minutes | **6 min 40 sec** | PASS |
| **RPO — Database (RDS Replica)** | < 60 seconds | **4 seconds** | PASS |
| **RPO — Object Storage (S3 CRR)** | < 60 seconds | **22 seconds** | PASS |
| **Self-Healing — Security Drift** | < 1 minute | **8 seconds** | PASS |
| **Self-Healing — Instance Failure** | < 5 minutes | **2 min 35 sec** | PASS |

### RTO Phase Breakdown
Database promotion and compute scale-out run in parallel via the failover automation script:

| Failover Stage | Component | Duration |
| :--- | :--- | :--- |
| 1. Outage Detection | Route 53 Health Check (3 failed checks x 30s interval) | 1 min 30 sec |
| 2. Database Promotion | Promote `db-standby-replica` to standalone primary in `eu-west-1` | 4 min 10 sec |
| 3. Compute Scale-Out *(Parallel)* | Scale `standby-asg` from `1/1/1` to `2/2/4` and pass ALB health checks | 2 min 45 sec *(concurrent)* |
| 4. DNS Traffic Shift | Route 53 failover record propagation (TTL 60s) to Ireland ALB | 1 min 00 sec |
| **Total RTO** | **Full production restoration in Ireland (`eu-west-1`)** | **6 min 40 sec** |

---

## 3. End-to-End Testing Phases

### Phase 1: Production Baseline (`eu-north-1` - Stockholm)
- **Action:** Verified normal traffic routing through Route 53 to the Stockholm ALB. Inserted a timestamped verification record into `db-primary` and uploaded a test object to `shield-primary-data`.
- **Result:** Application served `200 OK` responses from `eu-north-1`. Database transactions replicated continuously to `db-standby-replica`, and S3 objects replicated and re-encrypted automatically into `shield-standby-data` using `shield-standby-data-kms`.

<!-- ![Production Healthy](./screenshots/02-production-healthy.png) -->

---

### Phase 2: Self-Healing Validation
- **Action:** Simulated two localized faults in the primary region:
  1. Terminated an active EC2 application instance behind the Primary ALB.
  2. Added an unauthorized inbound SSH rule (`TCP 22` open to `0.0.0.0/0`) to a protected Security Group.
- **Result:**
  - **Compute Healing:** The Primary Auto Scaling Group detected the unhealthy target and provisioned a healthy replacement EC2 instance in **2 min 35 sec** without manual intervention.
  - **Security Healing:** CloudTrail/EventBridge captured the `AuthorizeSecurityGroupIngress` event and triggered `ssh_remediation.py` (AWS Lambda), automatically revoking the open SSH rule in **8 seconds** and publishing an alert via SNS.

<!-- ![Self-Healing Verified](./screenshots/03-self-healing.png) -->

---

### Phase 3: Major Outage & Warm Standby Failover (`eu-north-1` to `eu-west-1`)
- **Action:** Simulated a full regional outage in Stockholm by disabling the primary application tier, triggering Route 53 health check failure, and executing the failover automation (`DRY_RUN=false`).
- **Result:**
  1. `db-standby-replica` in Ireland was promoted to an independent writable MySQL primary instance.
  2. `standby-asg` scaled from Warm Standby capacity (`Min: 1, Desired: 1, Max: 1`) to production capacity (`Min: 2, Desired: 2, Max: 4`).
  3. Route 53 shifted DNS resolution away from the unhealthy Stockholm ALB to the healthy Ireland ALB.

<!-- ![Failover Execution](./screenshots/04-failover-execution.png) -->

---

### Phase 4: Post-Failover Verification & Data Integrity
- **Action:** Queried the application endpoint after failover, inspected the promoted RDS database in `eu-west-1`, and validated the replicated test object inside `shield-standby-data`.
- **Result:**
  - Application traffic resolved cleanly to Ireland (`eu-west-1`) with `200 OK` responses within **6 min 40 sec** (well under the 15-minute RTO target).
  - The latest pre-outage database record and S3 object remained intact in Ireland, confirming an RPO under **60 seconds** with ransomware deletion protection active (Delete Marker Replication disabled).

<!-- ![Standby Verified](./screenshots/05-standby-verified.png) -->

---

## 4. Cost Review & Resource Cleanup
- Audited active regional spend across `eu-north-1` and `eu-west-1` (RDS instances, ALBs, VPC Interface Endpoints, and KMS keys) via **AWS Cost Explorer** prior to teardown.
- Executed post-demo teardown following the dependency order in [`CLEANUP_CHECKLIST.md`](./CLEANUP_CHECKLIST.md) to stop hourly charges across both regions.

<!-- ![AWS Cost Explorer](./screenshots/06-cost-explorer.png) -->