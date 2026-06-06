---
tier: iam-foundations
lesson_id: "IAM-05"
title: "Cross-Account Access"
competencies: [2]
prerequisites: ["IAM-03"]
est_minutes: 60
aws_services_touched: [iam, s3, sts]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-05 — Cross-Account Access

## Scenario hook

Your company runs three AWS accounts — dev, staging, and prod — following AWS's recommended multi-account strategy. The data engineering team in the dev account needs to read files from an S3 bucket in the prod account to build dashboards against production data. You could create IAM users in the prod account and hand out long-lived credentials, but that's a security nightmare: leaked keys grant permanent access to production. This lesson teaches you the proper way — cross-account role assumption — and shows when a simpler bucket policy approach works instead.

## Learning objectives

By the end of this lesson you can:

1. Explain why organisations use multiple AWS accounts and how cross-account access enables collaboration between them
2. Compare the two approaches to cross-account S3 access — resource-based policies vs role assumption — and choose the right one
3. Write a trust policy that allows a principal in another account to assume a role
4. Use `aws:PrincipalOrgID` to grant access to any account in an AWS Organization without listing every account ID
5. Perform role chaining: assume a role, then assume a second role from that session
6. Verify cross-account access works (positive test) and prove direct access without role assumption is denied (negative test)

---

## Inductive discovery

### Observe: role assumption stops at the account boundary

In IAM-03 you learned to assume a role within your own account. Let's see what happens when a role's trust policy only trusts the local account:

```bash
# Check your current account ID
ACCOUNT_ID=$(aws sts get-caller-identity --query "Account" --output text)
echo "Your account: $ACCOUNT_ID"

# Create a role that trusts only YOUR account
aws iam create-role \
  --role-name local-only-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::'$ACCOUNT_ID':root"},
      "Action": "sts:AssumeRole"
    }]
  }'
```

This role's trust policy says "only principals in account `$ACCOUNT_ID` can assume me." If a user in a *different* account tried `sts:AssumeRole` with this role's ARN, they'd get `AccessDenied` — even if they have an identity-based policy allowing `sts:AssumeRole *`.

### Question

How do you let someone in Account A access an S3 bucket in Account B — without creating IAM users in Account B or sharing long-lived credentials?

### Principle

There are two mechanisms. **Resource-based policies** (bucket policies) let you name another account's principal directly in the `Principal` field. **Role assumption** lets you create a role in Account B that Account A's users assume, getting temporary credentials scoped to Account B. Role assumption is more flexible and the recommended pattern for most use cases.

---

## Concept

### Why multiple accounts?

AWS recommends a **multi-account strategy** rather than putting everything in one account. Here's why:

**Security isolation** — A compromised dev account can't reach production data. Blast radius is contained to one account.

**Billing separation** — Each account gets its own bill. You can track costs per team, project, or environment without complex tagging.

**Service quotas** — Each account has independent limits. A runaway Lambda in dev won't exhaust your prod concurrency quota.

**Regulatory compliance** — Some regulations require production data in a separate account with stricter controls.

Common multi-account patterns:
- **Dev / Staging / Prod** — environment isolation
- **Shared data lake** — a central account holds data, other accounts query it
- **Vendor access** — a partner's AWS account needs to drop files into your S3 bucket
- **Security/audit account** — centralized logging from all other accounts

The moment you have more than one account, you need cross-account access.

### Two approaches to cross-account S3 access

#### Approach 1: Resource-based policy (bucket policy)

