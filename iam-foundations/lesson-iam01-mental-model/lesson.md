---
tier: iam-foundations
lesson_id: "IAM-01"
title: "IAM Mental Model"
competencies: [2]
prerequisites: ["0002"]
est_minutes: 40
aws_services_touched: [iam, sts]
est_cost_usd: 0.00
cleanup_required: false
localstack_compatible: false
---

# IAM-01 — IAM Mental Model

## Scenario hook

You run `aws s3 cp report.pdf s3://team-bucket/` and get back `AccessDenied`. No explanation, no hint about what's wrong. You have no idea whether the problem is your user, the bucket, a policy, or something else entirely. This lesson gives you the mental model to diagnose any IAM problem — starting with *how AWS decides whether to allow or deny every single API call*.

## Learning objectives

By the end of this lesson you can:

1. Explain the difference between authentication and authorization
2. Name the four types of IAM principals and when each is used
3. Explain why the root user should never be used for daily work
4. Describe the request flow: how AWS evaluates every API call
5. Use `aws sts get-caller-identity` to verify who you are

---

## Inductive discovery

### Observe: who am I?

Run this right now:

```bash
aws sts get-caller-identity
```

You'll see something like:

```json
{
    "UserId": "AIDAEXAMPLEID",
    "Account": "123456789012",
    "Arn": "arn:aws:iam::123456789012:user/s3-tutorial-admin"
}
```

### Question

What is this telling you? Why does AWS need to know "who you are" before it lets you do anything? And what's the difference between knowing *who you are* and deciding *what you're allowed to do*?

### Principle

Every AWS API call goes through two gates:

1. **Authentication** — "Who are you?" AWS verifies your identity using credentials (access keys, session tokens, or Console login). The `get-caller-identity` command shows the result of this step.

2. **Authorization** — "Are you allowed to do this?" AWS checks your policies to decide if the authenticated identity is permitted to perform the requested action on the requested resource.

