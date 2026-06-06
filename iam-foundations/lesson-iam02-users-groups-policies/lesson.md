---
tier: iam-foundations
lesson_id: "IAM-02"
title: "Users, Groups & Policies"
competencies: [2]
prerequisites: ["IAM-01"]
est_minutes: 60
aws_services_touched: [iam, s3]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-02 — Users, Groups & Policies

## Scenario hook

Your manager asks you to give a new team member read-only access to a project's S3 bucket. You could attach a policy directly to their user, but what happens when five more people join the team? And what exactly goes *inside* a policy? This lesson teaches you to create users, organise them into groups, and write the JSON policies that control what they can do.

## Learning objectives

By the end of this lesson you can:

1. Create an IAM user and group via Console, CLI, and Terraform
2. Explain the anatomy of an IAM policy JSON document
3. Distinguish between AWS managed, customer managed, and inline policies
4. Attach a policy to a group and verify that a user in the group inherits it
5. Prove access works (positive test) and prove it's denied where expected (negative test)

---

## Inductive discovery

### Observe: what happens with no permissions?

Let's create a user with *zero* policies and see what they can do:

```bash
# Create a bare user — no policies, no groups
aws iam create-user --user-name zero-permissions-user

# Create access keys so we can test as this user
aws iam create-access-key --user-name zero-permissions-user
```

Save the `AccessKeyId` and `SecretAccessKey` from the output. Now configure a named profile for this user:

```bash
aws configure set aws_access_key_id AKIA... --profile zero-user
aws configure set aws_secret_access_key wJal... --profile zero-user
aws configure set region us-east-1 --profile zero-user
```

Now try to list S3 buckets as this user:

```bash
aws s3 ls --profile zero-user
```

**What happened?** You got `AccessDenied`. The user exists and is authenticated, but has zero permissions.

### Question

How do we give this user the ability to *read* from S3 but *not write*? And how do we do it in a way that scales to 50 users?

### Principle

You give permissions by attaching **policies** — and you scale by attaching them to **groups** rather than individual users. A policy is a JSON document that says "Allow (or Deny) these Actions on these Resources under these Conditions."

---

## Concept

### IAM policy anatomy