You add the other account's principal directly to the S3 bucket policy in Account B:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowCrossAccountRead",
    "Effect": "Allow",
    "Principal": {
      "AWS": "arn:aws:iam::111111111111:root"
    },
    "Action": [
      "s3:GetObject",
      "s3:ListBucket"
    ],
    "Resource": [
      "arn:aws:s3:::prod-data-bucket",
      "arn:aws:s3:::prod-data-bucket/*"
    ]
  }]
}
```

**How it works:** The bucket in Account B says "I trust Account A's principals." Users in Account A *also* need an identity-based policy allowing `s3:GetObject` and `s3:ListBucket` on that bucket. **Both policies must allow the action** — the bucket policy alone is not enough.

**When to use it:**
- Simple, one-off access grants (e.g. a partner drops files into your bucket)
- When you don't want the external account to assume a role

**Limitations:**
- The calling principal retains its own account's identity — it doesn't "become" an Account B principal
- Object ownership gets complicated: by default, objects uploaded cross-account are owned by the *uploader's* account, not the bucket owner (though the `BucketOwnerEnforced` setting fixes this)
- Harder to audit centrally — you have to inspect every bucket policy

#### Approach 2: Role assumption (recommended)

You create a role in Account B with a trust policy that allows Account A's principals to assume it. The Account A user calls `sts:AssumeRole`, gets temporary credentials, and operates *as* an Account B principal.

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowAccountAToAssume",
    "Effect": "Allow",
    "Principal": {
      "AWS": "arn:aws:iam::111111111111:root"
    },
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": {
        "sts:ExternalId": "unique-external-id-12345"
      }
    }
  }]
}
```

**How it works:** Account A user assumes the role → STS returns temporary credentials → user accesses Account B's S3 *as* an Account B principal. The role's permissions policy controls what they can do.

**When to use it:**
- Most cross-account access scenarios
- When you want the external user to operate *as* an Account B principal (clean object ownership, simpler bucket policies)
- When you want centralized control — revoke the role, and all cross-account access stops

### Cross-account role assumption flow

Here's the full sequence when a user in Account A accesses S3 in Account B via role assumption:

```mermaid
sequenceDiagram
    participant UserA as 👤 User in Account A<br/>(111111111111)
    participant STS as 🔐 AWS STS
    participant RoleB as 🎭 Role in Account B<br/>(222222222222)
    participant S3B as 🪣 S3 in Account B

    Note over UserA: Has identity-based policy<br/>allowing sts:AssumeRole
    UserA->>STS: AssumeRole(arn:aws:iam::222222222222:role/cross-account-reader)
    Note over STS: Checks trust policy on RoleB:<br/>"Does it allow Account A?"
    Note over STS: Checks identity policy on UserA:<br/>"Can this user call AssumeRole?"
    STS-->>UserA: Temporary credentials<br/>(AccessKey, SecretKey, SessionToken)
    Note over UserA: Now operating as<br/>Account B principal
    UserA->>S3B: s3:ListBucket (using temp creds)
    Note over S3B: Checks RoleB's<br/>permissions policy
    S3B-->>UserA: ✅ Object list returned
```

**Two checks must pass for role assumption:**
1. **Trust policy on the role** (Account B) — must allow the caller's principal
2. **Identity-based policy on the caller** (Account A) — must allow `sts:AssumeRole` on the target role ARN

### Trust policy anatomy for cross-account

The trust policy (also called the "assume role policy document") is the gatekeeper. Let's examine the options for the `Principal` field:

**Trust the entire account (any principal in that account):**
```json
"Principal": {"AWS": "arn:aws:iam::111111111111:root"}
```
This doesn't mean only the root user. `root` here means "the account itself." Any IAM principal in account `111111111111` *that also has an identity-based policy allowing `sts:AssumeRole`* can assume this role.

**Trust a specific role (tighter):**
```json
"Principal": {"AWS": "arn:aws:iam::111111111111:role/data-team-role"}
```
Only the `data-team-role` in account `111111111111` can assume this role. Even other roles or users in that account with `sts:AssumeRole *` permissions are blocked.

**Trust a specific user (tightest, but fragile):**
```json
"Principal": {"AWS": "arn:aws:iam::111111111111:user/alice"}
```
Only `alice` can assume this role. If `alice` is deleted and recreated, the trust breaks because AWS uses internal principal IDs, not just names.

