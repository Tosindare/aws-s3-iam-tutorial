# S3: Zero to Hero

A comprehensive, hands-on learning program that takes you from **no specific S3 depth** to **S3 mastery** — defined as the ability to design, secure, optimise, automate, operate, and cost-manage Amazon S3 at production scale.

This isn't a certification cram course. It's a project-driven curriculum built around **inductive, discovery-first pedagogy**: you observe behaviour, break things, derive the principle, then codify it as infrastructure-as-code.

## What you'll master

| # | Competency | Primary tiers |
|---|-----------|---------------|
| 1 | Data model fluency | 0, 1 |
| 2 | Security architecture | 4 |
| 3 | Encryption command | 5 |
| 4 | Data protection & resilience | 3 |
| 5 | Performance engineering | 2, 6 |
| 6 | Cost mastery | 2, 9 |
| 7 | Integration & automation | 7, 8, 10 |
| 8 | Operations & governance | 9 |

## Curriculum overview

**Phase A — Foundation (the "Zero")**
- **Tier 0** — Mental model & first contact
- **Tier 1** — Core object operations

**IAM Foundations** (prerequisite to Phase B)
- **IAM-01** — IAM mental model
- **IAM-02** — Users, groups & policies
- **IAM-03** — IAM roles & STS
- **IAM-04** — Least privilege in practice
- **IAM-05** — Cross-account access
- **IAM-06** — MFA, key rotation & security best practices
- **IAM-07** — IAM Identity Center (SSO)

**Phase B — Practitioner**
- **Tier 2** — Storage classes, lifecycle & cost
- **Tier 3** — Data protection & resilience
- **Tier 4** — Security & access control
- **Tier 5** — Encryption

**Phase C — Advanced**
- **Tier 6** — Performance & scale
- **Tier 7** — Event-driven & compute integration
- **Tier 8** — Analytics & AI foundation (S3 Tables, Metadata, Vectors)

**Phase D — Expert (the "Hero")**
- **Tier 9** — Observability, governance & operations
- **Tier 10** — Automation, IaC & production engineering
- **Tier 11** — Capstone projects

## Prerequisites

- **AWS account** — a dedicated sandbox account is recommended
- **AWS CLI v2** — [install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
- **Python 3.12+** with `boto3`, `moto` — for SDK labs
- **Terraform 1.5+** — [install guide](https://developer.hashicorp.com/terraform/install)
- **Docker** — for LocalStack labs (optional)
- **Git** and a terminal you're comfortable in
- General programming and cloud literacy (the program teaches every S3 concept from first principles)

## How to use this program

### Three ways to learn every concept

Every lesson teaches concepts three ways — pick the path that suits you:

| Path | When to use |
|------|-------------|
| 🖥️ **Console** | Visual learners, exploring/debugging, one-off tasks |
| ⌨️ **CLI** | Quick operations, scripting, CI/CD pipelines |
| 🐍 **SDK (boto3)** | Application integration, automation, testing |
| 🏗️ **Terraform** | Reproducible infrastructure, production habits |

### Getting started

```bash
# 1. Clone the repo
git clone https://github.com/Tosindare/aws-s3-iam-tutorial.git
cd aws-s3-iam-tutorial

# 2. Start with setup (MUST DO FIRST — sets up budget alarms before any spend)
cd 00-setup/account-and-budget

# 3. Work through tiers in order
cd ../../tier-00-mental-model
```

### Lesson structure

Every lesson follows the same contract:

1. **Scenario hook** — a realistic problem that motivates the lesson
2. **Learning objectives** — what you'll be able to do by the end
3. **Inductive discovery** — observe → question → principle (not the other way around)
4. **Concept** — precise explanation with diagrams
5. **Worked example** — fully copy-pasteable, with expected output
6. **Hands-on lab** — with success criteria and negative tests
7. **Common pitfalls** — real-world traps
8. **Knowledge check** — including judgement questions
9. **Cleanup** — exact teardown commands + spend verification

### Cost safety

- A budget alarm is set up in `00-setup/` **before** any spend-capable lab
- Every lab declares its worst-case cost (`est_cost_usd` in frontmatter)
- Every lab ships a teardown script and a verification that resources are gone
- The entire curriculum targets **single-digit dollars** if cleanups are followed

## Repository structure

```
aws-s3-iam-tutorial/
├── README.md                         ← you are here
├── PRD-S3-Zero-to-Hero.md            ← curriculum specification
├── IMPLEMENTATION-PLAN.md            ← build plan with research findings
├── PROGRESS.md                       ← your personal completion tracker
├── 00-setup/
│   ├── account-and-budget/           ← credentials, budgets, cost alarms
│   └── localstack/                   ← optional local development
├── iam-foundations/                  ← IAM zero-to-hero (7 lessons)
├── tier-00-mental-model/
│   ├── README.md                     ← tier intro + lesson index
│   └── lesson-XXXX-slug/
│       ├── lesson.md                 ← follows Section 7 contract
│       ├── lab/                      ← terraform/ + scripts/
│       └── solutions/                ← reference answers
├── tier-01-core-operations/
├── tier-02-storage-classes-lifecycle-cost/
├── tier-03-data-protection-resilience/
├── tier-04-security-access-control/
├── tier-05-encryption/
├── tier-06-performance-scale/
├── tier-07-event-driven-integration/
├── tier-08-analytics-ai-foundation/
├── tier-09-observability-governance-ops/
├── tier-10-automation-iac-production/
├── tier-11-capstones/
└── shared/
    ├── terraform-modules/            ← reusable modules (budget-alarm, hardened-bucket)
    └── lib/                          ← shared Python helpers
```

## Modern S3 features covered

This curriculum covers the full 2024–2026 S3 feature wave:

- **S3 Conditional Writes** — `If-None-Match` / `If-Match` for distributed concurrency control
- **S3 Tables** — managed Apache Iceberg with automatic compaction, Iceberg REST Catalog
- **S3 Metadata** — journal + live inventory tables for queryable object metadata
- **S3 Vectors** — native vector storage/query for RAG and AI workloads
- **S3 Express One Zone** — single-digit-ms latency directory buckets
- **S3 Access Grants** — corporate identity-to-dataset mapping at scale
- **Transfer Acceleration**, **Mountpoint for S3**, **Object Lambda**, and more

## License

This project is for educational purposes. See individual lesson files for attribution where applicable.
