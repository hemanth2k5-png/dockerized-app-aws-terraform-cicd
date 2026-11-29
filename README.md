# Dockerized Flask app on AWS: Terraform + GitHub Actions CI/CD

![Terraform](https://img.shields.io/badge/Terraform-1.10+-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-ap--south--2-FF9900?logo=amazonwebservices&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-container-2496ED?logo=docker&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-CI%2FCD-2088FF?logo=githubactions&logoColor=white)
![Python](https://img.shields.io/badge/Python-Flask-3776AB?logo=python&logoColor=white)

A Flask app in a Docker container on AWS. Terraform provisions the infrastructure. GitHub Actions deploys every merge to `main` with **no stored AWS keys** (OIDC) and **no SSH** (SSM Run Command). CloudWatch monitors it, and two deliberate failure tests are written up as incident reports.

I built it to practise the core loop of cloud support and DevOps work: **provision, deploy, monitor, break it on purpose, diagnose, fix, document.**

> [!NOTE]
> The stack is destroyed after every session to control cost, so the app is not live. While it is down, `build-deploy` runs on `main` fail because the deploy role and instance don't exist. This is expected ([cost and teardown](docs/setup.md#cost-and-teardown)).

## Architecture

<p align="center"><img src="docs/architecture.png" alt="GitHub Actions deploys to an EC2 instance in ap-south-2 using OIDC, ECR and SSM; CloudWatch and SNS monitor it" width="850"></p>

<details>
<summary><b>CI/CD flow diagram</b></summary>
<p align="center"><img src="docs/pipeline-flow.png" alt="CI/CD flow: deploy.yml steps and terraform-ci.yml checks" width="850"></p>
</details>

## Highlights

| | |
|---|---|
| **Deploy pipeline** | Test → OIDC login → build image → push to ECR (tagged with the commit SHA) → SSM replaces the container → fail unless `/health` returns 200 |
| **Infrastructure as code** | VPC, security group (port 80 only), EC2 (Amazon Linux 2023, IMDSv2, encrypted disk), ECR, IAM, CloudWatch, SNS |
| **Terraform checks on every PR** | `fmt`, `validate`, TFLint, Checkov, and a read-only `plan` |
| **Remote state** | S3 with versioning, encryption and native locking, created by a separate `bootstrap/` stack |
| **Monitoring** | Container logs in CloudWatch, plus CPU and status-check alarms that email through SNS |
| **Failure testing** | Two injected incidents, timed, diagnosed and written up |

## Design decisions

| Decision | Why |
|---|---|
| **OIDC, not access keys** | Each run gets a short-lived token. The trust policy pins it to this repo and to `main` for deploys, so nothing long-lived can leak. |
| **SSM, not SSH** | No port 22 and no key pair to manage, and every command is logged. The deploy role may run one SSM document on one instance. |
| **Least privilege** | The instance can only pull from its own ECR repo, and the deploy role can only push and deploy. PR plans use a separate read-only role. |
| **Commit-SHA image tags** | Every image maps to one commit, so a rollback is a redeploy of an earlier SHA. |
| **Two Terraform stacks** | `bootstrap/` holds the state bucket and lives permanently, so destroying the main stack can never delete its own state. |

## Incidents (planned failure tests)

| | What I broke | Outage | Alarm fired? | How it was found and fixed |
|---|---|---|---|---|
| [**INCIDENT-001**](docs/incidents/INCIDENT-001.md) | Stopped the app container | ~193 s | No | `docker ps` through SSM showed it `Exited (0)`, restarted with `docker start` |
| [**INCIDENT-002**](docs/incidents/INCIDENT-002.md) | Deleted the port 80 inbound rule | ~331 s | No | CloudTrail showed who removed it, `terraform plan` showed the drift, one `apply` restored it |

**Lesson:** both alarms watch the instance, and the instance stayed healthy both times. Neither failure was visible from inside, which is why an external health check is the top item under [known limits](#known-limits).

## Evidence

A few key screenshots are below. Account IDs and IPs are redacted. **[See all 91 screenshots in the evidence gallery →](docs/evidence/README.md)**

<table>
<tr>
<td width="50%"><img src="docs/evidence/day7-07-green-pipeline.png" alt="Green pipeline run"><br><sub>A merge triggers a green run: test and build-deploy pass</sub></td>
<td width="50%"><img src="docs/evidence/day7-08-after-app-message.png" alt="Deployed app returning the new message"><br><sub>The new version is live, with no manual step</sub></td>
</tr>
<tr>
<td><img src="docs/evidence/day10-10-plan-drift.png" alt="terraform plan showing 1 to add"><br><sub>INCIDENT-002: <code>terraform plan</code> detects the deleted rule (drift)</sub></td>
<td><img src="docs/evidence/day11-02-checkov-after.png" alt="Checkov with 0 failed checks"><br><sub>Checkov: 13 findings down to 0, with accepted risks documented inline</sub></td>
</tr>
</table>

## Documentation

| Doc | What's inside |
|---|---|
| [Setup and teardown](docs/setup.md) | Reproduce the project step by step, and the cost notes |
| [Deployment](docs/deployment.md) | How the SSM deploy works and its trade-offs |
| [Monitoring](docs/monitoring.md) | Logs, metrics, alarms and their limits |
| [Terraform quality](docs/terraform-quality.md) | Checkov and TFLint findings, and why some were accepted |
| [Troubleshooting log](docs/troubleshooting.md) | 20 real problems: symptom, diagnosis, root cause, fix |
| [Evidence gallery](docs/evidence/README.md) | Every screenshot, day by day |

## Repository layout

```text
app/                 Flask app, Dockerfile, pytest tests
terraform/           Main stack: network, EC2, IAM, ECR, OIDC deploy role, monitoring
bootstrap/           Permanent stack: state bucket, OIDC provider, read-only plan role
.github/workflows/   deploy.yml (test + deploy) and terraform-ci.yml (PR checks)
docs/                Guides, incident reports, diagrams, evidence
```

## Known limits

- **No external health check.** Neither incident triggered an alarm. This is the first thing I'd add.
- **Single instance.** Each deploy causes a few seconds of downtime, and a rollback is a manual redeploy of an earlier SHA.
- **HTTP only.** HTTPS with ACM is a stretch goal.
- **PR plans use AWS `ReadOnlyAccess`**, which is broader than needed.
- **Some Checkov hardening is validated but not yet applied** (EBS-optimised instance, locked-down default SG, no auto public IP).

## What I learned

- **Trust the logs, not the docs.** The OIDC `sub` claim carried numeric IDs that only CloudTrail revealed ([troubleshooting #8](docs/troubleshooting.md#8-stsassumerolewithwebidentity-not-authorized-despite-correct-settings)).
- **A timeout and a refused connection point to different layers**, and an instance alarm can't see a network failure.
- **Terraform makes drift visible and fixable** with one `plan` and one `apply`.
- **Cost discipline is part of the job:** plan before apply, destroy after every session.

## AI assistance

I built this as a self-directed learning project with AI assistance (Claude) for coaching, drafting and code review. I ran and debugged every step myself, and AI-suggested changes went through the same pull request checks as everything else.
