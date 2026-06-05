# Product Requirements Document — "S3: Zero to Hero" Learning Curriculum

**Document type:** Curriculum PRD / build specification
**Primary consumer:** Claude Code (lesson-generation agent)
**Secondary consumer:** The learner (an experienced engineer mastering Amazon S3)
**Status:** Draft v1.0
**Last updated:** 4 June 2026

---

## 0. How to read this document (instructions for Claude Code)

This PRD is the single source of truth for generating a self-contained S3 learning program. When instructed to build lessons, Claude Code should:

1. Treat **Section 6 (Curriculum)** as the authoritative scope and ordering.
2. Treat **Section 7 (Lesson Authoring Specification)** as the contract every generated lesson must satisfy — structure, components, and quality bar are non-negotiable.
3. Treat **Section 8 (Lab & Environment)** as the rules for any hands-on content, including AWS cost guardrails and mandatory teardown.
4. Treat **Section 11 (Repository Structure)** as the on-disk layout to generate into.
5. Build **one module at a time**, in order, and stop for review after each module unless told otherwise.
6. Never invent AWS behaviour. Where a fact is version- or region-sensitive (pricing, quotas, regional availability of new features), the lesson must instruct the learner to verify against the linked AWS documentation rather than hard-coding a number that will rot.

If anything in a build request conflicts with this PRD, surface the conflict before generating.

---

## 1. Vision

Take an experienced software/data engineer from *no specific S3 depth* to *S3 mastery* — defined as the ability to design, secure, optimise, automate, operate, and cost-manage S3 at production scale, including the modern S3 surface area (Express One Zone, S3 Tables / managed Iceberg, S3 Metadata, S3 Vectors, Access Grants) used in analytics and AI workloads.

The end state is not "knows the API." It is: **given an ambiguous storage/data-platform requirement, can select the right S3 capability, justify the trade-off, implement it as code, secure it, prove it works, and explain the cost.**

## 2. Problem statement

S3 looks deceptively simple (PUT/GET an object) but its true scope spans security, encryption, networking, cost, performance physics, data protection, event-driven compute, and analytics/AI integration. Most learning resources teach the API surface and stop. There is no single, hands-on, project-driven path that builds genuine *architectural judgement* across the whole service and stays current with the 2024–2026 feature wave. This curriculum fills that gap.

## 3. Goals and non-goals

### Goals
- A complete, ordered curriculum covering S3 end to end, from fundamentals to expert.
- Every concept paired with a hands-on lab that runs in a real AWS account (or LocalStack where appropriate).
- Inductive, discovery-first pedagogy: the learner observes behaviour and derives the principle, rather than being handed the principle first.
- Infrastructure-as-code throughout, so the learner builds production habits, not console-clicking habits.
- Built-in cost safety: every lab is cheap, bounded, and torn down.
- Mastery validated by capstone projects, not quizzes alone.
- Output is a self-paced repository the learner works through with Claude Code as a tutor/lab partner.

### Non-goals
- Not an AWS certification cram course (though it will more than cover SAA/Data-Engineer S3 domains as a side effect).
- Not a general AWS course — adjacent services (IAM, KMS, Lambda, Athena, Glue) are taught **only** to the depth needed to use S3 well.
- Not a video course; deliverables are text lessons, code, and labs.
- Not a managed cloud sandbox — the learner brings their own AWS account.

## 4. Target learner persona

**"The competent engineer going deep."** Comfortable with the command line, a programming language (Python assumed as default), Git, and basic cloud concepts. May have used S3 superficially. Does **not** assume prior depth in S3 security, encryption, replication, performance tuning, or analytics integration.

Calibration consequence for Claude Code: lessons may assume general programming and cloud literacy and move quickly through trivial setup, but must teach every S3-specific concept from first principles. Tier 0 exists for grounding and momentum; an experienced learner may skim it, so it must be skippable without breaking later tiers.

## 5. Mastery competency framework (the definition of "hero")

A learner has mastered S3 when they can demonstrate all eight competencies:

1. **Data model fluency** — reason precisely about buckets, keys, the flat namespace, prefixes, versions, and consistency.
2. **Security architecture** — design layered access control (identity, resource, ABAC, Access Points/Grants, BPA, VPC isolation) and prove least privilege.
3. **Encryption command** — choose and enforce the correct encryption model and manage the KMS implications and cost.
4. **Data protection & resilience** — design versioning, Object Lock/WORM, and replication topologies for real RPO/RTO and compliance needs.
5. **Performance engineering** — reason about request-rate scaling, prefix/partition design, multipart, acceleration, and the Express One Zone trade-off.
6. **Cost mastery** — model an S3 bill across all four cost dimensions and storage classes, and run a real optimisation.
7. **Integration & automation** — wire S3 into event-driven and analytics/AI pipelines, and express all of it as tested IaC.
8. **Operations & governance** — observe, audit, and govern S3 at organisation scale (Storage Lens, CloudTrail, Inventory, tagging, org-level controls).

