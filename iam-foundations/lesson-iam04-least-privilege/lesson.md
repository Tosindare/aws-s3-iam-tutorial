---
tier: iam-foundations
lesson_id: "IAM-04"
title: "Least Privilege in Practice"
competencies: [2]
prerequisites: ["IAM-03"]
est_minutes: 60
aws_services_touched: [iam, s3, access-analyzer, cloudtrail]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-04 — Least Privilege in Practice

## Scenario hook

A developer on your team asks for S3 access. "Just give me admin — I'll figure out what I need later." You oblige and attach `AdministratorAccess`. Six months later, the developer's access keys leak in a public Git commit. An attacker uses them to exfiltrate every object in every bucket in the account, spin up crypto-mining EC2 instances, and delete CloudTrail logs to cover their tracks. The breach costs your company $47,000 in compute charges and months of regulatory fallout.

This isn't hypothetical. The 2019 Capital One breach exploited an overly permissive IAM role on a WAF server — the role had access to *all* S3 buckets, not just the ones the application needed. The blast radius was 106 million customer records.

This lesson teaches you to scope permissions down to exactly what's needed — and gives you the AWS tools to *prove* your policies are tight.

## Learning objectives

By the end of this lesson you can:

1. Explain the principle of least privilege and articulate why overly broad policies create disproportionate blast radius
2. Create and attach a permissions boundary that caps what any identity policy can grant
3. Enable IAM Access Analyzer and interpret its findings to identify overly permissive or public-facing access
4. Use the IAM Policy Simulator (Console) to test whether a principal would be allowed or denied a specific action — without actually performing it
5. Narrow a wildcard policy (`s3:*` on `*`) to specific actions on a specific bucket, using bucket-level, prefix-level, and object-level Resource ARNs
6. Read CloudTrail logs to discover which S3 actions a user actually invoked, and use that data to right-size a policy

---

## Inductive discovery

### Observe: how much damage can a broad policy do?

Let's create a user with the broadest possible S3 policy and see what it can reach:

```bash
# Create a test user
aws iam create-user --user-name overprivileged-user

# Create an inline policy that allows everything on S3
aws iam put-user-policy \
  --user-name overprivileged-user \
  --policy-name TooMuchAccess \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Action": "s3:*",
        "Resource": "*"
      }
    ]
  }'

# Create access keys
aws iam create-access-key --user-name overprivileged-user
```

Configure a profile and see what this user can do:

```bash
aws configure set aws_access_key_id AKIA... --profile overprivileged
aws configure set aws_secret_access_key wJal... --profile overprivileged
aws configure set region us-east-1 --profile overprivileged

# List ALL buckets in the account
aws s3 ls --profile overprivileged

# Read from ANY bucket
aws s3 ls s3://any-bucket-name/ --profile overprivileged

# Delete from ANY bucket
# (DON'T actually run this — but the policy would allow it)
# aws s3 rm s3://any-bucket-name/important-file.txt --profile overprivileged
```

**What happened?** This user can list, read, write, and delete objects in *every* bucket in the account. They can also modify bucket policies, change ACLs, delete entire buckets, and disable versioning. One leaked key compromises everything.

### Question

How do we give this user *only* the S3 actions they actually need, on *only* the buckets they should touch? And how do we *prove* — before anything goes wrong — that the policy doesn't allow more than intended?

### Principle

The **principle of least privilege** says: grant only the minimum permissions required to perform a task, for only the resources needed, for only as long as needed. AWS provides four tools to help you apply this: **permissions boundaries** (cap the maximum possible permissions), **IAM Access Analyzer** (find overly broad access), the **IAM Policy Simulator** (test policies without executing actions), and **CloudTrail** (see what was actually used so you can narrow further).

---

## Concept

### The principle of least privilege — why it matters

Least privilege is not just a security best practice — it's a *blast-radius limiter*. When credentials are compromised (and eventually, they will be), the damage an attacker can do is bounded by what those credentials are allowed to do.

Think of it like physical keys:

- **Admin access** = a master key that opens every door in the building. Lose it, and everything is exposed.
- **Least privilege** = a key that opens only room 204. Lose it, and the damage is contained to one room.

The impulse to grant broad access ("let's not block anyone") is understandable but backwards. The cost of a developer being temporarily blocked (they ask for more permissions, you add them in minutes) is *trivially small* compared to the cost of a breach through overly broad credentials.

