
# Week 4: Modular Terraform (IaC), Local Validation & Final Delivery

## Overview

This directory contains the modular **Terraform** infrastructure codebase, consolidated implementation evidence, recovery objectives, demonstration runbook, and resource cleanup procedures for the **SHIELD Multi-Region AWS Warm Standby & Self-Healing Architecture**.

### Deployment Regions

- **Primary:** Stockholm (`eu-north-1`)
- **Warm Standby:** Ireland (`eu-west-1`)

The AWS infrastructure was manually implemented and tested at the component level during Weeks 1–3.

Week 4 focuses on converting the architecture into reusable Infrastructure as Code, validating the Terraform configurations locally, and preparing the final project deliverables.

---

## Documentation & Deliverables

- **[RTO/RPO Test Report](./RTO_RPO_TEST_REPORT.md):** Consolidated Weeks 1–3 test evidence, recovery objectives, measurement status, and Terraform validation results.
- **[Live Demo Runbook](./LIVE_DEMO_RUNBOOK.md):** Evidence-based project demonstration and optional live deployment and recovery procedures.
- **[Cleanup Checklist](./CLEANUP_CHECKLIST.md):** Ordered resource teardown steps to minimize ongoing AWS costs.
- **[Architecture Diagram](../architecture-diagram.png):** Complete target architecture.
- **[Week 1 Implementation](../Week1/):** Core infrastructure and monitoring.
- **[Week 2 Implementation](../Week2/):** Operational and security self-healing.
- **[Week 3 Implementation](../Week3/):** Warm Standby DR and cyber resilience.

---

## Directory Structure

```text
week 4/
├── bootstrap/                  # Encrypted S3 Remote State & state locking
├── foundation/                 # VPCs, subnets, security groups & IAM
├── data/                       # KMS, RDS, S3 CRR & AWS Backup
├── compute/                    # ALBs, launch templates & ASGs
├── self-healing/               # Lambda, EventBridge, CloudWatch, SNS & SSM
├── dns/                        # Route 53 health checks & failover routing
├── modules/                    # Reusable Terraform child modules
├── screenshots/                # Terraform validation evidence
│   └── 01-terraform-validate.png
├── .gitignore
├── README.md
├── CLEANUP_CHECKLIST.md
├── LIVE_DEMO_RUNBOOK.md
└── RTO_RPO_TEST_REPORT.md
```

---

## Terraform Stack Responsibilities

| Stack | Scope |
| :--- | :--- |
| `bootstrap` | Encrypted S3 Remote State and state locking |
| `foundation` | Primary and standby networking, security groups, and IAM |
| `data` | Regional KMS keys, RDS primary and replica, S3 replication, AWS Backup |
| `compute` | Primary and standby ALBs, EC2 launch templates, Auto Scaling Groups |
| `self-healing` | Lambda remediation, EventBridge, CloudWatch, SNS, SSM automation |
| `dns` | Route 53 Health Checks and Failover Routing |

---

## Deployment Order

The Terraform stacks must be deployed in dependency order:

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

Each stack must be reviewed and configured before deployment.

The bootstrap stack establishes the remote state backend required by the remaining infrastructure stacks.

---

## Local Terraform Validation

Each stack was initialized locally using:

```bash
terraform init -backend=false -input=false
```

Then validated using:

```bash
terraform validate
```

### Validation Results

| Stack | Result |
| :--- | :--- |
| `bootstrap` | PASS |
| `foundation` | PASS — Provider declaration warning |
| `data` | PASS |
| `compute` | PASS — Provider declaration warning |
| `self-healing` | PASS |
| `dns` | PASS |

**Overall Result: 6/6 stacks passed with zero validation errors.**

![Terraform Validation Summary](./screenshots/01-terraform-validate.png)

Provider declaration warnings were reported in the foundation and compute stacks. These warnings did not prevent successful local validation.

---

## Live Deployment Prerequisites

Before deploying the Terraform infrastructure:

- Configure valid AWS credentials.
- Verify the AWS account and required permissions.
- Review the Terraform variables and regional configurations.
- Configure the remote state backend.
- Confirm resource names and service quotas.
- Review estimated AWS costs.
- Execute and review `terraform plan` before applying changes.

```bash
aws sts get-caller-identity

terraform init

terraform plan
```

Only execute `terraform apply` after reviewing the deployment plan and obtaining approval for creating AWS resources.

---

## Teardown Order

Infrastructure teardown must follow the reverse dependency order:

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

Review the [Cleanup Checklist](./CLEANUP_CHECKLIST.md) for additional resource-specific cleanup requirements, including RDS dependencies, versioned S3 objects, backup recovery points, and KMS key deletion schedules.

---

## Implementation & Validation Scope

- **Weeks 1–3:** Live AWS implementation and documented component-level testing.
- **Week 4:** Modular Terraform refactoring and successful local validation.
- Full live Terraform deployment is not established by the available project evidence.
- Full timed regional failover remains a separate validation activity.
- Successful `terraform validate` confirms configuration validity, not successful provisioning or runtime behavior.

---

## Current Project Status

- Manual AWS implementation completed.
- Component-level implementation evidence documented.
- Terraform configurations completed and locally validated.
- Project documentation and presentation prepared.
- AWS lab resource cleanup completed.
- Ready for final project discussion and optional authorized redeployment.