> ⚠️ **Caveat:** Trusting a specific IAM user is fragile. If the user is deleted and recreated with the same name, the internal principal ID changes, and the trust policy silently stops working. Prefer trusting roles or accounts.

### aws:PrincipalOrgID — Organisation-wide access

If your accounts are organised under an **AWS Organization**, you can avoid listing every account ID. The `aws:PrincipalOrgID` condition key matches any account in your organisation:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"AWS": "*"},
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": {
        "aws:PrincipalOrgID": "o-abc123def4"
      }
    }
  }]
}
```

**What this does:** Any principal in *any account* within the organisation `o-abc123def4` can assume this role (if they also have an identity-based policy allowing it). When you add a new account to the organisation, it automatically gets access — no trust policy update required.

**When to use it:**
- Shared services or data lake accounts accessed by many accounts in your org
- When you don't want to update trust policies every time a new account joins

**How to find your Organisation ID:**
```bash
aws organizations describe-organization --query "Organization.Id" --output text
```

> ✅ **Best part:** `aws:PrincipalOrgID` eliminates the "forgot to add the new account" problem. It's the right default for intra-org cross-account access in established organisations.

### Role chaining

**Role chaining** means assuming a role, and then from that assumed-role session, assuming *another* role. This is common in multi-account architectures:

```mermaid
graph LR
    U["👤 Alice<br/>(Account A)"] -->|"1. AssumeRole"| R1["🎭 jump-role<br/>(Account A)"]
    R1 -->|"2. AssumeRole<br/>from session"| R2["🎭 data-reader<br/>(Account B)"]
    R2 -->|"3. Read objects"| S3["🪣 S3 Bucket<br/>(Account B)"]
```

**Why chain roles?**
- **Security:** Alice doesn't have direct cross-account access. She must first assume a "jump" role that's been vetted, then that session assumes the target role.
- **Audit trail:** CloudTrail logs each assumption in the chain, giving you a clear provenance trail.
- **Separation of duties:** The jump role might require MFA; the target role might be scoped to specific resources.

**Key constraint:** Role chaining sessions are limited to **1 hour maximum**, regardless of the role's configured `MaxSessionDuration`. This is an AWS hard limit for chained sessions. Direct role assumptions can last up to 12 hours.

```bash
# Step 1: Assume the jump role
JUMP_CREDS=$(aws sts assume-role \
  --role-arn arn:aws:iam::111111111111:role/jump-role \
  --role-session-name jump-session \
  --query "Credentials" \
  --output json)

# Step 2: Use jump role creds to assume the target role
export AWS_ACCESS_KEY_ID=$(echo $JUMP_CREDS | jq -r '.AccessKeyId')
export AWS_SECRET_ACCESS_KEY=$(echo $JUMP_CREDS | jq -r '.SecretAccessKey')
export AWS_SESSION_TOKEN=$(echo $JUMP_CREDS | jq -r '.SessionToken')

TARGET_CREDS=$(aws sts assume-role \
  --role-arn arn:aws:iam::222222222222:role/data-reader \
  --role-session-name target-session \
  --query "Credentials" \
  --output json)

# Step 3: Use the target role creds
export AWS_ACCESS_KEY_ID=$(echo $TARGET_CREDS | jq -r '.AccessKeyId')
export AWS_SECRET_ACCESS_KEY=$(echo $TARGET_CREDS | jq -r '.SecretAccessKey')
export AWS_SESSION_TOKEN=$(echo $TARGET_CREDS | jq -r '.SessionToken')

# Now you're operating as data-reader in Account B
aws s3 ls s3://prod-data-bucket/
```

### S3 bucket policy for cross-account access

When using the resource-based approach, the bucket policy names the external principal:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowCrossAccountRoleRead",
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::111111111111:role/data-reader"
      },
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::shared-data-bucket",
        "arn:aws:s3:::shared-data-bucket/*"
      ]
    },
    {
      "Sid": "AllowOrgWideRead",
      "Effect": "Allow",
      "Principal": {"AWS": "*"},
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::shared-data-bucket",
        "arn:aws:s3:::shared-data-bucket/*"
      ],
      "Condition": {
        "StringEquals": {
          "aws:PrincipalOrgID": "o-abc123def4"
        }
      }
    }
  ]
}
```