### Permissions boundaries

A **permissions boundary** is a managed policy that you attach to a user or role that sets the *maximum* permissions that identity can ever have. It does not grant permissions on its own — it acts as a ceiling.

Here's the key mental model: for an action to be allowed, it must be permitted by *both* the identity policy **and** the permissions boundary. The effective permissions are the *intersection* of the two.

```mermaid
graph TD
    subgraph "Effective permissions = Intersection"
        IP["Identity Policy<br/>(what you want to allow)"]
        PB["Permissions Boundary<br/>(maximum ceiling)"]
        EP["Effective Permissions<br/>(only what BOTH allow)"]
    end
    IP --> EP
    PB --> EP

    style EP fill:#c8e6c9
```

**Example:** If you attach `AdministratorAccess` as the identity policy but set a permissions boundary that only allows `s3:GetObject` and `s3:ListBucket`, the user can *only* read from S3 — even though their identity policy says they're an admin. The boundary wins.

**When to use permissions boundaries:**
- When you delegate user/role creation to other teams but want to cap what they can create (e.g. "you can create roles, but they can never have more than S3 read access")
- When you want a safety net on service roles — even if someone misconfigures the identity policy, the boundary limits the damage
- In multi-team environments where you want guardrails without micromanaging every policy

**When NOT to use them:**
- For simple, direct permission grants — just use a scoped identity policy
- As a replacement for writing correct policies — they're a guardrail, not a substitute

### IAM Access Analyzer

**What it is:** IAM Access Analyzer is a service that continuously monitors your resource policies and identifies resources that are shared with external entities (other AWS accounts, public access, or cross-org access). It also validates policies against best practices and can generate policies based on actual usage.

**Why it exists:** Manually reviewing every policy in an account is impossible at scale. Access Analyzer automates the detection of overly permissive access — things like an S3 bucket policy that accidentally allows public read, or a KMS key shared with an account you don't recognise.

