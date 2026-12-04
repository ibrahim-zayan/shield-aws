
# 🛡️ SHIELD — AWS Self-Healing Infrastructure, Disaster Recovery (Warm Standby) & Cyber Resilience

**Digital Egypt Pioneers Initiative (DEPI)**  
**Track: Cloud Security & Infrastructure**

## 📌 Project Overview

SHIELD is a resilient cloud infrastructure project built on **Amazon Web Services (AWS)**, designed to improve service availability, automate failure recovery, and protect critical data against infrastructure outages and cyber incidents.

The project focuses on two core protection layers:

1. **Automated Self-Healing (Operational & Security):** Automated detection and remediation of unhealthy EC2 instances, application service failures, and security misconfigurations, including unauthorized public SSH access.

2. **Warm Standby Disaster Recovery (DR) & Cyber Resilience:** A scaled-down recovery environment in a secondary AWS region, supported by DNS failover, cross-region database replication, compute scale-up procedures, encrypted storage replication, backup policies, and verified data integrity recovery using SHA-256.

The architecture was implemented and tested at the component level during Weeks 1–3, then refactored into reusable **Terraform (Infrastructure as Code)** configurations during Week 4.

---

## 🗺️ Architecture Diagram

![Project Architecture Diagram](./architecture-diagram.png)

### Regional Architecture

| Environment | AWS Region | Purpose |
| :--- | :--- | :--- |
| Primary | Stockholm (`eu-north-1`) | Active production environment |
| Warm Standby | Ireland (`eu-west-1`) | Disaster recovery environment |

The diagram represents the intended complete architecture. The manually deployed lab and the final Terraform design may differ in selected infrastructure configurations.

---

## 🏗️ Architecture Highlights

- **3-Tier Multi-AZ Network Design:** Dedicated Public Subnets for ALB, Private Application Subnets for EC2 Auto Scaling Groups, and Private Database Subnets for RDS MySQL.
- **Private Infrastructure Management:** No routine inbound SSH access or SSH keys. Private instances are managed through **AWS Systems Manager (SSM)** using VPC Interface Endpoints and an S3 Gateway Endpoint.
- **Event-Driven Self-Healing:** CloudWatch, CloudTrail, EventBridge, Lambda, and SSM Run Command automate operational and security remediation.
- **Security Auto-Remediation:** Automated revocation of unauthorized public IPv4 SSH rules using Lambda and EventBridge.
- **Incident Isolation:** A dedicated `Quarantine-SG` is prepared for manual isolation of confirmed compromised instances.
- **Warm Standby Disaster Recovery:** Route 53 Health Checks and Failover Routing, standby ALB, scaled-down ASG, and a Cross-Region RDS Read Replica.
- **Data Protection:** S3 Versioning, Cross-Region Replication, regional KMS encryption keys, disabled Delete Marker Replication, and AWS Backup policies.
- **Cyber Resilience:** Recovery of clean S3 object versions following simulated data corruption, verified using SHA-256 checksums.
- **Infrastructure as Code (IaC):** Six modular Terraform stacks with encrypted S3 Remote State and reusable infrastructure modules.

---

## 🛠️ Tech Stack & AWS Services

| Category | AWS Services & Tools |
| :--- | :--- |
| **Networking & DNS** | Amazon VPC, Subnets, Internet Gateway, Route Tables, VPC Endpoints, Amazon Route 53 |
| **Compute & Load Balancing** | Amazon EC2 (Amazon Linux 2023), Application Load Balancer (ALB), Auto Scaling Groups (ASG) |
| **Database & Storage** | Amazon RDS MySQL, Cross-Region Read Replica, PITR, Amazon S3, AWS Backup |
| **Security & Identity** | AWS IAM, Security Groups, Quarantine SG, AWS KMS, AWS CloudTrail |
| **Monitoring & Self-Healing** | Amazon CloudWatch, Amazon EventBridge, AWS Lambda (Python/boto3), AWS Systems Manager, Amazon SNS |
| **Infrastructure as Code** | Terraform CLI, HashiCorp AWS Provider, Archive Provider, S3 Remote State |
| **Cost Management** | AWS Budgets, AWS Cost Explorer |
| **Data Integrity** | SHA-256 Checksums |

