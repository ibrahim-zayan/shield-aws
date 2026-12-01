# Week 4: Modular Terraform (IaC), End-to-End Testing & Final Delivery

## Overview
This directory contains the modular **Terraform** infrastructure codebase, end-to-end disaster recovery test results, live demo execution runbook, and post-demo cleanup procedures for the **Multi-Region AWS Warm Standby & Self-Healing Architecture** across **Stockholm (`eu-north-1` - Primary)** and **Ireland (`eu-west-1` - Warm Standby)**.

---

## Documentation & Deliverables
- **[RTO/RPO Test Report](./RTO_RPO_TEST_REPORT.md):** Terraform validation results, RTO/RPO measurements, and end-to-end failover testing phases.
- **[Live Demo Runbook](./LIVE_DEMO_RUNBOOK.md):** Step-by-step live presentation sequence across Production, Self-Healing, Failover, and Verification.
- **[Cleanup Checklist](./CLEANUP_CHECKLIST.md):** Ordered resource teardown steps to stop regional billing across both regions.

---

## Directory Structure

```text
week 4/
├── bootstrap/                  # Encrypted S3 remote state backend & state locking
├── foundation/                 # Multi-AZ VPCs, subnets, security groups & IAM roles
├── data/                       # KMS keys, RDS primary & replica, S3 CRR & AWS Backup
├── compute/                    # Primary & standby ALBs, launch templates & ASGs
├── self-healing/               # Lambda remediation, EventBridge, CloudWatch, SNS & SSM
├── dns/                        # Route 53 health checks & failover routing policies
├── modules/                    # Reusable Terraform child modules
├── screenshots/                # Validation and testing evidence
├── CLEANUP_CHECKLIST.md
├── LIVE_DEMO_RUNBOOK.md
└── RTO_RPO_TEST_REPORT.md
