# Standby Compute & Failover Routing Runbook

**Project:** SHIELD Cloud, AWS Resilience & Disaster Recovery
**Owner:** Hazem (Standby Compute & Failover Routing, Week 3)
**Primary region:** Stockholm (`eu-north-1`)
**Standby region:** Ireland (`eu-west-1`)
**Pattern:** Warm Standby (minimum-capacity compute in a second region + DNS failover)

---

## 1. Purpose and Scope

This runbook describes the compute tier of the warm-standby environment and how user traffic is moved to it automatically when the primary environment fails. It covers:

1. The standby architecture and the resources involved.
2. Build steps for the standby compute stack (security groups, launch template, target group, ALB, Auto Scaling Group).
3. Route 53 health check and failover routing.
4. How to test the failover and measure the switch-over time.
5. Rollback, cleanup, issues found during the build, and known limitations.

**Out of scope:** the database replica and the failover/scale-up script (Omar), S3 replication, KMS and AWS Backup (Abdelrahman), ransomware simulation (Ibrahim), and the primary environment itself (Week 1 and Week 2 resources).

---

## 2. Recovery Targets

| Target | Value | How it is measured |
|---|---|---|
| Failure detection | About 20 seconds (10 s check interval x 2 failures) | Route 53 health check configuration |
| DNS switch-over | Up to about 60 seconds more (alias records to an ALB use a 60 s TTL) | `nslookup` against a Route 53 name server |
| Expected traffic switch | Roughly 1 to 2 minutes after the primary stops answering | Timed in the three test runs (section 8) |

These are design estimates. The measured values are recorded in section 8.

---

## 3. Architecture Summary

| Component | Region | Name / ID | Notes |
|---|---|---|---|
| Primary ALB | eu-north-1 | `Team-Compute-ALB` | Internet-facing, HTTP 80 |
| Primary target group | eu-north-1 | `Team-Compute-TG` | HTTP 80, VPC `vpc-0bc4b5580c679f013` |
| Primary ASG | eu-north-1 | `Team-Compute-ASG` | 2 to 4 instances |
| Standby VPC | eu-west-1 | Default VPC `vpc-0e0d96671532099a9` | Subnets in `eu-west-1a` (`subnet-0d5726c5ad7c6b1c1`) and `eu-west-1b` (`subnet-09d0dd76118b5eb3c`) |
| Standby ALB security group | eu-west-1 | `standby-alb-sg` (`sg-04f8c6e166c1c369b`) | Inbound HTTP 80 from the internet |
| Standby app security group | eu-west-1 | `standby-app-sg` (`sg-06d158a207b51d65c`) | Inbound HTTP 80 from `standby-alb-sg` only, no SSH |
| Launch template | eu-west-1 | `standby-lt` | Amazon Linux 2023, `t3.micro`, IAM profile `Primary-EC2-SSM-Role`, IMDSv2 required, encrypted volume, User data installs Apache and a test page |
| Target group | eu-west-1 | `standby-tg` | HTTP 80, health check path `/` |
| Standby ALB | eu-west-1 | `standby-alb` | `standby-alb-107005367.eu-west-1.elb.amazonaws.com` |
| Standby ASG | eu-west-1 | `standby-asg` | Warm 1/1/1 (min/desired/max), Full 2/2/4, ELB health checks on |
| Hosted zone | Global | `shield-demo.com` (`Z01645703R5EQPN12DJXN`) | Public hosted zone, not a registered domain |
| Health check | Global | `primary-alb-hc` | Endpoint = `Team-Compute-ALB` DNS name, HTTP 80, path `/`, every 10 s, failure threshold 2 |
| Failover records | Global | `app.shield-demo.com` (type A, alias) | Primary -> `Team-Compute-ALB` (with `primary-alb-hc`), Secondary -> `standby-alb` |

**Normal state:** `app.shield-demo.com` resolves to the primary ALB. `standby-asg` runs one instance.
**Disaster state:** `primary-alb-hc` turns unhealthy, Route 53 answers with the standby ALB, and `standby-asg` is scaled to full size (`failover.sh`, Omar).

Name servers of the hosted zone (used for testing):
`ns-487.awsdns-60.com`, `ns-1837.awsdns-37.co.uk`, `ns-1401.awsdns-47.org`, `ns-1010.awsdns-62.net`

---

## 4. Prerequisites and Safety Rules

- Console or CLI access (CloudShell works) with permissions for EC2, Elastic Load Balancing, Auto Scaling and Route 53.
- Do not modify Week 1 / Week 2 resources, the Quarantine security group, or the Lambda/SSM remediation workflows.
- Never open `0.0.0.0/0` on port 22 or 3306. The Week 2 Lambda treats it as an incident. The standby app instances have no SSH rule; use Session Manager.
- The `primary-alb-hc` health check must point to the **primary** ALB, never to the standby ALB.
- To simulate an outage use **Invert health check status** on `primary-alb-hc`. Do not stop or change the primary environment unless its owner agrees.
- The hosted zone, health check, ALB and EC2 instances are billed while they exist (see section 9).

---

