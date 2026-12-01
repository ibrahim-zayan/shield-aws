# Week 4: Live Demo Runbook (End-to-End Execution Script)

## Overview
This runbook defines the step-by-step sequence, commands, and speaker handoffs for the live demonstration of the **Multi-Region AWS Warm Standby Disaster Recovery & Self-Healing Architecture** across **Stockholm (`eu-north-1` - Primary)** and **Ireland (`eu-west-1` - Warm Standby)**.

**Demo Flow:** `Production` -> `Self-Healing` -> `Major Outage` -> `Warm Standby Failover` -> `Verification`
**Estimated Duration:** 15 to 20 minutes

---

## Pre-Demo Preparation (15 Minutes Before Presenting)

Complete these checks before sharing your screen:

- **Browser Tabs (Stockholm — `eu-north-1`):**
  1. Application URL (Route 53 endpoint)
  2. EC2 Auto Scaling Groups & Target Groups
  3. Security Groups (Application/Bastion SG)
  4. RDS (`db-primary`) & S3 (`shield-primary-data`)
- **Browser Tabs (Ireland — `eu-west-1`):**
  5. RDS (`db-standby-replica`) & S3 (`shield-standby-data`)
  6. EC2 Auto Scaling Groups (`standby-asg` showing `1/1/1` Warm Standby capacity)
- **Global Tabs:**
  7. Route 53 Hosted Zone & Health Checks
  8. AWS Cost Explorer (optional backup screenshot ready)
- **Local Environment:**
  - VS Code open on `week 4/` with Terminal ready.
  - AWS CLI authenticated (`aws sts get-caller-identity`).
  - Failover script (`failover.sh`) ready in the working directory.
  - Stopwatch / timer ready to record live RTO.

---

## Suggested Team Role Allocation

| Stage | Focus Area | Lead Presenter |
| :--- | :--- | :--- |
| **Stage 1** | Architecture, Terraform IaC & Production Baseline | Member 1 |
| **Stage 2** | Automated Self-Healing (Security Drift & Compute) | Member 2 |
| **Stage 3** | Major Outage & Warm Standby Failover Execution | Member 3 |
| **Stage 4 & 5** | Verification, RTO/RPO Results & Cost Cleanup | Member 4 |

---

## Stage 1: Production Baseline & IaC Overview (~3 Minutes)

**Goal:** Prove the system is automated via Terraform and serving healthy production traffic from Stockholm (`eu-north-1`).

1. **Show Terraform Modularity (VS Code):**
   - Briefly highlight the 6 validated stacks (`bootstrap`, `foundation`, `data`, `compute`, `self-healing`, `dns`) and the `modules/` directory.
   - Optionally display the clean validation summary from `RTO_RPO_TEST_REPORT.md`.
2. **Verify Live Production Endpoint:**
   - Open the Route 53 application URL and confirm `200 OK` served from **Stockholm (`eu-north-1`)**.
   - Show Route 53 Health Check status: **Healthy**.
3. **Seed Live Test Data (for RPO Proof):**
   - Insert a timestamped record into `db-primary` (or create a record via the app) and note the exact UTC timestamp.
   - Upload a small test file (e.g., `demo-rpo-check.txt`) to `shield-primary-data` in Stockholm.
   - Switch to Ireland (`eu-west-1`) and confirm `demo-rpo-check.txt` replicated and re-encrypted with `shield-standby-data-kms` inside `shield-standby-data`.

**Key Talking Point:** *"Notice that Ireland is running in Warm Standby mode: RDS is actively replicating, S3 CRR is continuously syncing with Delete Marker Replication disabled against ransomware, and compute is scaled down to `1/1/1` to save cost."*

---

## Stage 2: Self-Healing Validation (~3 Minutes)

**Goal:** Demonstrate zero-touch recovery from localized security and infrastructure failures without triggering a full regional failover.

### Demo 2A: Security Drift Auto-Remediation (Fastest — ~5 to 10 Seconds)
1. Open the protected Security Group in **Stockholm (`eu-north-1`)**.
2. Manually add an unauthorized inbound rule: **SSH (TCP 22)** with source **`0.0.0.0/0`** and save.
3. Wait **5 to 10 seconds**, then refresh the Inbound Rules tab.
4. **Verify:** The open SSH rule is automatically revoked by EventBridge + Lambda (`ssh_remediation.py`), and an SNS alert email is received.

### Demo 2B: Compute Self-Healing (Optional / Parallel)
1. Terminate one healthy EC2 instance inside the Primary Auto Scaling Group.
2. Open the ASG **Activity** tab.
3. **Verify:** ASG automatically detects the terminated instance and launches a replacement instance while the ALB continues serving traffic via remaining healthy targets.

---

## Stage 3: Major Outage & Warm Standby Failover (~6 to 8 Minutes)

**Goal:** Simulate a catastrophic primary region failure in Stockholm and execute automated recovery to Ireland.

1. **Start the RTO Stopwatch.**
2. **Simulate Stockholm Outage:**
   - Disable the primary application tier (e.g., scale Primary ASG desired capacity to `0` or fail the Primary ALB target group health check).
   - Monitor the **Route 53 Health Check** tab until status transitions from `Healthy` to **`Unhealthy`** (~90 seconds).
3. **Trigger Warm Standby Failover Script:**
   Run the failover automation in the terminal:
   ```bash
   DRY_RUN=false ./failover.sh