The first statement trusts a specific role in account `111111111111`. The second uses `aws:PrincipalOrgID` to trust any principal in the organisation — useful for shared data lakes where many accounts need read access.

---

## Worked example

Since you likely have a single AWS account, we'll simulate cross-account patterns by creating two roles that trust each other, mimicking Account A and Account B.

### Setup: create the test bucket

```bash
# Use a unique bucket name
BUCKET_NAME="iam05-cross-account-lab-$(aws sts get-caller-identity --query Account --output text)-$(date +%s)"
echo "Bucket: $BUCKET_NAME"

aws s3 mb s3://$BUCKET_NAME
echo "cross-account test data" > /tmp/cross-account-data.txt
aws s3 cp /tmp/cross-account-data.txt s3://$BUCKET_NAME/data.txt
```

### Create the "Account B" role (the target)

This role has S3 read access and trusts the "Account A" role:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query "Account" --output text)

# Step 1: Create the target role with a placeholder trust (we'll update it after creating the source role)
aws iam create-role \
  --role-name account-b-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::'$ACCOUNT_ID':root"},
      "Action": "sts:AssumeRole"
    }]
  }'

# Step 2: Give it read-only access to the specific bucket
aws iam put-role-policy \
  --role-name account-b-role \
  --policy-name s3-read-policy \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::'$BUCKET_NAME'",
        "arn:aws:s3:::'$BUCKET_NAME'/*"
      ]
    }]
  }'
```

### Create the "Account A" role (the source / jump role)

This role simulates a user in Account A. It can assume the "Account B" role:

```bash
# Step 1: Create the source role
aws iam create-role \
  --role-name account-a-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"AWS": "arn:aws:iam::'$ACCOUNT_ID':root"},
      "Action": "sts:AssumeRole"
    }]
  }'

# Step 2: Give it permission to assume account-b-role
aws iam put-role-policy \
  --role-name account-a-role \
  --policy-name assume-account-b-policy \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Action": "sts:AssumeRole",
      "Resource": "arn:aws:iam::'$ACCOUNT_ID':role/account-b-role"
    }]
  }'
```

### Update the "Account B" trust policy to trust only "Account A" role

Now tighten the trust — instead of trusting the whole account, trust only `account-a-role`:

```bash
aws iam update-assume-role-policy \
  --role-name account-b-role \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::'$ACCOUNT_ID':role/account-a-role"
      },
      "Action": "sts:AssumeRole"
    }]
  }'
```

Wait a few seconds for the policy to propagate:

```bash
echo "Waiting 10 seconds for IAM propagation..."
sleep 10
```

### Console path

**Create account-b-role:**
1. **IAM → Roles → Create role**
2. **Trusted entity type:** AWS account → **Another AWS account** → enter your own account ID (for simulation)
3. Role name: `account-b-role`
4. Attach no AWS managed policies (we'll use an inline policy)
5. After creation: click the role → **Add permissions → Create inline policy** → JSON editor → paste the S3 read policy from above

**Create account-a-role:**
1. Same process, role name: `account-a-role`
2. Inline policy: allow `sts:AssumeRole` on `account-b-role`'s ARN

**Update trust on account-b-role:**
1. **IAM → Roles → account-b-role → Trust relationships → Edit trust policy**
2. Change the `Principal` to the ARN of `account-a-role`

### Verify: role chain assumption (positive test)

```bash
# Step 1: Assume account-a-role
echo "=== Step 1: Assuming account-a-role ==="
ROLE_A_CREDS=$(aws sts assume-role \
  --role-arn "arn:aws:iam::${ACCOUNT_ID}:role/account-a-role" \
  --role-session-name "account-a-session" \
  --query "Credentials" \
  --output json)