Each tier in Section 6 maps to one or more competencies and must close by advancing them measurably.

## 6. Curriculum

The program is organised into **4 phases / 12 tiers**. Each tier is a module containing multiple lessons. Estimated effort is guidance, not a contract.

### Phase A — Foundation (the "Zero")

**Tier 0 — Mental model & first contact** *(Competency 1)*
- Object storage vs block vs file storage; when each wins and why S3 is not a filesystem.
- The S3 data model: buckets, objects, keys, the flat namespace and the prefix/delimiter "folder" illusion.
- Regions, Availability Zones, the durability (eleven 9s) vs availability distinction, and the SLA.
- Naming rules, account/bucket limits, and global vs regional scope.
- Three ways to talk to S3: Console, AWS CLI, SDK (boto3); strong read-after-write consistency.
- Lab: configure credentials, create your first bucket as code, round-trip an object three ways.

**Tier 1 — Core object operations** *(Competency 1)*
- PUT / GET / HEAD / DELETE / LIST / COPY and what each request actually costs.
- ETags, checksums, and integrity verification.
- Multipart upload: why, when (threshold), how, and aborting incomplete uploads.
- Byte-range (partial) GETs and parallel download.
- Conditional requests (If-Match / If-None-Match / If-Modified-Since) and the new write-conditions for concurrency control.
- System vs user-defined metadata; object tagging and its uses.
- Presigned URLs: generation, expiry, and the security model.
- `aws s3 sync` / `cp` mechanics and pitfalls.
- Lab: build a small CLI/SDK tool that uploads a large file via multipart with integrity checks and a presigned share link.

### Phase B — Practitioner

**Tier 2 — Storage classes, lifecycle & cost foundations** *(Competencies 5, 6)*
- The full storage-class spectrum: Standard, Intelligent-Tiering, Standard-IA, One Zone-IA, Glacier Instant/Flexible/Deep Archive — durability, availability, retrieval latency, minimum durations, retrieval fees.
- S3 Express One Zone / directory buckets: single-AZ, single-digit-ms latency, the high-performance trade-off and where it fits (ML/AI, analytics).
- Lifecycle configuration: transitions, expiration, non-current-version handling, incomplete-multipart cleanup.
- Storage Class Analysis and Intelligent-Tiering as the "don't guess" option.
- The four cost dimensions (storage, requests, data transfer, management/analytics) and how they combine; a first FinOps pass.
- Lab: build a bucket with a tiered lifecycle policy, generate Storage Class Analysis, and model the cost delta.

**Tier 3 — Data protection & resilience** *(Competency 4)*
- Versioning: enabling, delete markers, restoring, and the cost implications.
- MFA Delete and protecting against accidental/malicious deletion.
- Object Lock / WORM: governance vs compliance retention modes, legal hold, and regulatory use.
- Replication (CRR/SRR): the replication configuration, prefix/tag filters, key-preserving behaviour, RTC (Replication Time Control), and the "you cannot remap the prefix" constraint.
- Batch Replication for existing objects; backup vs replication vs DR distinctions.
- Lab: build a versioned source bucket replicating a prefix to a cross-region (or cross-account) target with the correct least-privilege role; prove failover-readiness.

**Tier 4 — Security & access control** *(Competency 2)*
- The access-evaluation model: how identity policies, resource (bucket) policies, ACLs, and BPA combine to an allow/deny.
- Object Ownership and the deprecation of ACLs; Block Public Access at bucket **and** organisation level.
- Bucket policy deep dive: principals, conditions, policy variables, `aws:SourceVpce`, `aws:PrincipalOrgID`, secure-transport enforcement.
- ABAC for S3: tag-based access (user tag matches bucket/resource tag).
- Access Points and Multi-Region Access Points for scaling and isolating access.
- S3 Access Grants: mapping corporate/IAM identities to datasets at scale, with end-user CloudTrail attribution.
- VPC gateway endpoints and network-level isolation; cross-account sharing patterns.
- Lab: design and test a least-privilege, deny-by-default access architecture; verify with the policy simulator and negative tests (prove the wrong principal is denied).