These are separate steps. You can be *authenticated* (AWS knows who you are) but *unauthorized* (your policies don't allow the action). That's what `AccessDenied` means.

---

## Concept

### What is IAM?

**AWS Identity and Access Management (IAM)** is the service that handles both authentication and authorization for your entire AWS account. It's not optional — every API call, whether from the Console, CLI, SDK, or Terraform, is evaluated by IAM.

Think of IAM as the security guard at the entrance of a building:
- **Authentication** = checking your ID badge (are you who you claim to be?)
- **Authorization** = checking the access list (is this person allowed into this room?)

### The four principal types

A **principal** is any entity that can make requests to AWS. There are four types:

```mermaid
graph TB
    subgraph "IAM Principals"
        R["ROOT USER<br/>God mode - full account control<br/>Use: NEVER except initial setup"]
        U["IAM USER<br/>Permanent credentials - password + access keys<br/>Use: Service accounts, legacy apps"]
        G["IAM GROUP<br/>Collection of users sharing policies<br/>Use: Organize permissions by team/role"]
        RL["IAM ROLE<br/>Temporary credentials, assumed on demand<br/>Use: EC2, Lambda, cross-account, CI/CD"]
    end
```

**Root user** — Created when you open an AWS account. Has unrestricted access to *everything*, including billing, account closure, and settings that no other principal can change. It's like having the master key to the building — you lock it in a safe and don't carry it around.

**IAM user** — A permanent identity with its own credentials (password for Console, access keys for CLI/SDK). Each user can have policies attached that define what they can do. Best practice: use IAM users sparingly; prefer roles for most things.

**IAM group** — Not a principal that can make API calls itself. It's an organizational tool: attach policies to a group, then add users to it. All users in the group inherit the group's policies. Example: a `Developers` group with read-only S3 access.

**IAM role** — The most important principal for modern AWS. A role has *no permanent credentials*. Instead, a trusted entity (a user, service, or another account) **assumes** the role and receives temporary credentials that expire. Roles are used for:
- EC2 instances that need S3 access (instance profile)
- Lambda functions that need to call AWS services (execution role)
- Cross-account access (Account A assumes a role in Account B)
- CI/CD pipelines (GitHub Actions, etc.)

### Why roles > users for most things

| | IAM User | IAM Role |
|---|---|---|
| Credentials | Permanent (access key + secret key) | Temporary (expire after 1–12 hours) |
| Rotation | Manual — you must rotate keys yourself | Automatic — new credentials every session |
| Leak impact | High — attacker has long-lived access | Lower — credentials expire quickly |
| Best for | Human Console login (being replaced by Identity Center) | Services, automation, cross-account |

### How AWS evaluates every request

When you make an API call (e.g. `aws s3 cp`), AWS follows this decision flow:

```mermaid
flowchart TD
    A[API Request] --> B{Authenticated?}
    B -->|No| C[DENIED - 403 Unauthenticated]
    B -->|Yes| D{Explicit DENY<br/>in any policy?}
    D -->|Yes| E[DENIED - 403 Access Denied]
    D -->|No| F{Explicit ALLOW<br/>in any policy?}
    F -->|No| G[DENIED - 403 Implicit Deny]
    F -->|Yes| H[ALLOWED - Request proceeds]
```

Key rules:
1. **Default deny** — if no policy says "Allow", it's denied
2. **Explicit deny wins** — a Deny statement overrides any Allow, always
3. **Multiple policies combine** — identity policies + resource policies + permission boundaries are all evaluated together

This is why `AccessDenied` can be tricky: the problem could be a missing Allow, an explicit Deny, or a permission boundary you didn't know existed.

### ARNs — how AWS identifies everything

An **ARN (Amazon Resource Name)** is a unique identifier for every resource in AWS. You'll see them constantly in policies and CLI output. The format:

```
arn:aws:SERVICE:REGION:ACCOUNT:RESOURCE
```

Examples:
```
arn:aws:s3:::my-bucket                          # S3 bucket (no region/account — S3 is global)
arn:aws:s3:::my-bucket/photos/*                  # All objects under photos/ prefix
arn:aws:iam::123456789012:user/alice             # IAM user (no region — IAM is global)
arn:aws:iam::123456789012:role/my-lambda-role    # IAM role
```

Understanding ARNs is essential for writing policies — the `Resource` field in every policy uses ARNs.

---

## Worked example

### Console: exploring the IAM dashboard

1. Go to **Services → IAM** (or search "IAM" in the top bar)
2. The **Dashboard** shows:
   - **Users** — how many IAM users exist
   - **Security recommendations** — root account MFA, unused credentials, etc.
   - **Account ID** and **sign-in URL** for IAM users
3. Click **Users** in the left sidebar — you'll see `s3-tutorial-admin` (created in setup)
4. Click the user → **Permissions** tab — you'll see `AdministratorAccess` attached
5. Click **Security credentials** tab — you'll see the access keys

### CLI: inspecting your identity

```bash
# Who am I?
aws sts get-caller-identity

# What policies does my user have?
aws iam list-attached-user-policies --user-name s3-tutorial-admin

# What does the AdministratorAccess policy actually say?
aws iam get-policy-version \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess \
  --version-id v1
```

The AdministratorAccess policy is simply:
```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "*",
            "Resource": "*"
        }
    ]
}
```

That's the most dangerous policy in AWS — it allows *everything* on *everything*. This is fine for a learning admin, but in production you'd use scoped policies.

### SDK (boto3): checking identity programmatically

```python
import boto3

sts = boto3.client('sts')
identity = sts.get_caller_identity()

print(f"Account:  {identity['Account']}")
print(f"User ARN: {identity['Arn']}")
print(f"User ID:  {identity['UserId']}")
```

---

## Hands-on lab

### Instructions

1. Run `aws sts get-caller-identity` and note your ARN
2. In the Console, navigate to **IAM → Users → your user → Permissions** — confirm the policy matches
3. In the Console, go to **IAM → Dashboard** — check the security recommendations
4. Run the CLI command to view the AdministratorAccess policy content
5. **Bonus:** Check if root user MFA is enabled: **IAM → Dashboard → Security recommendations**

### Success criteria

- [ ] `get-caller-identity` returns your IAM user ARN
- [ ] You can identify your attached policy in both Console and CLI
- [ ] You can read the AdministratorAccess policy JSON and explain what it does
- [ ] You've checked the IAM security recommendations dashboard

---

## Common pitfalls

1. **Using root for daily work.** Root bypasses all IAM controls. If root credentials leak, the attacker has absolute power — including deleting all CloudTrail logs and closing the account.

2. **Confusing "no policy" with "denied".** IAM defaults to deny. If you create a user and attach no policies, they can authenticate but do nothing. This is by design.

3. **Forgetting there are multiple policy types.** A request is evaluated against identity policies (on the user/role), resource policies (on the bucket/resource), permission boundaries, SCPs (if using Organizations), and session policies. Any one of these can deny.

4. **Thinking groups are principals.** You can't reference a group in a resource policy's `Principal` field. Groups are only for organizing users and attaching identity policies.

5. **Ignoring the Account ID.** Your 12-digit account ID appears in ARNs, cross-account policies, and support tickets. Know where to find it (IAM Dashboard, `get-caller-identity`, or top-right dropdown in Console).

---

> ✅ **Best part:** Once you understand the authn → authz → deny-by-default model, every `AccessDenied` becomes a solvable puzzle rather than a mystery. You can systematically check: Am I authenticated? Is there a Deny? Is there an Allow? Which policy is it in?

> ⚠️ **Caveat:** IAM policy evaluation gets more complex when you add resource policies, permission boundaries, SCPs, and session policies. The mental model here is correct but simplified — Tier 4 will cover the full S3-specific evaluation logic.

---

## Knowledge check

1. **What's the difference between authentication and authorization?**

2. **You create a new IAM user and attach no policies. They sign in to the Console. Can they see S3 buckets? Why or why not?**

3. **Why should you use IAM roles instead of IAM users for an EC2 instance that needs S3 access?** (Judgement question.)

4. **An IAM policy has both an explicit Allow and an explicit Deny for the same action. What happens?**

5. **What does this ARN refer to: `arn:aws:s3:::reports-bucket/finance/*`?**

<details>
<summary>Answer key</summary>

1. **Authentication** verifies identity ("who are you?") using credentials. **Authorization** determines permissions ("are you allowed to do this?") using policies. They're separate steps — you can be authenticated but unauthorized.

2. No. IAM defaults to deny. With no policies attached, the user is authenticated (they can log in) but unauthorized for any action. They'll see AccessDenied for S3 and everything else.

3. IAM roles provide **temporary credentials** that rotate automatically. If you embed access keys in an EC2 instance (IAM user approach), those keys are permanent — if the instance is compromised, the attacker has long-lived access. With a role (instance profile), credentials expire and rotate automatically, limiting the blast radius.

4. **Deny wins.** An explicit Deny always overrides an Allow, regardless of which policy it's in. This is IAM's most important rule.

5. All objects in the `finance/` prefix within the S3 bucket `reports-bucket`. The `/*` is a wildcard matching any object key that starts with `finance/`.

</details>

---

## Cleanup

This lesson created no AWS resources. Nothing to clean up.

---

## Going deeper

- [What is IAM?](https://docs.aws.amazon.com/IAM/latest/UserGuide/introduction.html) — Official AWS overview
- [IAM policy evaluation logic](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html) — The complete decision flowchart
- [IAM best practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html) — AWS's own checklist
- **Try this next:** IAM-02 creates your first users, groups, and policies — and proves they work by testing S3 access.