export AWS_ACCESS_KEY_ID=$(echo $ROLE_A_CREDS | jq -r '.AccessKeyId')
export AWS_SECRET_ACCESS_KEY=$(echo $ROLE_A_CREDS | jq -r '.SecretAccessKey')
export AWS_SESSION_TOKEN=$(echo $ROLE_A_CREDS | jq -r '.SessionToken')

# Confirm identity
aws sts get-caller-identity
# Expected: "assumed-role/account-a-role/account-a-session"

# Step 2: From account-a-role session, assume account-b-role (role chaining)
echo "=== Step 2: Chain-assuming account-b-role ==="
ROLE_B_CREDS=$(aws sts assume-role \
  --role-arn "arn:aws:iam::${ACCOUNT_ID}:role/account-b-role" \
  --role-session-name "account-b-session" \
  --query "Credentials" \
  --output json)

export AWS_ACCESS_KEY_ID=$(echo $ROLE_B_CREDS | jq -r '.AccessKeyId')
export AWS_SECRET_ACCESS_KEY=$(echo $ROLE_B_CREDS | jq -r '.SecretAccessKey')
export AWS_SESSION_TOKEN=$(echo $ROLE_B_CREDS | jq -r '.SessionToken')

# Confirm identity
aws sts get-caller-identity
# Expected: "assumed-role/account-b-role/account-b-session"

# Step 3: Access S3 through the chain
echo "=== Step 3: Accessing S3 as account-b-role ==="
aws s3 ls s3://$BUCKET_NAME/
aws s3 cp s3://$BUCKET_NAME/data.txt /tmp/cross-account-result.txt
cat /tmp/cross-account-result.txt
# Expected: "cross-account test data"

# Clean up environment variables
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
```

### Verify: direct access without role assumption is denied (negative test)

```bash
# Assume ONLY account-a-role (skip the chain to account-b-role)
ROLE_A_CREDS=$(aws sts assume-role \
  --role-arn "arn:aws:iam::${ACCOUNT_ID}:role/account-a-role" \
  --role-session-name "direct-attempt" \
  --query "Credentials" \
  --output json)

export AWS_ACCESS_KEY_ID=$(echo $ROLE_A_CREDS | jq -r '.AccessKeyId')
export AWS_SECRET_ACCESS_KEY=$(echo $ROLE_A_CREDS | jq -r '.SecretAccessKey')
export AWS_SESSION_TOKEN=$(echo $ROLE_A_CREDS | jq -r '.SessionToken')

# Try S3 access directly from account-a-role — should FAIL
echo "=== Attempting S3 access as account-a-role (should be denied) ==="
aws s3 ls s3://$BUCKET_NAME/ 2>&1
# Expected: "An error occurred (AccessDenied)"

aws s3 cp s3://$BUCKET_NAME/data.txt /tmp/direct-attempt.txt 2>&1
# Expected: "download failed: ... An error occurred (AccessDenied)"