## 5. Phase A: Build the Standby Compute Stack (eu-west-1)

Make sure the console region is **Europe (Ireland)**.

### A1. Security groups (VPC = Default)

| Group | Inbound rule |
|---|---|
| `standby-alb-sg` | HTTP 80 from `0.0.0.0/0` |
| `standby-app-sg` | HTTP 80, source = `standby-alb-sg` (security group reference, not an IP) |

The ALB must carry `standby-alb-sg` only. If the ALB keeps the `default` security group, it cannot reach the instances.

### A2. Launch template `standby-lt`

| Setting | Value |
|---|---|
| AMI | Amazon Linux 2023 (x86_64), Quick Start |
| Instance type | `t3.micro` |
| Key pair | Not included |
| Security group | `standby-app-sg` |
| Storage | Encrypted |
| IAM instance profile | `Primary-EC2-SSM-Role` |
| Metadata version | V2 only (token required) |
| User data | Plain text (do **not** tick "already base64 encoded") |

```bash
#!/bin/bash
set -euo pipefail

dnf install -y httpd
systemctl enable --now httpd

TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
INSTANCE_ID=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
  "http://169.254.169.254/latest/meta-data/instance-id")
AZ=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" \
  "http://169.254.169.254/latest/meta-data/placement/availability-zone")

cat > /var/www/html/index.html <<HTML
<html>
  <body>
    <h1>Standby Compute App (DR - Ireland)</h1>
    <p>Instance ID: $INSTANCE_ID</p>
    <p>Availability Zone: $AZ</p>
  </body>
</html>
HTML
```

Leave Subnet and Availability Zone as "Don't include in launch template" (the ASG chooses them). Set the template version to **Default** after every change.

### A3. Target group `standby-tg`

Target type Instances, protocol HTTP, port 80, VPC Default, health check HTTP on path `/`, success code 200. No targets are registered manually.

### A4. Application Load Balancer `standby-alb`

Internet-facing, IPv4, VPC Default, two Availability Zones (`eu-west-1a`, `eu-west-1b`), security group `standby-alb-sg`, listener HTTP 80 forwarding to `standby-tg`.

### A5. Auto Scaling Group `standby-asg`

Launch template `standby-lt` (Default version), VPC Default with subnets in two Availability Zones, attached to `standby-tg`, **Turn on Elastic Load Balancing health checks** enabled, group size Desired 1 / Min 1 / Max 1, no scaling policies.

### A6. Verify the standby stack

```bash
aws elbv2 describe-target-health --region eu-west-1 \
  --target-group-arn <standby-tg ARN> \
  --query 'TargetHealthDescriptions[].{Id:Target.Id,State:TargetHealth.State}' --output table

aws autoscaling describe-auto-scaling-groups --region eu-west-1 \
  --auto-scaling-group-names standby-asg \
  --query 'AutoScalingGroups[0].{Min:MinSize,Desired:DesiredCapacity,Max:MaxSize,Instances:Instances[].{Id:InstanceId,State:LifecycleState,Health:HealthStatus}}'
```

Expected: one target in state `healthy`, and opening the standby ALB DNS name in a browser shows the **Standby Compute App** page.

---

## 6. Phase B: Route 53 Health Check and Failover Routing

### B1. Hosted zone

Route 53 > Hosted zones > Create hosted zone: `shield-demo.com`, type Public. The domain is not registered, so it can only be queried by asking one of the four zone name servers directly.

### B2. Health check `primary-alb-hc`

| Setting | Value |
|---|---|
| Monitor | Endpoint, by domain name |
| Domain name | DNS name of `Team-Compute-ALB` (Stockholm) |
| Protocol / port / path | HTTP / 80 / `/` |
| Request interval | Fast (10 seconds) |
| Failure threshold | 2 |
| Latency graphs | Off (extra cost) |
| Invert health check status | Off (switched on only during a test) |

The primary ALB must accept HTTP from the internet, because Route 53 health checkers probe from outside AWS. The status must read **Healthy** before any test.

### B3. Failover records (both named `app`, type A, alias)

| Setting | Primary | Secondary |
|---|---|---|
| Alias target | Application/Classic Load Balancer, `eu-north-1`, `Team-Compute-ALB` | Application/Classic Load Balancer, `eu-west-1`, `standby-alb` |
| Routing policy | Failover | Failover |
| Failover record type | Primary | Secondary |
| Health check | `primary-alb-hc` | None |
| Evaluate target health | Yes | Yes |
| Record ID | `primary` | `secondary` |

### B4. Verify the normal state

```bash
nslookup app.shield-demo.com ns-487.awsdns-60.com
nslookup <Team-Compute-ALB DNS name>
nslookup standby-alb-107005367.eu-west-1.elb.amazonaws.com
```

The first command must return the addresses of the **primary** ALB (compare with the second). Save the output as evidence.

---

## 7. Failover Procedure

### 7.1 Automatic path (no action needed for DNS)

1. The primary stops answering on HTTP 80.
2. After two failed checks (about 20 seconds) `primary-alb-hc` becomes unhealthy.
3. Route 53 stops returning the Primary record and answers with the Secondary record (`standby-alb`).
4. Clients get the new answer once their cached record expires (alias TTL 60 seconds).