---

## 📅 4-Week Implementation Roadmap

### **Week 1: Core Cloud Architecture, High Availability & Monitoring**

- Design and provision the Multi-AZ `Primary-vpc` (`10.0.0.0/16`) across `eu-north-1a` and `eu-north-1b`.
- Configure six subnets covering the Public, Private Application, and Private Database tiers.
- Configure S3 Gateway Endpoint and SSM Interface Endpoints (`ssm`, `ssmmessages`, `ec2messages`) for private instance management without a NAT Gateway.
- Configure tier-to-tier Security Groups and IAM roles.
- Deploy the Primary internet-facing ALB, EC2 Auto Scaling Group, and RDS MySQL database.
- Establish baseline monitoring using CloudWatch Dashboards, Alarms, CloudTrail, and AWS Budgets.

**Documentation:** [Week 1](./Week1/)

### **Week 2: Automated Fault Detection & Self-Healing**

- **Compute Self-Healing:** Configure ALB and ASG health checks to detect and replace unhealthy EC2 instances.
- **Service-Level Self-Healing:** Integrate CloudWatch, EventBridge, and SSM Run Command to restart failed Apache services.
- **Tier-2 Escalation:** Use `sudo systemctl restart httpd || sudo poweroff` to escalate unsuccessful service recovery to instance replacement.
- **Security Auto-Remediation:** Detect unauthorized Security Group ingress changes through CloudTrail and EventBridge.
- Implement a Python/boto3 Lambda function to automatically revoke public IPv4 SSH rules.
- Prepare `Quarantine-SG` for manual incident isolation.
- Configure SNS notifications and document operational recovery tests.

**Documentation:** [Week 2](./Week2/)

### **Week 3: Warm Standby Disaster Recovery & Cyber Resilience**

- Deploy a scaled-down standby environment in Ireland (`eu-west-1`) consisting of a Standby ALB, EC2 ASG, and RDS Cross-Region Read Replica.
- Configure the standby ASG with normal capacity of `1/1/1` (Min/Desired/Max).
- Configure Route 53 Health Checks with a 10-second interval and failure threshold of 2.
- Configure Primary and Secondary Failover Routing records.
- Enable automated backups and PITR for the RDS recovery environment.
- Develop and dry-run validate the operator-triggered database promotion and compute scale-up script.
- Configure S3 Versioning, Cross-Region Replication, regional KMS keys, and AWS Backup policies.
- Disable S3 Delete Marker Replication.
- Simulate object corruption and restore a clean previous S3 version.
- Verify recovered data integrity using SHA-256 checksums.

**Documentation:** [Week 3](./Week3/)

### **Week 4: Modular Terraform (IaC), Local Validation & Final Delivery**

- Refactor the architecture into six modular Terraform stacks.
- Implement reusable Terraform child modules.
- Configure encrypted S3 Remote State and state locking.
- Initialize and validate all six Terraform stacks locally.
- Consolidate the implementation evidence and recovery objectives from Weeks 1–3.
- Prepare the final architecture, presentation, demonstration runbook, and cleanup checklist.
- Document the distinction between verified component tests and pending end-to-end recovery measurements.

**Validation Result:** 6/6 Terraform stacks passed local validation with no validation errors.

**Documentation:** [Week 4](./week%204/)

---

## 🧪 Testing & Validation Summary

