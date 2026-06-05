# S3 Zero-to-Hero Implementation Plan

Build a comprehensive, hands-on tutorial repository covering AWS S3, IAM roles, and AWS CLI from fundamentals to expert-level, based on the PRD and up-to-date AWS documentation.

## Problem Statement

S3 appears simple but spans security, encryption, networking, cost, performance, event-driven compute, and analytics/AI integration. No single, hands-on resource covers the full modern surface area (2024–2026 features like S3 Tables, S3 Vectors, S3 Metadata, conditional writes, Access Grants). This repo fills that gap.

## Key Research Findings (Informing Tutorial Content)

### Recent S3 Capabilities to Cover (2024–2026)

- **S3 Conditional Writes** (Aug 2024 + Nov 2024): `If-None-Match` and `If-Match` headers for PutObject/CompleteMultipartUpload/CopyObject. Enables distributed locking, multi-writer apps without external coordination.
- **S3 Tables** (re:Invent 2024, GA): Managed Apache Iceberg tables. Now in 30 regions, supports Iceberg REST Catalog APIs, schema definition in CreateTable, partition/sort order, SSE-KMS, Intelligent-Tiering storage class, and cross-region/cross-account replication.
- **S3 Metadata** (re:Invent 2024, expanded 2025): Journal tables (near-real-time object change tracking) + Live Inventory tables (complete queryable snapshot of all objects). Both are managed Iceberg tables.
- **S3 Vectors** (preview Jul 2025, GA Dec 2025): Native vector storage/query in S3. Up to 2B vectors per index, 100ms latency for frequent queries. Integrated with Bedrock Knowledge Bases and OpenSearch. Now in 31 regions.
- **S3 Express One Zone** (ongoing): CloudWatch request metrics (Mar 2026), S3 Inventory support (Apr 2026), import from general purpose buckets.
- **S3 Access Grants**: Scalable identity-to-dataset mapping, corporate directory integration via IAM Identity Center, CloudTrail end-user attribution.
- **S3 Tables Replication**: Cross-region/cross-account table replication with Intelligent-Tiering support.

### Key AWS Documentation & Repos Referenced

- AWS S3 User Guide (conditional writes, Access Grants, S3 Tables, S3 Vectors, S3 Metadata)
- AWS CLI S3 Configuration (CRT-based client, multipart tuning, Transfer Acceleration)
- `aws-samples/amazon-s3-building-multi-writer-apps-with-native-controls` (conditional writes demo)
- `cloudposse/terraform-aws-s3-bucket` (mature Terraform S3 module, 178 stars)
- IAM hardening labs and STS AssumeRole tutorials

## Proposed Implementation

Follow the PRD's Section 11 repo structure and Section 12 build plan. Generate the repo skeleton first, then iterate tier by tier. Each tier produces lessons following the Section 7 contract.

> **Pedagogy note — Console + CLI + SDK throughout:** Every concept is taught three ways where applicable: AWS Management Console (with step-by-step UI walkthrough and screenshots guidance), AWS CLI v2, and Python/boto3 SDK. The learner chooses their preferred path per exercise, but security and IaC lessons enforce CLI/Terraform to build production habits. Console walkthroughs are included for visual learners and to build familiarity with the UI for debugging, monitoring, and one-off tasks.

### Phase 1: Repo Skeleton & Setup (Sprint 1)

**1.1 Initialize repo structure**

- Create the full directory tree per Section 11
- Top-level `README.md` with program overview, prerequisites, how-to-use guide
- Copy PRD into repo root
- Create `PROGRESS.md` scaffolding

**1.2 Generate `00-setup/`**

- `account-and-budget/`: AWS account setup, IAM admin user creation (Console walkthrough + CLI), AWS CLI v2 installation/configuration, budget alarm ($10 threshold via Console and Terraform), Cost Explorer UI orientation
- `localstack/`: Docker-compose for LocalStack, verification script
- Key deliverables: `.env.example` template for credentials/region config, budget alarm Terraform, verification script
- **Console orientation guide**: Quick-reference for navigating the S3 Console (bucket list, object browser, properties/permissions/metrics tabs, access analyzer) — referenced throughout all tiers

### Phase 2: Foundation Tiers (Sprint 2)

**2.1 Tier 0 — Mental Model & First Contact** (Competency 1)

Lessons:

- `lesson-0001-object-storage-mental-model`: Object vs block vs file, S3 data model (buckets, keys, flat namespace, prefix illusion), regions/AZs, durability vs availability
- `lesson-0002-first-bucket-three-ways`: Console/CLI/SDK round-trip. Create bucket via Console (step-by-step UI walkthrough), CLI (`aws s3 mb` / `aws s3api create-bucket`), and boto3. Upload/download object all three ways. Terraform version for reproducibility. Strong read-after-write consistency demo
- Lab: Budget alarm + first bucket + object round-trip

**2.2 Tier 1 — Core Object Operations** (Competency 1)

Lessons:

- `lesson-0101-crud-operations-and-costs`: PUT/GET/HEAD/DELETE/LIST/COPY via Console (drag-and-drop upload, object actions menu), CLI (`s3` and `s3api` commands), and boto3. Cost breakdown per request type
- `lesson-0102-integrity-etags-checksums`: ETags, checksums (CRC32, SHA256), integrity verification
- `lesson-0103-multipart-upload`: Why/when/how, abort incomplete uploads, lifecycle cleanup
- `lesson-0104-conditional-requests-writes`: If-Match/If-None-Match for reads AND writes (2024 feature), conditional writes for concurrency control, multi-writer patterns
- `lesson-0105-metadata-tagging-presigned`: System/user metadata, object tagging, presigned URLs security model
- `lesson-0106-cli-sync-cp-mechanics`: `aws s3 sync`/`cp`, CRT-based client, multipart tuning, pitfalls
- Lab: Build CLI/SDK tool for multipart upload with integrity checks + presigned share link

### Phase 3: Practitioner Tiers (Sprint 3)

**3.1 Tier 2 — Storage Classes, Lifecycle & Cost** (Competencies 5, 6)

- Full storage-class spectrum with trade-off analysis
- Express One Zone / directory buckets deep dive
- Lifecycle configuration hands-on (Console lifecycle rule wizard + Terraform)
- Storage Class Analysis + Intelligent-Tiering (Console metrics tab walkthrough)
- Four cost dimensions model + FinOps pass (Cost Explorer UI + CLI)
- Lab: Tiered lifecycle policy, Storage Class Analysis, cost delta modeling

**3.2 Tier 3 — Data Protection & Resilience** (Competency 4)

- Versioning, MFA Delete, Object Lock/WORM
- Replication (CRR/SRR), RTC, Batch Replication
- Lab: Versioned bucket + cross-region replication + failover proof

**3.3 Tier 4 — Security & Access Control** (Competency 2)

- IAM access-evaluation model (identity + resource + ACLs + BPA)
- Object Ownership, Block Public Access (Console toggle + CLI + bucket policy)
- Bucket policy deep dive (Console policy editor + JSON, conditions, policy variables, VPC endpoints)
- IAM Policy Simulator walkthrough (Console UI) for testing S3 permissions
- ABAC for S3 (tag-based access)
- Access Points, Multi-Region Access Points (Console creation wizard + CLI)
- **S3 Access Grants** (corporate identity mapping, CloudTrail attribution)
- Lab: Least-privilege architecture + policy simulator (Console) + negative tests (CLI/SDK)

**3.4 Tier 5 — Encryption** (Competency 3)

- SSE-S3, SSE-KMS, DSSE-KMS, SSE-C
- S3 Bucket Keys for KMS cost optimization
- Client-side encryption
- Lab: Enforce SSE-KMS + customer-managed key, prove wrong-key PUTs rejected

### Phase 4: Advanced Tiers (Sprint 4)

**4.1 Tier 6 — Performance & Scale** (Competency 5)

- Prefix partitioning, multipart tuning, Transfer Acceleration
- CRT/transfer-manager, CloudFront + OAC
- Mountpoint for S3, Express One Zone for latency workloads
- Lab: Benchmark single-threaded vs parallel throughput, prefix scaling

**4.2 Tier 7 — Event-Driven & Compute Integration** (Competency 7)

- Event Notifications (SNS/SQS/Lambda/EventBridge)
- S3 Object Lambda, S3 Batch Operations
- Lab: Event-driven pipeline as IaC

**4.3 Tier 8 — Analytics & AI Foundation** (Competencies 7, 8)

- S3 as data lake foundation
- **S3 Tables**: Table buckets, managed Iceberg, Iceberg REST Catalog
- **S3 Metadata**: Journal + Live Inventory tables, querying with Athena
- **S3 Vectors**: Vector buckets, native vector storage/query for RAG
- Lab: Iceberg table on S3 Tables + S3 Metadata + minimal S3 Vectors RAG store

### Phase 5: Expert Tiers (Sprint 5)

**5.1 Tier 9 — Observability, Governance & Ops** (Competency 8)

- CloudTrail (Console event history + CLI lookup-events), Storage Lens (Console dashboard builder), S3 Inventory (Console configuration + CLI), CloudWatch (Console metrics/alarms)
- Lab: Instrument account with Storage Lens + CloudTrail + Inventory — Console-first setup with Terraform codification

**5.2 Tier 10 — Automation, IaC & Production** (Competency 7)

- Terraform modules, boto3 mastery, testing (moto/LocalStack)
- Well-Architected lens, multi-account patterns
- Lab: Reusable Terraform "golden bucket" module

**5.3 Tier 11 — Capstones** (All competencies)

- 5 capstone project briefs with rubrics

### Shared Resources

- `shared/terraform-modules/`: Reusable hardened-bucket module, budget-alarm module
- `shared/lib/`: Python helpers (S3 client wrapper, cost calculator, cleanup utilities)

## Execution Approach

- Generate one tier at a time per the PRD Section 12 build plan
- Each lesson follows the Section 7 contract (frontmatter, scenario hook, inductive discovery, concept, worked example, lab, pitfalls, callouts, knowledge check, cleanup, going deeper)
- Every worked example shows Console + CLI + SDK paths (learner picks their preferred method; all three are documented)
- All labs include Terraform IaC, setup/verify/cleanup scripts
- Console screenshots guidance (described textually as step-by-step UI paths, e.g. "S3 → Buckets → Create bucket → ...") included alongside CLI/SDK equivalents
- Cost guardrails enforced: est_cost_usd per lab, budget alarm before any spend
- Start with repo skeleton + 00-setup + Tier 0 + Tier 1 in the first build cycle
- Pause for review after each tier
