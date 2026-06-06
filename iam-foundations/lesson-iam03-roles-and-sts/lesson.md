---
tier: iam-foundations
lesson_id: "IAM-03"
title: "IAM Roles & STS"
competencies: [2]
prerequisites: ["IAM-02"]
est_minutes: 75
aws_services_touched: [iam, sts, s3]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-03 — IAM Roles & STS

## Scenario hook

Your team runs an application on EC2 that uploads reports to S3 every night. A developer hard-coded AWS access keys into the app. Last week those keys leaked in a commit, and someone racked up charges in your account before you noticed. Your manager tells you: "No more long-lived keys on servers — use roles." But what *is* a role? How does an EC2 instance "become" a role? And where do the credentials come from if there are no access keys? This lesson answers all of that.

## Learning objectives

By the end of this lesson you can:

1. Explain how an IAM role differs from an IAM user and why roles eliminate long-lived credentials
2. Read and write a trust policy that controls *who* can assume a role
3. Describe how AWS STS issues temporary credentials (AccessKeyId, SecretAccessKey, SessionToken) and when they expire
4. Create a role, assume it from the CLI, and use the temporary credentials to interact with S3
5. Prove that temporary credentials enforce the role's permissions boundary (positive and negative tests)
6. List four real-world scenarios where roles are the correct choice over users

---

## Inductive discovery

### Observe: a user with permanent keys vs a role with temporary ones

In IAM-02 you created users and gave them access keys. Those keys never expire unless you manually rotate or delete them. Let's see what a role looks like by contrast:

```bash
# List the roles in your account (you likely have some AWS-created ones)
aws iam list-roles --query "Roles[].{Name:RoleName,Created:CreateDate}" --output table
```

Pick any role and inspect it:

```bash
# Look at an existing role (replace with a role name from the list)
aws iam get-role --role-name AWSServiceRoleForSupport --query "Role.{Name:RoleName,Arn:Arn,AssumeRolePolicyDocument:AssumeRolePolicyDocument}"
```

**What do you notice?** The role has an `AssumeRolePolicyDocument` (a trust policy) but no access keys. There's no password, no permanent credential of any kind. The role is an identity that *exists* but cannot authenticate on its own — something else must *assume* it.

### Question

If a role has no password and no access keys, how does anyone (or anything) actually use it? And how do you control *who* is allowed to use it?

### Principle

A role is an identity you **assume on demand**. When you assume a role, AWS Security Token Service (STS) gives you **temporary credentials** — an access key, secret key, and session token that automatically expire. The role's **trust policy** controls who is allowed to assume it, and its **permissions policy** controls what the temporary credentials can do.

---

## Concept

### What is an IAM role?

An IAM role is an AWS identity with permissions, just like a user. The critical difference:

- **A user** has permanent long-lived credentials (password, access keys). The user *is* a person or application.
- **A role** has *no* permanent credentials. It is a set of permissions that another entity temporarily "puts on" — like borrowing a badge to enter a specific room.

Why does this matter? Permanent credentials can leak, be forgotten in code, or sit unused for months. Temporary credentials from a role expire automatically (default: 1 hour), reducing the blast radius of a compromise.

```mermaid
graph LR
    U["IAM User<br/>Permanent keys<br/>AKIA..."] -->|"has"| P1["Permissions Policy"]
    R["IAM Role<br/>No permanent keys"] -->|"has"| P2["Permissions Policy"]
    R -->|"has"| T["Trust Policy<br/>Who can assume?"]
    STS["AWS STS"] -->|"issues temp creds"| TC["Temporary Credentials<br/>AccessKeyId<br/>SecretAccessKey<br/>SessionToken<br/>Expires in 1h"]
    E["Entity<br/>(user, service, account)"] -->|"AssumeRole"| STS
    STS -->|"checks"| T
```

### The two policies on every role

Every role has exactly two types of policy attached to it. Understanding both is essential:

**1. Trust policy (who can assume the role)**

The trust policy is a JSON document that answers: "Who is allowed to become this role?" It uses the `Principal` element to specify the trusted entities. This policy is attached directly to the role as its `AssumeRolePolicyDocument`.

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "arn:aws:iam::123456789012:user/alice"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
```

The `Principal` element is what makes trust policies special — regular permissions policies don't have it. The Principal says *who* is trusted. Common patterns:

- **A specific IAM user:** `"AWS": "arn:aws:iam::123456789012:user/alice"` — only alice can assume this role
- **An entire AWS account:** `"AWS": "arn:aws:iam::999999999999:root"` — any identity in account 999999999999 can assume it (subject to their own permissions)
- **An AWS service:** `"Service": "ec2.amazonaws.com"` — EC2 instances can assume this role
- **A Lambda function's service:** `"Service": "lambda.amazonaws.com"` — Lambda can assume this role
- **An OIDC provider (GitHub, Google):** `"Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"` — for CI/CD without access keys

**2. Permissions policy (what the role can do)**

This is the same kind of policy you saw in IAM-02 — it specifies what Actions on what Resources are Allowed or Denied. You attach it to the role just like you'd attach it to a user or group.

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": "s3:PutObject",
            "Resource": "arn:aws:s3:::my-reports-bucket/*"
        }
    ]
}
```

**Both policies must align for access to work.** The trust policy gates *who can assume* the role. The permissions policy gates *what they can do after assuming it*. If the trust policy doesn't list you as a principal, you can't assume the role — period, regardless of what the permissions policy allows.

```mermaid
graph TD
    A["Alice calls AssumeRole"] --> B{"Trust policy:<br/>Is Alice listed<br/>as Principal?"}
    B -->|"No"| C["Access Denied<br/>Cannot assume role"]
    B -->|"Yes"| D["STS issues<br/>temp credentials"]
    D --> E["Alice uses temp creds<br/>to call S3 PutObject"]
    E --> F{"Permissions policy:<br/>Is s3:PutObject<br/>allowed?"}
    F -->|"No"| G["Access Denied"]
    F -->|"Yes"| H["Upload succeeds"]
```

### AWS STS (Security Token Service)

AWS Security Token Service (STS) is a global web service that produces temporary security credentials. It is the engine behind IAM roles. You don't need to enable it — it's always available in every AWS account.

**What is STS?** Think of it as a credential vending machine. You walk up (call the API), prove you're allowed (trust policy check), and it dispenses a time-limited badge (temporary credentials).

**Why does STS exist?** Because permanent credentials are a liability. STS solves the problem by issuing credentials that self-destruct. No rotation needed. No keys to leak in git. No stale credentials sitting on decommissioned servers.

**When do you interact with STS?** Most of the time, you don't directly. AWS services call STS behind the scenes:
- When an EC2 instance uses its instance profile, the EC2 service calls STS automatically
- When a Lambda function starts, AWS assumes the execution role via STS
- But when *you* (a human or script) need to assume a role, you call `sts:AssumeRole` explicitly

**The AssumeRole API call**

The key STS operation is `AssumeRole`. Here's what happens when you call it:

1. You send a request: "I want to assume role X" (providing the role's ARN)
2. STS checks the role's trust policy: "Is this caller listed as a trusted principal?"
3. If yes, STS returns temporary credentials:
   - **AccessKeyId** — starts with `ASIA` (not `AKIA` like permanent keys — this is how you spot temporary creds)
   - **SecretAccessKey** — the secret part of the key pair
   - **SessionToken** — an additional token required for all API calls made with these credentials
   - **Expiration** — when the credentials stop working (default: 1 hour, configurable up to 12 hours)

```bash
# What an AssumeRole response looks like
{
    "Credentials": {
        "AccessKeyId": "ASIAIOSFODNN7EXAMPLE",
        "SecretAccessKey": "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
        "SessionToken": "FwoGZXIvYXdzEBY...(long string)...",
        "Expiration": "2025-01-15T23:30:00Z"
    },
    "AssumedRoleUser": {
        "AssumedRoleId": "AROA3XFRBF23:my-session",
        "Arn": "arn:aws:sts::123456789012:assumed-role/s3-writer-role/my-session"
    }
}
```

**All three credential components are required.** If you use the AccessKeyId and SecretAccessKey but forget the SessionToken, every API call will fail with `InvalidAccessKeyId`. The SessionToken is *not* optional for temporary credentials.

### When to use roles (not users)

Roles are the modern, secure default. Here are the primary use cases:

**1. EC2 instance profiles** — Your application runs on EC2 and needs to access S3. Instead of hard-coding access keys, you assign a role to the instance via an *instance profile*. The EC2 service automatically fetches and refreshes temporary credentials. Your application code just calls the AWS SDK — no credentials in config files.

**2. Lambda execution roles** — Every Lambda function must have an execution role. When the function is invoked, AWS assumes that role and injects temporary credentials into the function's environment. You never manage keys.

**3. Cross-account access** — Account A owns an S3 bucket. Account B needs to read from it. You create a role in Account A that trusts Account B, and users in Account B assume it. No keys are shared between accounts.

**4. CI/CD (GitHub Actions OIDC)** — GitHub Actions can assume an AWS role using OpenID Connect federation. Your GitHub workflow gets temporary AWS credentials without storing any secrets in GitHub. This is the recommended approach for CI/CD pipelines.

**Rule of thumb:** If the entity needing access is a *service*, *application*, or *external system*, use a role. If it's an interactive human who needs console login, that's the one case for an IAM user — but even then, AWS recommends IAM Identity Center (SSO) which also uses roles under the hood.

---

## Worked example

We'll create an IAM role named `s3-writer-role` that allows `s3:PutObject` on a specific bucket. The trust policy allows your current IAM user to assume it. Then we'll assume the role, get temporary credentials, and test.

### Prerequisites

You need to know your current IAM user ARN:

```bash
# Get your current identity
aws sts get-caller-identity
```

Save the `Arn` value — you'll use it in the trust policy. It looks like:
`arn:aws:iam::123456789012:user/your-username`

Create a test bucket (replace XXXXXX with random characters to ensure uniqueness):

```bash
export BUCKET_NAME="iam03-roles-lab-XXXXXX"
aws s3 mb s3://$BUCKET_NAME
```

### Console path

**Step 1: Create the role**

1. Go to **IAM → Roles → Create role**
2. **Trusted entity type:** Choose **Custom trust policy**
3. Paste this trust policy (replace the ARN with your user ARN from `get-caller-identity`):

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "arn:aws:iam::123456789012:user/your-username"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
```

4. Click **Next**
5. On the **Add permissions** page, click **Create policy** (opens a new tab)
6. Switch to the **JSON** editor and paste:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowPutObjectOnly",
            "Effect": "Allow",
            "Action": "s3:PutObject",
            "Resource": "arn:aws:s3:::iam03-roles-lab-XXXXXX/*"
        }
    ]
}
```

7. Name the policy `s3-writer-policy` → **Create policy**
8. Back in the role creation tab, click the refresh icon, search for `s3-writer-policy`, check it
9. Click **Next** → Role name: `s3-writer-role` → **Create role**

**Step 2: Assume the role (Console)**

1. Click your account name in the top-right → **Switch role**
2. Enter the Account ID and role name `s3-writer-role`
3. You'll see the console banner change — you're now operating as the role

### CLI path

**Step 1: Create the trust policy file**

```bash
# Get your user ARN
MY_ARN=$(aws sts get-caller-identity --query "Arn" --output text)

# Create the trust policy
cat > /tmp/trust-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "$MY_ARN"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF
```

**Step 2: Create the role**

```bash
aws iam create-role \
  --role-name s3-writer-role \
  --assume-role-policy-document file:///tmp/trust-policy.json \
  --description "Allows PutObject to a specific S3 bucket"
```

**Step 3: Create and attach the permissions policy**

```bash
# Create the permissions policy
cat > /tmp/s3-writer-policy.json << EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowPutObjectOnly",
            "Effect": "Allow",
            "Action": "s3:PutObject",
            "Resource": "arn:aws:s3:::$BUCKET_NAME/*"
        }
    ]
}
EOF

# Attach as an inline policy on the role
aws iam put-role-policy \
  --role-name s3-writer-role \
  --policy-name s3-writer-permissions \
  --policy-document file:///tmp/s3-writer-policy.json
```

**Step 4: Assume the role with STS**

```bash
# Get the role ARN
ROLE_ARN=$(aws iam get-role --role-name s3-writer-role --query "Role.Arn" --output text)

# Assume the role — the session name is a label you choose (useful for CloudTrail auditing)
aws sts assume-role \
  --role-arn $ROLE_ARN \
  --role-session-name my-cli-session
```

You'll get back a JSON blob with `Credentials`. Now export them:

```bash
# Parse and export the temporary credentials
CREDS=$(aws sts assume-role \
  --role-arn $ROLE_ARN \
  --role-session-name my-cli-session \
  --output json)

export AWS_ACCESS_KEY_ID=$(echo $CREDS | python3 -c "import sys,json; print(json.load(sys.stdin)['Credentials']['AccessKeyId'])")
export AWS_SECRET_ACCESS_KEY=$(echo $CREDS | python3 -c "import sys,json; print(json.load(sys.stdin)['Credentials']['SecretAccessKey'])")
export AWS_SESSION_TOKEN=$(echo $CREDS | python3 -c "import sys,json; print(json.load(sys.stdin)['Credentials']['SessionToken'])")
```

**Step 5: Verify your new identity**

```bash
# Confirm you're now the role, not your user
aws sts get-caller-identity
# Expected: Arn contains "assumed-role/s3-writer-role/my-cli-session"
```

**Step 6: Positive test — upload should succeed**

```bash
echo "Uploaded via assumed role" > /tmp/role-test.txt
aws s3 cp /tmp/role-test.txt s3://$BUCKET_NAME/role-upload.txt
# Expected: upload: /tmp/role-test.txt to s3://BUCKET/role-upload.txt
```

**Step 7: Negative test — delete should fail**

```bash
aws s3 rm s3://$BUCKET_NAME/role-upload.txt
# Expected: delete failed: ... An error occurred (AccessDenied)
```

The role only allows `s3:PutObject`. Delete (`s3:DeleteObject`) is not in the permissions policy, so it's implicitly denied.

**Step 8: Unset the temporary credentials**

```bash
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

# Confirm you're back to your original identity
aws sts get-caller-identity
```

### SDK path (Python / boto3)

```python
import boto3
import json
from datetime import datetime

# Create an STS client using your default credentials
sts_client = boto3.client("sts")

# Get the role ARN (replace with your actual account ID)
role_arn = "arn:aws:iam::123456789012:role/s3-writer-role"

# Assume the role
response = sts_client.assume_role(
    RoleArn=role_arn,
    RoleSessionName="boto3-session",
    DurationSeconds=900  # 15 minutes (minimum)
)

# Extract the temporary credentials
credentials = response["Credentials"]
print(f"AccessKeyId:     {credentials['AccessKeyId']}")
print(f"Expiration:      {credentials['Expiration']}")
# Note: AccessKeyId starts with ASIA (temporary), not AKIA (permanent)

# Create an S3 client using the temporary credentials
s3_client = boto3.client(
    "s3",
    aws_access_key_id=credentials["AccessKeyId"],
    aws_secret_access_key=credentials["SecretAccessKey"],
    aws_session_token=credentials["SessionToken"],
)

# Positive test: PutObject should succeed
bucket_name = "iam03-roles-lab-XXXXXX"  # replace with your bucket
s3_client.put_object(
    Bucket=bucket_name,
    Key="sdk-upload.txt",
    Body=b"Uploaded via boto3 assumed role"
)
print("PutObject succeeded")

# Negative test: DeleteObject should fail
try:
    s3_client.delete_object(Bucket=bucket_name, Key="sdk-upload.txt")
    print("DeleteObject succeeded — this shouldn't happen!")
except s3_client.exceptions.ClientError as e:
    if e.response["Error"]["Code"] == "AccessDenied":
        print("DeleteObject denied as expected")
    else:
        raise
```

---

## Hands-on lab

### Instructions

1. Run `aws sts get-caller-identity` and note your user ARN
2. Create a test bucket `iam03-roles-lab-XXXXXX` (use unique random characters)
3. Create the role `s3-writer-role` with a trust policy that allows *your* user to assume it
4. Attach a permissions policy that allows only `s3:PutObject` on your test bucket
5. Assume the role using `aws sts assume-role` and export the three credential environment variables
6. Run `aws sts get-caller-identity` to confirm you are now the role
7. **Positive test:** Upload a file to the bucket — confirm it succeeds
8. **Negative test:** Try to delete the file — confirm `AccessDenied`
9. **Negative test:** Try to list the bucket contents (`aws s3 ls s3://BUCKET/`) — confirm `AccessDenied` (the role doesn't allow `s3:ListBucket` either)
10. Unset the credential environment variables and confirm you're back to your original identity
11. **Bonus: Expiration test** — Assume the role with `--duration-seconds 900` (15 minutes, the minimum). Export the creds, run a successful upload, then wait for expiration and try again. You'll see `ExpiredToken`.

### Success criteria

- [ ] `s3-writer-role` exists with the correct trust policy pointing to your user ARN
- [ ] The role's permissions policy allows *only* `s3:PutObject` on your bucket
- [ ] `aws sts get-caller-identity` shows the assumed role ARN after assuming
- [ ] Positive test: file upload to S3 succeeds with temporary credentials
- [ ] Negative test: `s3:DeleteObject` returns `AccessDenied`
- [ ] Negative test: `s3:ListBucket` returns `AccessDenied`
- [ ] After unsetting env vars, `get-caller-identity` shows your original user

---

## Common pitfalls

1. **Forgetting the SessionToken.** Temporary credentials have three parts, not two. If you export `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` but forget `AWS_SESSION_TOKEN`, every call fails with `InvalidAccessKeyId`. This is the #1 mistake when first using STS.

2. **Trust policy vs permissions policy confusion.** The trust policy controls *who can assume* the role. The permissions policy controls *what they can do after*. Editing the wrong one leads to mysterious access denied errors.

3. **Not unsetting environment variables.** After you're done with temporary credentials, `unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN`. If you leave them set, they override your default profile and you'll be confused about why your "normal" permissions don't work — or worse, why they expired.

4. **Using `AKIA` vs `ASIA` keys interchangeably.** Permanent access keys start with `AKIA` and don't need a session token. Temporary credentials start with `ASIA` and *require* a session token. If you see `ASIA`, you must include `SessionToken` in every API call.

5. **Role chaining limits.** When a role assumes another role (role chaining), the maximum session duration is capped at 1 hour regardless of the role's `MaxSessionDuration` setting. This catches people off guard in complex cross-account setups.

---

> **Best part:** Roles eliminate long-lived credentials entirely. EC2 instances, Lambda functions, and CI/CD pipelines never need access keys stored anywhere. The credentials rotate automatically, expire on their own, and are never written to disk in your source code.

> ⚠️ **Caveat:** Anyone listed in the trust policy's `Principal` can assume the role — the trust policy is effectively a door, and the Principal is the key list. Review trust policies carefully, especially when they trust an entire account (`"AWS": "arn:aws:iam::ACCOUNT:root"`), because *any* identity in that account can assume the role (if their own policies allow `sts:AssumeRole`).

---

## Knowledge check

1. **What are the two policies attached to every IAM role, and what does each control?**

2. **You run `aws sts assume-role` and get back credentials starting with `ASIA`. You export `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` but your S3 commands fail with `InvalidAccessKeyId`. What did you forget?**

3. **Your company has two AWS accounts: Dev (111111111111) and Prod (222222222222). A developer in Dev needs to read S3 logs in Prod. Describe the role-based approach you'd use.** (Judgement question.)

4. **Why are temporary credentials more secure than permanent access keys, even if both grant the same permissions?**

5. **An EC2 instance has an instance profile with a role that allows `s3:GetObject`. A developer also hard-codes `AKIA` access keys with `s3:*` into the application config. Which credentials does the SDK use by default?**

<details>
<summary>Answer key</summary>

1. **Trust policy** — controls *who* (which principals) can assume the role. Uses the `Principal` element. **Permissions policy** — controls *what* the role can do once assumed. Specifies allowed/denied Actions on Resources. Both must align: the caller must be trusted *and* the action must be permitted.

2. You forgot to export `AWS_SESSION_TOKEN`. Temporary credentials (`ASIA` keys) require all three components: AccessKeyId, SecretAccessKey, *and* SessionToken. Without the session token, AWS can't validate the temporary credentials.

3. **In Prod (222222222222):** Create a role (e.g. `dev-log-reader`) with a permissions policy allowing `s3:GetObject` on the log bucket. Set the trust policy's Principal to `"AWS": "arn:aws:iam::111111111111:root"` (or a specific user/role ARN in Dev). **In Dev (111111111111):** Give the developer's user/role permission to call `sts:AssumeRole` on the Prod role ARN. The developer runs `aws sts assume-role --role-arn arn:aws:iam::222222222222:role/dev-log-reader` and uses the temporary credentials.

4. Temporary credentials **expire automatically** (default 1 hour). If they leak, the window of exposure is limited. Permanent access keys never expire — a leaked key grants access until someone discovers and deletes it, which could be days, weeks, or never. Temporary credentials also can't be used to create other long-lived credentials, limiting lateral movement.

5. The SDK's default credential provider chain checks **environment variables first**, then **config files**, and then the **instance profile (role)** last. So the hard-coded `AKIA` keys in the config would take precedence, and the role would be ignored. This is a common anti-pattern — remove the hard-coded keys and let the SDK find the instance profile credentials automatically.

</details>

---

## Cleanup

```bash
# Remove the inline policy from the role
aws iam delete-role-policy \
  --role-name s3-writer-role \
  --policy-name s3-writer-permissions

# Delete the role
aws iam delete-role --role-name s3-writer-role

# Delete the test bucket and its contents
aws s3 rb s3://$BUCKET_NAME --force

# Unset any leftover temporary credential environment variables
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

# Clean up temporary files
rm -f /tmp/trust-policy.json /tmp/s3-writer-policy.json /tmp/role-test.txt

# Verify: role should be gone
aws iam get-role --role-name s3-writer-role 2>&1
# Expected: "NoSuchEntity" error

# Verify: bucket should be gone
aws s3 ls s3://$BUCKET_NAME 2>&1
# Expected: "NoSuchBucket" error

# Verify: you're back to your original identity
aws sts get-caller-identity
```

---

## Going deeper

- [IAM roles](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles.html) — Official guide to roles, trust policies, and instance profiles
- [AWS STS API reference — AssumeRole](https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRole.html) — Full parameter reference for the AssumeRole API
- [Using IAM roles for EC2 instances](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html) — How instance profiles work behind the scenes
- [Configuring OpenID Connect in AWS for GitHub Actions](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services) — Eliminate GitHub Actions secrets with OIDC federation
- **Try this next:** IAM-04 covers least privilege — how to scope role permissions down to the minimum required, using condition keys and resource-level policies.