# Clean up environment variables
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
```

account-a-role has no S3 permissions — only `sts:AssumeRole` permission for `account-b-role`. The only way to reach S3 is to complete the chain.

---

## Hands-on lab

### Instructions

1. Create the test S3 bucket and upload a file
2. Create `account-b-role` with a trust policy that initially trusts your account root, and an inline policy granting S3 read access to the test bucket
3. Create `account-a-role` with a trust policy that trusts your account root, and an inline policy allowing `sts:AssumeRole` on `account-b-role`
4. Update `account-b-role`'s trust policy to trust only `account-a-role` (not the entire account)
5. Perform the role chain: assume `account-a-role` → assume `account-b-role` → read from S3
6. **Negative test:** Assume only `account-a-role` and try to access S3 directly — confirm `AccessDenied`
7. **Negative test:** Try to assume `account-b-role` directly (without going through `account-a-role`) from a principal that isn't `account-a-role` — confirm `AccessDenied`

### Success criteria

- [ ] `account-a-role` and `account-b-role` both exist
- [ ] `account-b-role`'s trust policy names `account-a-role` as the trusted principal (not account root)
- [ ] `account-b-role` has an inline policy granting S3 read on the test bucket
- [ ] `account-a-role` has an inline policy allowing `sts:AssumeRole` on `account-b-role`
- [ ] Positive test: the full chain (assume A → assume B → S3 read) succeeds
- [ ] Negative test: S3 access from `account-a-role` without chaining to `account-b-role` is denied
- [ ] Negative test: direct assumption of `account-b-role` from a principal other than `account-a-role` is denied

### Bonus challenge

Create a third role `account-c-role` that can also assume `account-b-role`. Update `account-b-role`'s trust policy to accept *both* `account-a-role` and `account-c-role` by adding a second statement. Test that both chains work.

---

## Common pitfalls

1. **Forgetting the identity-based policy on the caller side.** Cross-account role assumption requires *both* the trust policy on the target role (Account B says "I trust you") *and* an identity-based policy on the caller (Account A says "I allow you to assume roles"). Missing either one results in `AccessDenied`.

2. **Trusting an entire account when you mean to trust a specific role.** `"Principal": {"AWS": "arn:aws:iam::111111111111:root"}` means *any* IAM principal in that account can assume the role (if they have the right identity policy). For tighter security, trust a specific role ARN.

3. **Exceeding the 1-hour limit on chained sessions.** Role chaining caps session duration at 1 hour, even if `MaxSessionDuration` is set higher on the role. If your workload needs longer sessions, assume the target role directly instead of chaining.

4. **Not waiting for IAM propagation.** Trust policy changes can take several seconds to propagate globally. If `AssumeRole` fails immediately after updating a trust policy, wait 10-15 seconds and try again.

5. **Confusing the `root` principal with the root user.** In a trust policy, `arn:aws:iam::111111111111:root` means "the account" — it delegates trust to all IAM principals in that account. It does *not* mean only the root user can assume the role.

6. **Forgetting to unset environment variables.** After testing with assumed-role credentials, if you don't `unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN`, subsequent AWS CLI commands will use stale credentials instead of your default profile.

---

> ✅ **Best part:** Cross-account role assumption gives you temporary credentials, clean audit trails in CloudTrail, and the ability to revoke all cross-account access by deleting or modifying one role. It's the secure foundation for multi-account architectures.

> ⚠️ **Caveat:** In a real multi-account setup, you'd use AWS Organizations with `aws:PrincipalOrgID` and potentially AWS RAM (Resource Access Manager) for sharing. This single-account simulation teaches the mechanics, but production setups add Organization-level guardrails like Service Control Policies (SCPs) that can override role permissions.

---

## Knowledge check

1. **You update a trust policy to trust `arn:aws:iam::111111111111:root`. Does this mean only the root user in account `111111111111` can assume the role?**

2. **A data engineer in Account A needs to write files to an S3 bucket in Account B daily. Would you use a bucket policy or role assumption? Justify your choice.** (Judgement question.)

3. **Your role chain (assume Role A → assume Role B) keeps timing out after 1 hour, but Role B's `MaxSessionDuration` is set to 4 hours. Why?**

4. **You add a new AWS account to your Organisation. How can you grant it access to a shared S3 bucket without updating any trust policies or bucket policies?**

5. **An engineer assumes `account-a-role` and tries to call `s3:ListBucket` directly. The call fails with `AccessDenied`. They then chain-assume `account-b-role` and the same `s3:ListBucket` call succeeds. Explain why.**

<details>
<summary>Answer key</summary>

1. **No.** `arn:aws:iam::111111111111:root` means "the account itself" — any IAM principal (user, role, or federated identity) in account `111111111111` that has an identity-based policy allowing `sts:AssumeRole` on this role can assume it. The word "root" in the ARN refers to the account, not the root user specifically.

2. **Role assumption** is the better choice. The engineer accesses data daily, so you want temporary credentials (not long-lived keys), clean audit trails (CloudTrail logs each assumption), and the ability to revoke access centrally by modifying the role. A bucket policy could work technically, but the engineer's identity stays in Account A — object ownership, logging, and revocation are harder to manage. Role assumption also lets you require MFA or IP restrictions via conditions on the trust policy.

3. **Role chaining has a hard limit of 1 hour**, regardless of `MaxSessionDuration` on the target role. This is an AWS-imposed constraint. To get sessions longer than 1 hour, assume Role B directly instead of chaining through Role A. Alternatively, restructure the workflow to refresh credentials every hour.

4. **Use `aws:PrincipalOrgID`** in the trust policy or bucket policy. If the trust policy has a condition `"aws:PrincipalOrgID": "o-yourorgid"`, any account added to the organisation automatically gets access without policy changes. This is the recommended approach for intra-org access in multi-account setups.

5. **`account-a-role` has no S3 permissions** — its only permission is `sts:AssumeRole` on `account-b-role`. When the engineer tries `s3:ListBucket` as `account-a-role`, there's no policy allowing it, so it's implicitly denied. After chain-assuming `account-b-role`, the engineer operates under `account-b-role`'s permissions, which include an inline policy granting `s3:GetObject` and `s3:ListBucket` on the test bucket.

</details>

---

## Cleanup

```bash
# Remove inline policies from the roles
aws iam delete-role-policy --role-name account-b-role --policy-name s3-read-policy
aws iam delete-role-policy --role-name account-a-role --policy-name assume-account-b-policy