**Tier 5 — Encryption** *(Competency 3)*
- Encryption-at-rest models: SSE-S3, SSE-KMS, DSSE-KMS, SSE-C — mechanics, threat model, and cost.
- S3 Bucket Keys and why they slash KMS request cost.
- Client-side encryption and when it is mandatory.
- Enforcing encryption (and a specific key) via bucket policy; encryption in transit.
- KMS key policies, grants, cross-account key use, and the operational gotchas (deny-by-key-policy, rotation).
- Lab: enforce SSE-KMS with a customer-managed key and bucket keys, prove unencrypted/wrong-key PUTs are rejected, and measure the KMS cost difference with/without bucket keys.

### Phase C — Advanced

**Tier 6 — Performance & scale** *(Competency 5)*
- Request-rate scaling and prefix partitioning (the per-prefix throughput model); key design for high throughput.
- Multipart tuning: part size, concurrency, and throughput maths.
- Transfer Acceleration and when it pays off.
- Parallelism and the CRT/transfer-manager approach.
- Caching with CloudFront + Origin Access Control; the small-object problem.
- Mountpoint for Amazon S3 and S3 File Gateway: file semantics over object storage and their limits.
- Directory buckets / Express One Zone for latency-sensitive and high-TPS small-object workloads.
- Lab: benchmark single-threaded vs multipart-parallel throughput, and key-design experiments showing prefix scaling.

**Tier 7 — Event-driven & compute integration** *(Competency 7)*
- S3 Event Notifications to SNS / SQS / Lambda, and via EventBridge; delivery semantics and filtering.
- S3 Object Lambda: transforming objects on GET.
- In-place querying (S3 Select successors) and when to push compute to storage.
- S3 Batch Operations: large-scale copy/tag/invoke/restore driven by an inventory manifest.
- Lab: build an event-driven pipeline — object lands → notification → Lambda processes → result written back — entirely as IaC.

**Tier 8 — Analytics & AI data foundation** *(Competencies 7, 8)*
- S3 as the data-lake/lakehouse foundation; partitioning and file-layout for query engines.
- Query engines over S3: Athena, Glue Data Catalog, EMR, Redshift Spectrum (taught to "use S3 well" depth only).
- S3 Tables: table buckets, fully managed Apache Iceberg (compaction, snapshot management, cleanup), the Iceberg REST Catalog APIs, and SageMaker Lakehouse integration.
- S3 Metadata: queryable, near-real-time object metadata tables for discovery and governance.
- S3 Vectors: vector buckets for native vector storage/query in RAG/AI applications.
- Lab: stand up an Iceberg table on S3 Tables, query it, and enable S3 Metadata; (stretch) a minimal S3 Vectors RAG store.

### Phase D — Expert / Master (the "Hero")

**Tier 9 — Observability, governance & operations** *(Competency 8)*
- CloudTrail management vs data events; auditing object-level access.
- Server access logging vs CloudTrail — when to use which.
- S3 Storage Lens: organisation-wide visibility, the new performance metrics, billions-of-prefixes analysis, and export to S3 Tables.
- S3 Inventory reports as the backbone of batch ops and reconciliation.
- CloudWatch request/storage metrics and alarming.
- Tagging strategy, cost-allocation tags, and FinOps attribution at scale.
- Lab: instrument an account with Storage Lens + CloudTrail data events + Inventory, and produce a governance/cost dashboard story.

**Tier 10 — Automation, IaC & production engineering** *(Competency 7)*
- Terraform for S3 (primary), with CloudFormation/CDK awareness; modules and reuse.
- boto3 mastery: clients vs resources, paginators, waiters, retries/backoff, the transfer manager.
- Testing S3 code: `moto` and LocalStack; contract and integration tests; CI/CD for storage infra.
- The Well-Architected lens applied to S3 across all six pillars.
- Multi-account patterns: landing zones, centralised logging/replication, org-level guardrails (SCPs, org BPA).
- Lab: package a reusable, tested Terraform module that provisions a hardened, encrypted, observable bucket meeting an internal "golden bucket" standard.

**Tier 11 — Capstones** *(All competencies)*
Pick at least two; each must be designed, built as IaC, secured, tested, cost-modelled, and documented:
- **Secure multi-account data lake** with cross-account Access Grants, governed by Storage Lens and CloudTrail.
- **Cross-region DR topology** with replication + Object Lock meeting a stated RPO/RTO and compliance retention.
- **Event-driven ingestion + lakehouse** landing raw data, transforming via Lambda, and serving an Iceberg table on S3 Tables.
- **Cost-optimisation engagement**: take a deliberately wasteful bucket estate and cut its bill, evidencing savings.
- **AI/RAG storage layer** using S3 Vectors + S3 Metadata with a documented retrieval design.