### 7.2 Manual steps during a real disaster

1. Note the incident start time (UTC) and notify the team.
2. Confirm in Route 53 > Health checks that `primary-alb-hc` is **Unhealthy**.
3. Confirm the standby is serving traffic: `nslookup app.shield-demo.com <name server>` returns the `standby-alb` addresses, and the standby target group has healthy targets.
4. Scale the standby ASG to full size. This is done by Omar's `failover.sh` (step 3, `update-auto-scaling-group` to 2/2/4). Manual equivalent:
   ```bash
   aws autoscaling update-auto-scaling-group --region eu-west-1 \
     --auto-scaling-group-name standby-asg --min-size 2 --desired-capacity 2 --max-size 4
   ```
5. Wait until all instances are `InService` and `Healthy`, and the standby target group shows the same number of healthy targets.
6. Record the evidence (times, `nslookup` output, target health).

---

## 8. Test Procedure and Results

Simulate the outage without touching the primary environment:

1. Confirm `primary-alb-hc` is Healthy and `nslookup app.shield-demo.com <name server>` returns the primary ALB.
2. Route 53 > Health checks > `primary-alb-hc` > Edit > tick **Invert health check status** > Save. Note the time (**T0**).
3. Repeat `nslookup app.shield-demo.com <name server>` every 10 seconds until the answer changes to the standby ALB. Note the time (**T1**).
4. Open the standby ALB page and confirm it responds.
5. Untick **Invert health check status** and confirm the answer returns to the primary ALB (failback, **T2**).

Switch-over time = T1 - T0. Run three times.

| Run | T0 (invert on) | T1 (answer = standby) | Switch-over time | T2 (back to primary) | Notes |
|---|---|---|---|---|---|
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |

Evidence to attach in `Week3/screenshots`: the `nslookup` outputs before and after, the health check status (Healthy and Unhealthy), the failover records, and the standby target group with healthy targets.

---

## 9. Rollback and Cleanup

**After a test:** untick **Invert health check status**, confirm the DNS answer is back on the primary ALB, and scale `standby-asg` back to warm size:

```bash
aws autoscaling update-auto-scaling-group --region eu-west-1 \
  --auto-scaling-group-name standby-asg --min-size 1 --desired-capacity 1 --max-size 1
```

**End of project cleanup (in this order):**

1. Route 53: delete the two `app` failover records, then the health check `primary-alb-hc`, then the hosted zone `shield-demo.com` (it cannot be deleted while it contains records other than NS and SOA).
2. eu-west-1: set `standby-asg` to 0/0/0, delete the ASG, delete the ALB `standby-alb`, delete the target group `standby-tg`.
3. Delete the launch template `standby-lt`.
4. Delete the security groups `standby-app-sg` and `standby-alb-sg` (after the ALB and instances are gone, and after the database replica security group rule that references `standby-app-sg` has been removed by its owner).
5. Check Cost Explorer the next day for remaining charges.

---

## 10. Issues Found During the Build

| Symptom | Cause | Fix |
|---|---|---|
| `502 Bad Gateway` on the standby ALB | The ALB had the `default` security group instead of `standby-alb-sg` | Set `standby-alb-sg` on the ALB |
| ASG kept terminating and recreating instances | Instances were Unhealthy in the target group, so the ASG replaced them in a loop | Fixed the security groups and launch template; suspended the ReplaceUnhealthy/Terminate processes while debugging, then resumed them |
| Session Manager could not connect | The first launch template version had no IAM instance profile | Created new template versions with `Primary-EC2-SSM-Role` and set the default version |
| Instance refresh stuck at 0% | `ReplaceUnhealthy`/`Terminate` were still suspended | Resumed the processes and restarted the refresh with Min healthy 0% and warmup 60 s |
| Replacement instances did not start Apache | New template version was not the one used by the ASG | Pointed the ASG to the Default template version and ran an instance refresh |

---

## 11. Test Status and Known Limitations

| Item | Status |
|---|---|
| Standby security groups, launch template, target group, ALB, ASG | Built; target health and application page to be confirmed with screenshots |
| Route 53 hosted zone, health check `primary-alb-hc`, failover records | Created; Healthy status and normal-state `nslookup` to be confirmed with screenshots |
| Failover test with measured switch-over time (3 runs) | Not yet executed |
| Full-capacity scale-up (2/2/4) through `failover.sh` | Depends on Omar's real failover test |
| Runbook executed by another team member | Pending |

Known limitations:

- `shield-demo.com` is not a registered domain, so tests query the Route 53 name servers directly. Real users would need a registered domain delegated to this zone.
- The standby instances serve a static test page. The standby application does not connect to the database yet; after promotion of the replica, the application would need the replica endpoint.
- The standby runs in the Default VPC with public subnets, protected by security groups only.
- Warm size is a single instance, so the standby has no instance-level redundancy until it scales out.
- The primary and the standby share the IAM instance profile `Primary-EC2-SSM-Role`.
- The switch-over time includes DNS caching, which depends on the client resolver.