# Delete the roles
aws iam delete-role --role-name account-b-role
aws iam delete-role --role-name account-a-role

# Delete the local-only-role from the discovery section
aws iam delete-role --role-name local-only-role

# Delete the test bucket
aws s3 rb s3://$BUCKET_NAME --force

# Clean up local temp files
rm -f /tmp/cross-account-data.txt /tmp/cross-account-result.txt /tmp/direct-attempt.txt

# Ensure no stale credentials in your environment
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
```

**Verify cleanup:**

```bash
# Confirm roles are gone
aws iam get-role --role-name account-a-role 2>&1 | grep -q "NoSuchEntity" && echo "✅ account-a-role deleted" || echo "❌ account-a-role still exists"
aws iam get-role --role-name account-b-role 2>&1 | grep -q "NoSuchEntity" && echo "✅ account-b-role deleted" || echo "❌ account-b-role still exists"
aws iam get-role --role-name local-only-role 2>&1 | grep -q "NoSuchEntity" && echo "✅ local-only-role deleted" || echo "❌ local-only-role still exists"

# Confirm bucket is gone
aws s3 ls s3://$BUCKET_NAME 2>&1 | grep -q "NoSuchBucket" && echo "✅ Bucket deleted" || echo "❌ Bucket still exists"

# Confirm you're back to your original identity
aws sts get-caller-identity
```

---

## Going deeper

- [IAM tutorial: Delegate access across AWS accounts using IAM roles](https://docs.aws.amazon.com/IAM/latest/UserGuide/tutorial_cross-account-with-roles.html) — Official step-by-step walkthrough with two accounts
- [How IAM roles differ from resource-based policies](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_compare-resource-policies.html) — AWS's comparison of the two approaches
- [aws:PrincipalOrgID condition key](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-keys.html#condition-keys-principalorgid) — Reference for Organisation-wide conditions
- [Chaining roles with STS](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_terms-and-concepts.html#iam-term-role-chaining) — Official documentation on role chaining constraints
- **Try this next:** IAM-06 covers MFA, access key rotation, and credential best practices — essential for securing the cross-account roles you just learned to build.