## 7. Lesson authoring specification (the contract)

Every generated lesson is a self-contained directory and **must** contain the following sections in this order. The pedagogy is **inductive**: behaviour and observation come *before* the stated principle.

1. **Frontmatter** — YAML block: `tier`, `lesson_id`, `title`, `competencies`, `prerequisites` (lesson ids), `est_minutes`, `aws_services_touched`, `est_cost_usd` (worst case), `cleanup_required` (bool).
2. **Scenario hook** — a short, concrete, realistic problem ("you're asked to…") that motivates the lesson. No abstract framing.
3. **Learning objectives** — 3–6 observable, testable outcomes ("by the end you can…").
4. **Inductive discovery** — guided observation: have the learner *run something / inspect behaviour / break something* and notice the result, then ask a leading question, **then** name the principle. Order is always *observe → question → principle*, never *principle → example*.
5. **Concept** — the precise explanation, with a mental-model diagram in text/Mermaid where structure helps. Define every term on first use.
6. **Worked example** — fully reproducible, copy-pasteable, with expected output shown.
7. **Hands-on lab** — see Section 8. Must include explicit success criteria the learner can verify themselves, and at least one **negative test** ("prove the denied case is actually denied") wherever security/access is involved.
8. **Common pitfalls** — the real-world traps, each one short.
9. **Best part / Caveat callouts** — one upbeat "Best part" (the leverage this gives you) and one honest "Caveat" (the limit or footgun). *(Mirrors the learner's preferred green/orange callout convention; render as `> ✅ **Best part:**` and `> ⚠️ **Caveat:**` blockquotes.)*
10. **Knowledge check** — 3–5 questions, with an answer key in a collapsible/clearly separated block. At least one question must require *judgement* (a "which would you choose and why" item), not recall.
11. **Cleanup** — exact commands to destroy everything the lab created, plus a verification step that confirms the spend is back to zero.
12. **Going deeper** — 2–4 links to **official AWS documentation** (canonical sources only) and one "try this next" challenge.

Quality bar enforced on every lesson:
- All code runnable as written; no pseudocode in lab steps.
- Python/boto3 is the default SDK language unless the lesson is intrinsically CLI/IaC.
- Version/region/price-sensitive facts are *linked, not hard-coded*; the lesson tells the learner to confirm current values.
- Prefer IaC (Terraform) over console clicks for anything reproducible; console only when teaching the console itself.
- No invented limits or behaviours. If uncertain, the lesson states the uncertainty and points to the doc.
- Writing is plain, direct, and assumes an intelligent adult; no filler, no hype.

## 8. Lab & environment requirements

- **Account:** learner-supplied AWS account. A dedicated sandbox account is recommended; the PRD's golden-bucket and org-level lessons assume the learner can at least read org settings.
- **Region:** lessons declare a default region but parameterise it; never hard-code `us-east-1` assumptions silently.
- **Cost guardrails (mandatory):**
  - Every lab declares a worst-case `est_cost_usd`; the program total must stay trivial (target: the whole curriculum costs single-digit dollars if cleanups are followed).
  - A budget/alarm setup lab appears in **Tier 0** before any spend-capable lab.
  - Every lab that creates resources **must** ship a teardown script and a verification that resources are gone.
  - Prefer Free Tier, tiny objects, and short-lived resources; use LocalStack for anything that doesn't need real S3 semantics.
- **IaC:** Terraform is the default. Each lab's infra lives in its own state; no shared mutable state across lessons.
- **Idempotency & isolation:** labs must be re-runnable and must not depend on artefacts left by other labs (except where a tier explicitly builds on the prior one, which must be declared in `prerequisites`).
- **Safety:** no lab ever disables Block Public Access except a single, clearly-flagged, immediately-reverted demonstration; no real secrets in code; presigned-URL and public-exposure demos use throwaway content.

## 9. Assessment & mastery validation

- **Per-lesson:** the knowledge check + verified lab success criteria.
- **Per-tier:** a short "design challenge" prompt the learner answers in prose and/or code, graded against a rubric the lesson generates (Claude Code authors both the prompt and the rubric).
- **Per-phase:** an integrative scenario combining the phase's tiers.
- **Program:** the Section 11 capstones. Mastery = two completed capstones meeting their stated rubrics across all eight competencies.
- **Spaced recall:** each tier opens with a 2-minute recall of the prior tier's key principles.

## 10. Tooling & tech stack for lessons

- **SDK:** Python 3.12+, boto3 (+ botocore), with `moto` and LocalStack for tests.
- **IaC:** Terraform (primary); CloudFormation/CDK shown for awareness.
- **CLI:** AWS CLI v2.
- **Diagrams:** Mermaid in markdown.
- **Docs format:** Markdown lessons; optional rendered static site later (out of scope for v1).
- **Tutor loop:** the learner runs lessons interactively with Claude Code, which acts as lab partner, reviewer of the learner's solutions, and Socratic questioner — not answer-dispenser.

## 11. Repository structure (generate into this layout)

```
s3-zero-to-hero/
├── README.md                      # program overview, prerequisites, how to use with Claude Code
├── PRD-S3-Zero-to-Hero.md         # this document
├── 00-setup/
│   ├── account-and-budget/        # credentials, budgets, cost alarms, teardown discipline
│   └── localstack/
├── tier-00-mental-model/
│   ├── README.md                  # tier intro, recall of prior tier, objectives, lesson index
│   └── lesson-00-xx/
│       ├── lesson.md              # follows Section 7 contract
│       ├── lab/                   # terraform/ + scripts/ (setup + verify + cleanup)
│       └── solutions/             # reference answers (kept separate from learner work)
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
│   └── <capstone>/                # brief, rubric, starter, reference architecture
├── shared/
│   ├── terraform-modules/         # reusable hardened-bucket module etc.
│   └── lib/                       # shared python helpers for labs
└── PROGRESS.md                    # learner-maintained tracker of completed lessons + recall notes
```

Naming: `lesson-<tier><seq>-<slug>` (e.g. `lesson-0402-bucket-policy-conditions`). Lesson ids are stable and used in `prerequisites`.

## 12. Build plan for Claude Code

1. Generate the repo skeleton (Section 11) and the top-level `README.md`.
2. Generate `00-setup` first (budgets/alarms before any spend).
3. Generate tiers in order, **one tier per build cycle**, pausing for review after each.
4. Within a tier, generate the tier `README.md` (with recall + objectives + lesson index), then each lesson fully (lesson.md + lab + solutions) to the Section 7 contract.
5. After each lesson, self-check against the Section 7 quality bar and the Section 8 cost/cleanup rules before moving on.
6. Maintain `PROGRESS.md` scaffolding so the learner can track completion and recall.

## 13. Success metrics

- **Coverage:** 100% of Section 6 tiers generated and contract-compliant.
- **Runnability:** every lab's setup → verify → cleanup executes without manual fixes on a clean account.
- **Cost safety:** following cleanups, total program spend stays trivial; no orphaned billable resources.
- **Judgement, not recall:** ≥1 judgement-based item per lesson; capstones force design decisions.
- **Outcome:** learner completes two capstones meeting rubric across all eight competencies in Section 5.

## 14. Open questions / decisions for the learner

- Single sandbox account vs an org with multiple accounts (affects Tiers 4, 9, 10 depth)?
- Confirm Python/boto3 + Terraform as the defaults (vs Go/CDK/Pulumi)?
- Include the optional rendered static-site front-end in a later version?
- Any compliance regime (e.g. specific WORM/retention requirements) to anchor the data-protection and capstone work to?

## 15. Appendix A — Competency-to-tier traceability

| Competency | Primary tiers |
|---|---|
| 1. Data model fluency | 0, 1 |
| 2. Security architecture | 4 (foundations in 0–1) |
| 3. Encryption command | 5 |
| 4. Data protection & resilience | 3 |
| 5. Performance engineering | 2, 6 |
| 6. Cost mastery | 2, 9 |
| 7. Integration & automation | 7, 8, 10 |
| 8. Operations & governance | 9, 4 (org controls) |
| All (synthesis) | 11 |

## 16. Appendix B — Glossary seed (lessons expand this)

Object, key, prefix, delimiter, bucket, directory bucket, table bucket, vector bucket, version, delete marker, ETag, multipart upload, presigned URL, storage class, lifecycle transition, Intelligent-Tiering, Object Lock (WORM), replication (CRR/SRR), RTC, Access Point, Multi-Region Access Point, Access Grants, Block Public Access, ABAC, SSE-S3/SSE-KMS/DSSE-KMS/SSE-C, bucket key, Object Lambda, S3 Select, Batch Operations, Storage Lens, Inventory, S3 Tables / Iceberg REST Catalog, S3 Metadata, S3 Vectors, Express One Zone, Transfer Acceleration, Mountpoint.