**How it works:**
1. You create an **analyzer** in your account, scoped to either the account or the organisation
2. Access Analyzer uses mathematical reasoning (automated formal verification) to analyse resource policies
3. It generates **findings** for any resource that is accessible from outside the zone of trust (the account or org)
4. You review each finding and either **archive** it (it's intentional) or **fix** the policy

**Key capabilities:**
- **External access findings:** Identifies S3 buckets, IAM roles, KMS keys, Lambda functions, and SQS queues accessible from outside your account
- **Unused access findings:** (requires an analyzer with "unused access" type) Identifies unused roles, unused access keys, and unused permissions — data you need for right-sizing
- **Policy validation:** Checks a policy against AWS best practices and flags issues (like wildcard actions or missing conditions)
- **Policy generation:** Analyses CloudTrail logs and generates a policy that includes only the actions actually used

### IAM Policy Simulator

**What it is:** A Console-based tool (also available as an API) that lets you test whether a specific IAM principal would be allowed or denied a specific action on a specific resource — *without actually performing the action*.

**Why it exists:** You can read a policy and *think* you know what it allows, but policy evaluation in AWS is complex. Multiple policies interact (identity policies, resource policies, permissions boundaries, SCPs, session policies). The Policy Simulator evaluates all of them and tells you the result.

**How to use it (Console):**
1. Navigate to **IAM → Policy Simulator** (or go directly to https://policysim.aws.amazon.com/)
2. Select the user, group, or role you want to test
3. Choose the service (e.g. Amazon S3)
4. Select the action(s) to simulate (e.g. `s3:GetObject`, `s3:PutObject`)
5. Optionally specify a resource ARN
6. Click **Run Simulation**
7. The result shows **allowed** or **denied** for each action, and which policy produced the result

**When to use it:**
- Before deploying a new policy, to verify it grants what you intended and denies what it shouldn't
- When debugging access issues ("why can't this role do X?")
- When auditing existing policies to check if they're broader than needed

### Wildcard dangers: `Action: '*'` and `Resource: '*'`

Wildcards are tempting because they "just work." But they create two problems:

1. **Blast radius:** `"Action": "s3:*"` grants *every* S3 action — not just reads and writes, but also `DeleteBucket`, `PutBucketPolicy` (changing who else has access), `PutBucketVersioning` (disabling version protection), and dozens more. Many of these are dangerous in the hands of an attacker.

2. **Forward-compatibility risk:** When AWS adds new S3 actions (and they do — S3 Tables, S3 Vectors, S3 Metadata all added new actions in 2024-2025), a wildcard policy automatically grants those too. Your policy silently becomes broader over time.

**How to narrow wildcards:**
- **Action:** Replace `s3:*` with the specific actions needed. Common groupings:
  - Read only: `s3:GetObject`, `s3:ListBucket`
  - Read/write: add `s3:PutObject`
  - With delete: add `s3:DeleteObject`
- **Resource:** Replace `*` with specific ARNs (see "Scoping S3 policies" below)

### Reading CloudTrail to right-size policies

**What CloudTrail shows you:** Every AWS API call made in your account. For S3, this includes management events (like `CreateBucket`, `PutBucketPolicy`) by default, and data events (like `GetObject`, `PutObject`) if you enable them.

**How to use it for least privilege:**
1. Start with a broader policy (not wildcard, but broader than you think you'll need)
2. Let the user/role work normally for 30-90 days
3. Query CloudTrail to see which actions were actually used
4. Narrow the policy to only those actions

**Querying CloudTrail for S3 actions by a specific user:**

```bash
# Look up recent S3 actions by a specific user (management events)
aws cloudtrail lookup-events \
  --lookup-attributes AttributeKey=Username,AttributeValue=overprivileged-user \
  --start-time 2026-05-01T00:00:00Z \
  --end-time 2026-06-06T00:00:00Z \
  --query 'Events[?contains(EventSource, `s3`)].{Time:EventTime, Action:EventName, Source:EventSource}'
```

For data-level events (GetObject, PutObject), you must have a CloudTrail trail with S3 data events enabled:

```bash
# Check if your trail captures S3 data events
aws cloudtrail get-event-selectors --trail-name your-trail-name
```

> ⚠️ **Caveat:** CloudTrail data events for S3 cost $0.10 per 100,000 events. For high-volume buckets, this adds up. Enable them selectively on buckets where you need the audit trail, not account-wide on all buckets.

**IAM Access Analyzer can also generate policies from CloudTrail:** Instead of manually reading logs, you can use Access Analyzer's policy generation feature, which analyses 90 days of CloudTrail data and produces a scoped policy. This is available in the Console under **IAM → Access Analyzer → Policy generation**.

### Scoping S3 policies: bucket, prefix, and object ARNs

S3 Resource ARNs let you control access at three levels of granularity:

**Bucket-level** — operations on the bucket itself:
```
arn:aws:s3:::my-bucket
```
Used for: `s3:ListBucket`, `s3:GetBucketLocation`, `s3:GetBucketPolicy`

**Object-level (all objects)** — operations on any object in the bucket:
```
arn:aws:s3:::my-bucket/*
```
Used for: `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject`

**Prefix-level (objects under a path)** — operations on objects under a specific prefix:
```
arn:aws:s3:::my-bucket/projects/alpha/*
```
Used for: Same object operations, but only on objects whose key starts with `projects/alpha/`

You can also use `s3:prefix` as a **Condition** on `ListBucket` to restrict which prefixes a user can list:

```json
{
    "Sid": "AllowListUnderAlpha",
    "Effect": "Allow",
    "Action": "s3:ListBucket",
    "Resource": "arn:aws:s3:::my-bucket",
    "Condition": {
        "StringLike": {
            "s3:prefix": "projects/alpha/*"
        }
    }
}
```

```mermaid
graph TD
    B["arn:aws:s3:::my-bucket<br/>(bucket-level: ListBucket, GetBucketLocation)"]
    B --> O1["projects/alpha/*<br/>arn:aws:s3:::my-bucket/projects/alpha/*<br/>(prefix-scoped: Get/Put/Delete only here)"]
    B --> O2["projects/beta/*<br/>arn:aws:s3:::my-bucket/projects/beta/*<br/>(different team — no access)"]
    B --> O3["top-level-file.txt<br/>arn:aws:s3:::my-bucket/top-level-file.txt<br/>(single-object scope possible)"]

    style O1 fill:#c8e6c9
    style O2 fill:#ffcdd2
    style O3 fill:#fff9c4
```

**Common mistake:** Using only the bucket ARN (`arn:aws:s3:::my-bucket`) for object operations like `GetObject`. This won't work — `GetObject` requires the *object* ARN (`arn:aws:s3:::my-bucket/*`). Conversely, `ListBucket` requires the *bucket* ARN, not the object ARN. You almost always need both in a single policy.

---

## Worked example

We'll create a user with an overly broad S3 policy, then systematically narrow it using the tools covered in this lesson.

### Setup: create the test environment

```bash
# Create a test bucket (replace XXXXXX with random characters for uniqueness)
aws s3 mb s3://least-priv-lab-XXXXXX

# Upload test objects at different prefixes
echo "alpha data" > /tmp/alpha-file.txt
echo "beta data" > /tmp/beta-file.txt
echo "top-level data" > /tmp/top-level.txt
aws s3 cp /tmp/alpha-file.txt s3://least-priv-lab-XXXXXX/projects/alpha/data.txt
aws s3 cp /tmp/beta-file.txt s3://least-priv-lab-XXXXXX/projects/beta/data.txt
aws s3 cp /tmp/top-level.txt s3://least-priv-lab-XXXXXX/top-level.txt
```

### Step 1: Create the overly broad policy

```bash
# Create a customer-managed policy with s3:* on *
aws iam create-policy \
  --policy-name OverlyBroadS3 \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Sid": "TooMuchAccess",
        "Effect": "Allow",
        "Action": "s3:*",
        "Resource": "*"
      }
    ]
  }'
```

Note the `Arn` in the output — you'll need it below (format: `arn:aws:iam::ACCOUNT_ID:policy/OverlyBroadS3`).

```bash
# Create a test user and attach the broad policy
aws iam create-user --user-name least-priv-user
aws iam attach-user-policy \
  --user-name least-priv-user \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/OverlyBroadS3

# Create access keys
aws iam create-access-key --user-name least-priv-user

# Configure a profile
aws configure set aws_access_key_id AKIA... --profile least-priv
aws configure set aws_secret_access_key wJal... --profile least-priv
aws configure set region us-east-1 --profile least-priv
```

### Step 2: Test with Policy Simulator (Console)

1. Open **IAM → Policy Simulator** (https://policysim.aws.amazon.com/)
2. In the left panel, expand **Users** and select `least-priv-user`
3. Under **Policy Simulator**, select **Amazon S3** as the service
4. Select these actions: `GetObject`, `PutObject`, `DeleteObject`, `DeleteBucket`, `PutBucketPolicy`
5. Click **Run Simulation**

**Expected result:** All five actions show **allowed**. This is the problem — the user can delete buckets and change bucket policies, not just read and write objects.

6. Now set the **Resource** field to `arn:aws:s3:::least-priv-lab-XXXXXX/*` and re-run
7. Still all allowed — because `Resource: *` matches everything

### Step 3: Use Access Analyzer to identify the problem

**Enable Access Analyzer (if not already enabled):**

Console path:
1. **IAM → Access Analyzer → Create analyzer**
2. Analyzer name: `account-analyzer`
3. Zone of trust: **Current account**
4. Click **Create analyzer**

CLI path:
```bash
aws accessanalyzer create-analyzer \
  --analyzer-name account-analyzer \
  --type ACCOUNT
```

**Validate the overly broad policy:**

Console path:
1. **IAM → Policies → OverlyBroadS3 → Policy document**
2. Click **Validate policy** (button in the policy editor)
3. Access Analyzer reports findings such as:
   - **WARNING:** "Using a wildcard (`*`) in the action and the resource can allow for access to unintended resources or actions."

CLI path:
```bash
aws accessanalyzer validate-policy \
  --policy-type IDENTITY_POLICY \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Action": "s3:*",
        "Resource": "*"
      }
    ]
  }'
```

Review the findings — Access Analyzer will flag the wildcard action and wildcard resource as security warnings.

### Step 4: Narrow the policy

Replace the broad policy with one scoped to only what's needed — `GetObject` and `ListBucket` on one specific bucket:

```bash
# Create the narrowed policy
aws iam create-policy \
  --policy-name ScopedS3ReadOnly \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Sid": "AllowListBucket",
        "Effect": "Allow",
        "Action": "s3:ListBucket",
        "Resource": "arn:aws:s3:::least-priv-lab-XXXXXX"
      },
      {
        "Sid": "AllowGetObject",
        "Effect": "Allow",
        "Action": "s3:GetObject",
        "Resource": "arn:aws:s3:::least-priv-lab-XXXXXX/*"
      }
    ]
  }'

# Detach the old broad policy and attach the new one
aws iam detach-user-policy \
  --user-name least-priv-user \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/OverlyBroadS3

aws iam attach-user-policy \
  --user-name least-priv-user \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/ScopedS3ReadOnly
```

### Step 5: Re-test with Policy Simulator

1. Return to **IAM → Policy Simulator**
2. Select `least-priv-user` again (click **Refresh** if needed to pick up the new policy)
3. Select **Amazon S3** and choose: `GetObject`, `PutObject`, `DeleteObject`, `ListBucket`
4. Set **Resource** to `arn:aws:s3:::least-priv-lab-XXXXXX/*` for object actions, and `arn:aws:s3:::least-priv-lab-XXXXXX` for `ListBucket`
5. Click **Run Simulation**

**Expected result:**
- `GetObject` → **allowed** ✅
- `ListBucket` → **allowed** ✅
- `PutObject` → **implicitly denied** ✅
- `DeleteObject` → **implicitly denied** ✅

This is what properly scoped access looks like.

### Step 6: Verify from the CLI (positive + negative tests)

```bash
# Positive test: read should work
aws s3 ls s3://least-priv-lab-XXXXXX/ --profile least-priv
# Expected: lists the three objects

aws s3 cp s3://least-priv-lab-XXXXXX/projects/alpha/data.txt /tmp/read-check.txt --profile least-priv
cat /tmp/read-check.txt
# Expected: "alpha data"

# Negative test: write should be denied
echo "unauthorized" > /tmp/attack.txt
aws s3 cp /tmp/attack.txt s3://least-priv-lab-XXXXXX/hacked.txt --profile least-priv
# Expected: "upload failed: ... An error occurred (AccessDenied)"
```

### SDK path (boto3)

```python
import boto3
from botocore.exceptions import ClientError

session = boto3.Session(profile_name='least-priv')
s3 = session.client('s3')

bucket = 'least-priv-lab-XXXXXX'

# Positive test: GetObject should work
obj = s3.get_object(Bucket=bucket, Key='projects/alpha/data.txt')
print(obj['Body'].read().decode())  # "alpha data"

# Negative test: PutObject should be denied
try:
    s3.put_object(Bucket=bucket, Key='hacked.txt', Body=b'unauthorized')
    print("ERROR: PutObject should have been denied!")
except ClientError as e:
    if e.response['Error']['Code'] == 'AccessDenied':
        print("Correctly denied: PutObject is not allowed")
    else:
        raise
```

---

## Hands-on lab

### Instructions

1. **Create the test bucket** and upload sample objects at `projects/alpha/`, `projects/beta/`, and the bucket root
2. **Create the overly broad policy** (`s3:*` on `*`) and attach it to a test user
3. **Use the Policy Simulator** (Console) to test what the broad policy allows — simulate `GetObject`, `PutObject`, `DeleteObject`, `DeleteBucket`, and `PutBucketPolicy`. Confirm all are allowed.
4. **Enable IAM Access Analyzer** and run **Validate policy** on the overly broad policy. Note the warnings it produces.
5. **Create the narrowed policy** allowing only `s3:GetObject` and `s3:ListBucket` on your specific bucket
6. **Swap the policies** — detach the broad policy and attach the narrowed one
7. **Re-test with Policy Simulator** — confirm `GetObject` and `ListBucket` are allowed, and `PutObject` and `DeleteObject` are denied
8. **Run CLI tests:**
   - **Positive test:** List objects and download a file using the `--profile` for the test user
   - **Negative test:** Attempt to upload a file — confirm `AccessDenied`
9. **Bonus — prefix-level scoping:** Modify the policy to only allow `GetObject` on `projects/alpha/*`. Verify the user can read `projects/alpha/data.txt` but *not* `projects/beta/data.txt`.

### Success criteria

- [ ] Overly broad policy (`s3:*` on `*`) is created and attached
- [ ] Policy Simulator confirms broad policy allows dangerous actions (`DeleteBucket`, `PutBucketPolicy`)
- [ ] Access Analyzer flags the wildcard policy with security warnings
- [ ] Narrowed policy (`GetObject` + `ListBucket` on one bucket) replaces the broad policy
- [ ] Policy Simulator confirms narrowed policy denies `PutObject` and `DeleteObject`
- [ ] CLI positive test: user can list and read objects
- [ ] CLI negative test: user gets `AccessDenied` on `PutObject`

---

## Common pitfalls

1. **"I'll start broad and narrow later" — and never narrowing.** This is the most common failure mode. Teams grant `s3:*` "temporarily" and it stays that way for years. Set a calendar reminder to revisit permissions within 30 days. Better yet, start narrow and add permissions as needed.

2. **Forgetting that permissions boundaries don't grant access.** A boundary only sets a ceiling. You still need an identity policy to actually grant permissions. If a user has a boundary but no identity policy, they can't do anything. This confuses people who expect the boundary to work like a regular policy.

3. **Not testing the deny case.** Proving that `GetObject` works is only half the job. You must also prove that `PutObject`, `DeleteObject`, and other dangerous actions are *denied*. If you don't test the negative case, you don't know your policy is correct.

4. **Using `s3:*` when you mean `s3:Get*`.** The wildcard `s3:*` includes over 100 S3 actions. If you only need reads, spell out `s3:GetObject` and `s3:ListBucket`. Yes, it's more typing. That's the point — it forces you to think about what you're granting.

5. **Scoping to `arn:aws:s3:::my-bucket/*` but forgetting `arn:aws:s3:::my-bucket`.** Object-level operations (GetObject, PutObject) use the `/*` ARN. Bucket-level operations (ListBucket) use the bare bucket ARN. Omitting either one causes confusing partial access. Always include both when granting read access.

6. **Ignoring CloudTrail data events for S3.** Management events (CreateBucket, PutBucketPolicy) are logged by default, but data events (GetObject, PutObject) are not. Without data event logging, you can't see which objects a user actually accessed — which means you can't right-size policies based on actual usage.

---

> **Best part:** The IAM Policy Simulator lets you answer "would this action be allowed?" without actually trying it. This means you can validate a policy *before* deploying it, not after something goes wrong. Combine it with Access Analyzer's policy validation and you catch problems before they reach production.

> ⚠️ **Caveat:** The Policy Simulator evaluates policies attached to the *current* state of the principal. If you're testing a policy you haven't attached yet, you need to use the "custom policy" mode (paste the JSON) rather than selecting the user. Also, resource-based policies (bucket policies) may interact with identity policies in ways the simulator doesn't always fully represent — always do a real CLI test as your final verification.

---

## Knowledge check

1. **A developer's policy has `"Action": "s3:*", "Resource": "*"`. They only use `GetObject` and `ListBucket`. What's the risk, and what would you change?**

2. **You attach a permissions boundary that allows only `s3:GetObject` and `s3:ListBucket`. The user's identity policy grants `s3:*`. Can the user call `PutObject`? Why or why not?**

3. **You scoped a policy to `"Resource": "arn:aws:s3:::my-bucket/projects/alpha/*"` but the user gets `AccessDenied` on `ListBucket`. Why?** (Judgement question — think about which ARN type `ListBucket` requires.)

4. **Your team asks you to decide between two approaches: (A) start with broad permissions and narrow after 90 days of CloudTrail data, or (B) start with minimal permissions and add as developers request access. Which would you recommend and why?**

5. **IAM Access Analyzer reports a finding that your S3 bucket is accessible from an external AWS account. How do you determine whether this is intentional or a misconfiguration?**

<details>
<summary>Answer key</summary>

1. **Risk:** If the credentials leak, an attacker gets full S3 access: delete buckets, exfiltrate all data, modify bucket policies to grant persistent access, disable versioning. Also, new S3 actions added by AWS are automatically included. **Fix:** Replace with `"Action": ["s3:GetObject", "s3:ListBucket"]` and scope `Resource` to the specific bucket ARNs needed (both the bucket and object ARNs).

2. **No.** The effective permissions are the *intersection* of the identity policy and the permissions boundary. The boundary only allows `GetObject` and `ListBucket`, so even though the identity policy allows `s3:*`, `PutObject` is outside the boundary and is denied.

3. `ListBucket` is a bucket-level operation that requires the *bucket* ARN (`arn:aws:s3:::my-bucket`), not the object ARN. The prefix `projects/alpha/*` is an object path pattern. To restrict `ListBucket` to a specific prefix, use the bucket ARN as the resource and add a `Condition` with `s3:prefix`: `"Condition": {"StringLike": {"s3:prefix": "projects/alpha/*"}}`.

4. **Approach (B) is better.** Starting narrow follows least privilege from day one — the exposure window is zero. Approach (A) creates a 90-day window where credentials have more access than needed, and there's a real risk the narrowing never happens ("it works, don't touch it"). The friction of developers requesting specific permissions is a feature, not a bug: it creates an audit trail and forces teams to think about what they actually need. That said, approach (A) is pragmatic for *existing* overly broad policies you're inheriting — use CloudTrail to right-size what's already deployed, but don't create *new* broad policies with the plan to narrow later.

5. **Check the finding details:** Access Analyzer shows which principal has access, through which policy (bucket policy, ACL, or Access Point), and the specific actions allowed. Check whether the external account ID belongs to a known partner, a cross-account pipeline you intentionally set up, or an account you don't recognise. If intentional, **archive** the finding with a note explaining why. If unintentional, fix the bucket policy to remove the external access and verify via Policy Simulator.

</details>

---

## Cleanup

```bash
# 1. Detach policies from the test user
aws iam detach-user-policy \
  --user-name least-priv-user \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/ScopedS3ReadOnly

# If you still have the broad policy attached (in case you didn't swap):
aws iam detach-user-policy \
  --user-name least-priv-user \
  --policy-arn arn:aws:iam::ACCOUNT_ID:policy/OverlyBroadS3 2>/dev/null

# Also clean up the inline policy from the discovery section user
aws iam delete-user-policy \
  --user-name overprivileged-user \
  --policy-name TooMuchAccess 2>/dev/null

# 2. Delete access keys
aws iam list-access-keys --user-name least-priv-user \
  --query 'AccessKeyMetadata[].AccessKeyId' --output text | \
  xargs -I {} aws iam delete-access-key --user-name least-priv-user --access-key-id {}

aws iam list-access-keys --user-name overprivileged-user \
  --query 'AccessKeyMetadata[].AccessKeyId' --output text | \
  xargs -I {} aws iam delete-access-key --user-name overprivileged-user --access-key-id {} 2>/dev/null

# 3. Delete test users
aws iam delete-user --user-name least-priv-user
aws iam delete-user --user-name overprivileged-user 2>/dev/null

# 4. Delete customer-managed policies
aws iam delete-policy --policy-arn arn:aws:iam::ACCOUNT_ID:policy/OverlyBroadS3
aws iam delete-policy --policy-arn arn:aws:iam::ACCOUNT_ID:policy/ScopedS3ReadOnly

# 5. Delete Access Analyzer (if created for this lesson)
aws accessanalyzer delete-analyzer --analyzer-name account-analyzer

# 6. Delete the test bucket and contents
aws s3 rb s3://least-priv-lab-XXXXXX --force

# 7. Remove CLI profiles
aws configure set aws_access_key_id "" --profile least-priv
aws configure set aws_secret_access_key "" --profile least-priv
aws configure set aws_access_key_id "" --profile overprivileged
aws configure set aws_secret_access_key "" --profile overprivileged

# 8. Verify cleanup
echo "--- Verify: no test users remain ---"
aws iam list-users --query "Users[?contains(UserName, 'least-priv') || contains(UserName, 'overprivileged')]"

echo "--- Verify: no test policies remain ---"
aws iam list-policies --scope Local \
  --query "Policies[?PolicyName=='OverlyBroadS3' || PolicyName=='ScopedS3ReadOnly']"

echo "--- Verify: no test buckets remain ---"
aws s3 ls 2>/dev/null | grep least-priv-lab || echo "No test buckets found"
```

---

## Going deeper

- [IAM Access Analyzer](https://docs.aws.amazon.com/IAM/latest/UserGuide/what-is-access-analyzer.html) — Official guide to findings, policy validation, and policy generation
- [IAM Policy Simulator](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_testing-policies.html) — How to test policies without deploying them
- [Permissions boundaries for IAM entities](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html) — Deep dive into boundary mechanics and delegation use cases
- [Actions, resources, and condition keys for Amazon S3](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazons3.html) — Complete reference for every S3 action and its required resource type
- **Try this next:** IAM-05 covers cross-account access — how to securely share S3 buckets between AWS accounts using resource policies and roles, without making anything public.