| Test | Status |
| :--- | :--- |
| EC2 Auto Scaling recovery | Verified |
| SSM application service recovery | Verified |
| Instance replacement escalation | Verified |
| Lambda SSH remediation workflow | Configured and documented |
| SNS alerting configuration | Verified |
| Standby compute deployment | Verified |
| Cross-Region RDS Read Replica | Verified |
| RDS PITR configuration | Verified |
| Database promotion and scale-up script | Dry run passed |
| S3 Cross-Region Replication | Verified |
| Regional KMS encryption | Verified |
| S3 AWS Backup job | Completed |
| S3 corruption recovery | Verified |
| SHA-256 data integrity | Verified |
| Full regional failover and measured RTO/RPO | Not established by the available test evidence |
| Terraform local validation | 6/6 Passed |

### Recovery Objectives

| Metric | Target |
| :--- | :--- |
| Regional Recovery Time Objective (RTO) | < 15 minutes |
| Database Recovery Point Objective (RPO) | < 60 seconds |
| S3 recovery point target | < 60 seconds |
| Security remediation target | < 60 seconds |
| EC2 replacement target | < 5 minutes |

Recovery objectives are design targets. Exact end-to-end recovery measurements require a complete timed failover test.

---

## 👥 Team Roles & Responsibilities

The project follows a rotational responsibility model, allowing each team member to gain practical experience across networking, security, compute, databases, monitoring, automation, and Infrastructure as Code.

| Team Member | Week 1 | Week 2 | Week 3 | Week 4 |
| :--- | :--- | :--- | :--- | :--- |
| **Abdelrahman Moneer** | Network & IAM | Service-Level Self-Healing | Data Protection & Encryption | Testing, RTO/RPO & Live Demo |
| **Hazem Elsayed** | Database & RDS | Notifications, Testing & Reporting | Standby Compute & Failover Routing | Terraform Data & Storage, Cost Cleanup |
| **Ibrahim Zayan** | Compute & ALB | Lambda Security Remediation | Cyber Resilience & Ransomware Simulation | Terraform Network, Security & Remote State |
| **Omar Muhamed** | Monitoring, Auditing & Architecture | Compute Self-Healing | Database DR & Scale-Up Automation | Terraform Compute & Self-Healing |

---

## 📂 Repository Structure

```text
shield-aws/
├── README.md
├── architecture-diagram.png
├── Week1/
├── Week2/
├── Week3/
└── week 4/
    ├── bootstrap/
    ├── foundation/
    ├── data/
    ├── compute/
    ├── self-healing/
    ├── dns/
    ├── modules/
    ├── screenshots/
    ├── README.md
    ├── CLEANUP_CHECKLIST.md
    ├── LIVE_DEMO_RUNBOOK.md
    └── RTO_RPO_TEST_REPORT.md
```

---

## 📚 Final Project Deliverables

- [Architecture Diagram](./architecture-diagram.png)
- [Week 1 — Core Infrastructure](./Week1/)
- [Week 2 — Automated Self-Healing](./Week2/)
- [Week 3 — Warm Standby & Cyber Resilience](./Week3/)
- [Week 4 — Modular Terraform](./week%204/)
- [Testing & RTO/RPO Report](./week%204/RTO_RPO_TEST_REPORT.md)
- [Live Demo Runbook](./week%204/LIVE_DEMO_RUNBOOK.md)
- [Resource Cleanup Checklist](./week%204/CLEANUP_CHECKLIST.md)

---

## ⚠️ Implementation Scope & Limitations

- The live AWS implementation and component testing were performed during Weeks 1–3.
- The Week 3 database runbook documents a Single-AZ primary RDS instance.
- The manually deployed standby environment used the default VPC and a static application test page.
- The demonstration Route 53 hosted zone was not delegated to a registered public domain.
- Full regional failover timing and database RPO under write load require further validation.
- The recovery script is operator-triggered; Route 53 does not directly promote RDS or modify ASG capacity.
- Week 4 Terraform configurations represent the modular target architecture and passed local validation.
- Successful Terraform validation does not establish successful live deployment.
- The AWS lab resources have been cleaned up following project completion.

---

## 🎓 Program

**Digital Egypt Pioneers Initiative (DEPI)**

**Cloud Security & Infrastructure Track**

**Project: SHIELD**