Every IAM policy is a JSON document with this structure:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowS3ReadOnly",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "arn:aws:s3:::my-bucket",
                "arn:aws:s3:::my-bucket/*"
            ],
            "Condition": {
                "IpAddress": {
                    "aws:SourceIp": "203.0.113.0/24"
                }
            }
        }
    ]
}
```

Let's break down each field:

**`Version`** — Always `"2012-10-17"`. This is the policy language version, not your policy's version. Don't change it.

**`Statement`** — An array of permission rules. Each statement has:

- **`Sid`** (optional) — A human-readable label. Doesn't affect behaviour but makes policies readable.
- **`Effect`** — Either `"Allow"` or `"Deny"`. No other values.
- **`Action`** — Which API operations this statement applies to. Format: `service:Action` (e.g. `s3:GetObject`, `iam:CreateUser`). Use `"*"` for all actions (dangerous in production).
- **`Resource`** — Which AWS resources this applies to, specified as ARNs. Note S3 requires *two* ARN patterns: one for the bucket (`arn:aws:s3:::bucket`) for bucket-level operations like `ListBucket`, and one with `/*` (`arn:aws:s3:::bucket/*`) for object-level operations like `GetObject`.
- **`Condition`** (optional) — Extra constraints: IP ranges, MFA required, time of day, tags, etc.

### Three types of policies

| Type | What it is | Who creates it | Where it lives |
|------|-----------|---------------|----------------|
| **AWS managed** | Pre-built by AWS (e.g. `AmazonS3ReadOnlyAccess`) | AWS | Shared across all accounts |
| **Customer managed** | Written by you, reusable across users/groups/roles | You | Your account |
| **Inline** | Embedded directly in a single user, group, or role | You | That specific principal only |

**When to use which:**
- **AWS managed** — quick start, common use cases (read-only S3, admin access)
- **Customer managed** — production, when you need precise control and reuse
- **Inline** — rare; use when a policy is tightly bound to one principal and should be deleted with it

### Users vs Groups

**IAM User:** A single identity. You *can* attach policies directly to a user, but this doesn't scale.

**IAM Group:** A collection of users. Attach policies to the group → all members inherit them. This is how you manage permissions for teams.

```mermaid
graph LR
    P["S3ReadOnlyAccess<br/>Policy"] --> G["s3-readers<br/>Group"]
    G --> U1["alice"]
    G --> U2["bob"]
    G --> U3["carol"]
```

If you need to revoke read access from the whole team, you detach one policy from one group — not from 50 individual users.

---

## Worked example

We'll create a group `s3-readers`, attach an S3 read-only policy, add a test user, and prove they can read but not write.

### Console path

**Create the group:**
1. **IAM → User groups → Create group**
2. Group name: `s3-readers`
3. Under **Attach permissions policies**, search for `AmazonS3ReadOnlyAccess`
4. Check it → **Create group**

**Create a test user and add to the group:**
1. **IAM → Users → Create user**
2. Username: `test-reader`
3. Check **Provide user access to the AWS Management Console** (optional — we'll test via CLI)
4. **Next** → **Add user to group** → check `s3-readers` → **Next → Create user**
5. **Create access key:** Click the user → **Security credentials** → **Create access key** → choose **Command Line Interface (CLI)** → **Next → Create access key**
6. Save the keys

### CLI path

```bash
# Create the group
aws iam create-group --group-name s3-readers

# Attach the AWS managed read-only S3 policy
aws iam attach-group-policy \
  --group-name s3-readers \
  --policy-arn arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess

# Create a test user
aws iam create-user --user-name test-reader

# Add user to group
aws iam add-user-to-group \
  --user-name test-reader \
  --group-name s3-readers

# Create access keys for testing
aws iam create-access-key --user-name test-reader
```

### Verify: positive test (read should work)

```bash
# Configure a profile for the test user (use the keys from above)
aws configure set aws_access_key_id AKIA... --profile test-reader
aws configure set aws_secret_access_key wJal... --profile test-reader
aws configure set region us-east-1 --profile test-reader

# First, create a bucket and object with your admin user
aws s3 mb s3://iam-lesson-test-XXXXXX
echo "test data" > /tmp/test-iam.txt
aws s3 cp /tmp/test-iam.txt s3://iam-lesson-test-XXXXXX/data.txt

# Now read as the test-reader — this should SUCCEED
aws s3 ls s3://iam-lesson-test-XXXXXX/ --profile test-reader
aws s3 cp s3://iam-lesson-test-XXXXXX/data.txt /tmp/read-test.txt --profile test-reader
cat /tmp/read-test.txt
# Expected: "test data"
```

### Verify: negative test (write should be denied)

```bash
# Try to upload as the test-reader — this should FAIL
echo "unauthorized write" > /tmp/bad-write.txt
aws s3 cp /tmp/bad-write.txt s3://iam-lesson-test-XXXXXX/hacked.txt --profile test-reader
# Expected: "upload failed: ... An error occurred (AccessDenied)"
```

This is the pattern you'll use throughout this curriculum: **positive test** (prove the happy path works) + **negative test** (prove the denied case is actually denied).

### Terraform path

See `lab/terraform/main.tf` for a complete Terraform version that creates the group, user, and policy attachment.

---

## Hands-on lab

### Instructions

1. Create the `s3-readers` group with `AmazonS3ReadOnlyAccess` (use Console or CLI)
2. Create the `test-reader` user and add to the group
3. Configure a CLI profile for `test-reader`
4. Run the positive test: list and download objects from a test bucket
5. Run the negative test: attempt to upload — confirm `AccessDenied`
6. **Bonus:** In the Console, go to **IAM → Users → test-reader → Permissions** and observe that the policy is inherited "via group `s3-readers`"
7. **Bonus:** Look at the actual policy JSON: **IAM → Policies → AmazonS3ReadOnlyAccess → Policy document (JSON)**

### Success criteria

- [ ] `s3-readers` group exists with `AmazonS3ReadOnlyAccess` attached
- [ ] `test-reader` user is a member of `s3-readers`
- [ ] Positive test: `test-reader` can list/download S3 objects
- [ ] Negative test: `test-reader` gets `AccessDenied` on upload
- [ ] You can explain the difference between managed and inline policies

---

## Common pitfalls

1. **Attaching policies to users instead of groups.** Works for one person, becomes unmanageable at scale. Always use groups.

2. **Forgetting the two S3 ARN patterns.** `s3:ListBucket` needs the bucket ARN (`arn:aws:s3:::bucket`). `s3:GetObject` needs the object ARN (`arn:aws:s3:::bucket/*`). Missing either one causes confusing partial access.

3. **Using `AmazonS3FullAccess` when you mean read-only.** The names are similar. Always check what a managed policy actually allows before attaching it.

4. **Not testing denied operations.** It's not enough to prove access works — you must also prove it *doesn't* work where it shouldn't. Security is about the negative case.

5. **Leaving test users with access keys active.** After this lesson, clean up. Orphaned access keys are a security risk.

---

> ✅ **Best part:** Groups + policies give you scalable access control. Add 50 users to `s3-readers` and they all get the same permissions instantly. Change the policy once, and it applies to everyone.

> ⚠️ **Caveat:** AWS managed policies like `AmazonS3ReadOnlyAccess` grant access to *all* S3 buckets in the account. In production, you'd write a customer-managed policy scoped to specific buckets. We'll do that in IAM-04.

---

## Knowledge check

1. **What's the difference between `AmazonS3ReadOnlyAccess` and `AmazonS3FullAccess`?**

2. **You need to give three developers read-write access to one specific S3 bucket. Describe your approach.** (Judgement question.)

3. **A policy has `"Resource": "arn:aws:s3:::my-bucket"` but the user gets `AccessDenied` on `GetObject`. Why?**

4. **What does `"Effect": "Deny"` do differently from simply not having an Allow?**

<details>
<summary>Answer key</summary>

1. `AmazonS3ReadOnlyAccess` allows `s3:Get*`, `s3:List*`, and `s3:Describe*` on all S3 resources. `AmazonS3FullAccess` allows `s3:*` — all S3 actions including delete, write, and policy changes. Always check the actual JSON.

2. **Create a customer-managed policy** scoped to that bucket's ARN (both bucket and object ARNs). **Create a group** (e.g. `project-x-writers`), attach the policy, and add the three developers. Don't attach the policy to each user individually.

3. The bucket ARN (`arn:aws:s3:::my-bucket`) is for bucket-level operations like `ListBucket`. `GetObject` requires the *object* ARN: `arn:aws:s3:::my-bucket/*`. You need both in the policy.

4. An explicit `Deny` *overrides* any `Allow` from any other policy. Simply not having an Allow results in an implicit deny, which can be overridden by an Allow in another policy. Explicit Deny is stronger and cannot be overridden.

</details>

---

## Cleanup

```bash
# Delete the test user's access keys (list them first)
aws iam list-access-keys --user-name test-reader
aws iam delete-access-key --user-name test-reader --access-key-id AKIA...

# Remove from group
aws iam remove-user-from-group --user-name test-reader --group-name s3-readers

# Delete the user
aws iam delete-user --user-name test-reader

# Clean up zero-permissions-user from discovery section
aws iam list-access-keys --user-name zero-permissions-user
aws iam delete-access-key --user-name zero-permissions-user --access-key-id AKIA...
aws iam delete-user --user-name zero-permissions-user

# Detach policy and delete group
aws iam detach-group-policy \
  --group-name s3-readers \
  --policy-arn arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess
aws iam delete-group --group-name s3-readers

# Delete test bucket
aws s3 rb s3://iam-lesson-test-XXXXXX --force

# Remove the CLI profiles
aws configure set aws_access_key_id "" --profile test-reader
aws configure set aws_secret_access_key "" --profile test-reader
aws configure set aws_access_key_id "" --profile zero-user
aws configure set aws_secret_access_key "" --profile zero-user

# Verify
aws iam list-users --query "Users[?starts_with(UserName, 'test-') || starts_with(UserName, 'zero-')]"
```

---

## Going deeper

- [IAM policies and permissions](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies.html) — Official guide
- [IAM JSON policy reference](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies.html) — Complete element reference
- [Actions, resources, and condition keys for S3](https://docs.aws.amazon.com/service-authorization/latest/reference/list_amazons3.html) — Every S3 action and its required resource ARN
- **Try this next:** IAM-03 teaches roles — the modern replacement for attaching policies to users — and shows how to assume them with STS.
