---
tier: iam-foundations
lesson_id: "IAM-06"
title: "MFA, Key Rotation & Security Best Practices"
competencies: [2]
prerequisites: ["IAM-04"]
est_minutes: 60
aws_services_touched: [iam, s3, sts]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-06 — MFA, Key Rotation & Security Best Practices

## Scenario hook

It's Friday afternoon. Your security team runs a credential audit and finds three problems: the root account has no MFA, two developers have access keys that haven't been rotated in 14 months, and a test user still has an active access key even though the person left six months ago. Any one of these is a breach waiting to happen. This lesson teaches you the security controls that prevent these scenarios — and how to enforce them with policies rather than trust.

## Learning objectives

By the end of this lesson you can:

1. Explain what MFA is, how it works (something you know + something you have), and why it matters
2. Enable MFA on an IAM user using a virtual authenticator app
3. Write an IAM policy that requires MFA for sensitive operations (using `aws:MultiFactorAuthPresent`)
4. Describe the access key lifecycle and safely rotate keys without downtime
5. Generate and interpret an IAM credential report to find security gaps
6. Configure an IAM account password policy with complexity and rotation requirements

---

## Inductive discovery

### Observe: how easy is it to use a stolen access key?

Imagine an access key leaks — maybe it was committed to a public GitHub repo. Let's see what an attacker could do:

```bash
# Suppose an attacker finds these credentials:
# AccessKeyId:     AKIAIOSFODNN7EXAMPLE
# SecretAccessKey: wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY

# They configure a profile:
aws configure set aws_access_key_id AKIAIOSFODNN7EXAMPLE --profile stolen
aws configure set aws_secret_access_key wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY --profile stolen
aws configure set region us-east-1 --profile stolen

# Now they ARE that user:
aws sts get-caller-identity --profile stolen
aws s3 ls --profile stolen
aws s3 rm s3://critical-bucket/important-file.txt --profile stolen
```

There's no second check. No "are you really this person?" prompt. If the key is valid, the attacker has full access to everything that user's policies allow — including deleting data.

### Question

How do you add a second layer of verification so that even if credentials leak, an attacker can't perform destructive operations? And how do you detect stale or unused credentials before they become a problem?

### Principle

You solve these problems with three complementary controls:

1. **MFA (Multi-Factor Authentication)** — requires a time-based code from a physical device or app in addition to credentials. Even with stolen keys, the attacker can't provide the MFA code.
2. **Key rotation** — regularly replacing access keys limits the window during which a leaked key is usable.
3. **Credential hygiene** — auditing who has access, which keys are active, and which credentials are unused.

---

## Concept

### What is MFA?

**Multi-Factor Authentication (MFA)** requires two different types of proof to verify your identity:

1. **Something you know** — your password or access key (the credential itself)
2. **Something you have** — a physical device or app that generates time-based one-time passwords (TOTP)

Without MFA, authentication depends on a single factor: the credential. If it leaks, your account is compromised. With MFA, an attacker needs *both* the credential *and* physical access to your device — dramatically raising the bar.

```mermaid
flowchart LR
    subgraph "Single-Factor (Risky)"
        A1["🔑 Password/Key"] --> B1["✅ Access Granted"]
    end
    subgraph "Multi-Factor (Secure)"
        A2["🔑 Password/Key"] --> C["🔐 MFA Check"]
        D["📱 TOTP Code"] --> C
        C --> B2["✅ Access Granted"]
    end
```

### How TOTP works

When you enable MFA, AWS and your authenticator app share a secret seed. Both sides use this seed plus the current time to independently compute a 6-digit code that changes every 30 seconds. When you enter the code, AWS compares it to its own calculation. If they match, the MFA check passes.

You never transmit the seed after initial setup — only the 6-digit codes. This is why losing your authenticator app is a problem: you've lost the shared secret, not just a password you can reset.

### MFA device types

AWS supports several MFA device types:

- **Virtual MFA device** — An authenticator app on your phone (Google Authenticator, Authy, Microsoft Authenticator, 1Password). Free, most common, what we'll use in this lesson.
- **Hardware TOTP token** — A physical key fob (e.g. Gemalto). Displays a code on a small screen. Used for high-security environments.
- **FIDO2 security key** — A physical USB/NFC key (e.g. YubiKey). Uses public key cryptography instead of TOTP. Most phishing-resistant option.
- **Passkeys** — FIDO2-based credentials stored on your device. Newest option, supported by AWS.

### MFA for root — this is non-negotiable

The root user has unrestricted access to your entire AWS account. It can:
- Close the account
- Change the billing settings
- Delete all CloudTrail logs (hiding an attacker's tracks)
- Do anything that no IAM policy can prevent

If root credentials are compromised without MFA, the attacker has *absolute* control. **Enabling MFA on root is the single most important security action you can take.** AWS lists it as their #1 security recommendation.

### MFA-protected API operations

MFA isn't just for Console login. You can write IAM policies that require MFA for specific API operations. This is done using the `aws:MultiFactorAuthPresent` condition key:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowS3ReadWithoutMFA",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:ListBucket"
            ],
            "Resource": "*"
        },
        {
            "Sid": "AllowS3DeleteOnlyWithMFA",
            "Effect": "Allow",
            "Action": [
                "s3:DeleteObject",
                "s3:DeleteBucket"
            ],
            "Resource": "*",
            "Condition": {
                "Bool": {
                    "aws:MultiFactorAuthPresent": "true"
                }
            }
        }
    ]
}
```

This policy allows anyone to *read* from S3, but they can only *delete* if their session includes MFA authentication. Even if an attacker steals the user's access keys, they can't delete objects because they can't satisfy the MFA condition.

**How MFA gets into API calls:**

For Console users, MFA is checked at login — the session is MFA-authenticated for its duration.

For CLI/SDK users with long-term access keys, MFA requires an extra step: you call `aws sts get-session-token` with your MFA device serial and a code, which returns temporary credentials that carry the MFA flag:

```bash
# Get MFA-authenticated temporary credentials
aws sts get-session-token \
  --serial-number arn:aws:iam::123456789012:mfa/my-user \
  --token-code 123456

# Response includes temporary credentials with MFA flag
# {
#     "Credentials": {
#         "AccessKeyId": "ASIAEXAMPLE...",
#         "SecretAccessKey": "...",
#         "SessionToken": "...",
#         "Expiration": "2026-06-07T09:42:56Z"
#     }
# }
```

### Access key lifecycle

Access keys go through a predictable lifecycle. Understanding this lets you manage them safely:

```mermaid
flowchart LR
    A["🆕 Create"] --> B["✅ Active Use"]
    B --> C["🔄 Rotate:<br/>Create new key"]
    C --> D["⏸️ Deactivate<br/>old key"]
    D --> E["🧪 Test:<br/>verify new key works"]
    E --> F["🗑️ Delete<br/>old key"]
```

**Step-by-step safe rotation:**

1. **Create a second key** — IAM allows up to 2 keys per user simultaneously. Create a new one while the old one is still active.
2. **Update all applications** to use the new key.
3. **Deactivate the old key** — don't delete yet. If something breaks, you can reactivate it.
4. **Wait and monitor** — give it a few days to catch any application you missed.
5. **Delete the old key** — once you're confident nothing depends on it.

**When to rotate:**

- AWS doesn't enforce automatic key rotation for IAM users (unlike root). It's your responsibility.
- Best practice: rotate every 90 days, or immediately if you suspect compromise.
- Better practice: use IAM roles with temporary credentials instead of long-lived access keys entirely.

### Credential reports

A **credential report** is a CSV file that AWS generates on demand. It contains one row per IAM entity (root, each user) with columns showing:

- Whether the user has a password, when it was last used, and when it was last changed
- Whether the user has access keys, when they were last rotated, and when they were last used
- Whether MFA is enabled
- Whether the user has active signing certificates

This report is your primary tool for finding:
- Users with no MFA enabled
- Access keys that haven't been rotated in months
- Credentials that have never been used (orphaned accounts)
- Users who haven't logged in recently (candidates for removal)

### IAM password policies

An **IAM account password policy** applies to all IAM users in the account. It controls:

- **Minimum length** — how many characters (default: 8, recommended: 14+)
- **Character requirements** — uppercase, lowercase, numbers, symbols
- **Expiration** — how often users must change their password (e.g. every 90 days)
- **Reuse prevention** — how many previous passwords are remembered (e.g. remember last 24)
- **Allow self-change** — whether users can change their own passwords

Password policies don't apply to root (root manages its own password) or to access keys (which aren't passwords).

### IAM security best practices checklist

AWS maintains an official list of security best practices. Here are the most important ones:

1. **Enable MFA on root** — #1 priority, non-negotiable
2. **Don't use root for daily work** — create IAM users or use Identity Center
3. **Enable MFA on all human users** — not just root
4. **Use roles for applications** — never embed access keys in code
5. **Grant least privilege** — start with zero permissions, add only what's needed (IAM-04)
6. **Rotate credentials regularly** — both passwords and access keys
7. **Remove unused credentials** — use credential reports to find them
8. **Use policy conditions** — restrict by IP, MFA, time, etc.
9. **Monitor with CloudTrail** — log all API calls
10. **Use a strong password policy** — enforce complexity and rotation

### Service Control Policies (SCPs) — org-level guardrails

If your account is part of an **AWS Organization**, the management account can apply **Service Control Policies (SCPs)** that set maximum permissions for all accounts in the organization or specific organizational units (OUs).

SCPs don't grant permissions — they set *boundaries*. Even if an IAM policy in a member account says `Allow`, the SCP can override it with `Deny`. Think of SCPs as guardrails: they prevent anyone in a member account, including administrators, from exceeding certain limits.

For example, an SCP could prevent any account in the organization from disabling CloudTrail, regardless of IAM policies within those accounts. SCPs are beyond the scope of this hands-on lesson, but you should know they exist as the highest-level access control in AWS.

---

## Worked example

### Console path: enabling MFA on an IAM user

**Step 1: Open your user's security credentials**
1. Go to **IAM → Users → s3-tutorial-admin** (or your admin user)
2. Click the **Security credentials** tab
3. Under **Multi-factor authentication (MFA)**, click **Assign MFA device**

**Step 2: Choose the MFA device type**
1. Give the device a name (e.g. `my-phone`)
2. Select **Authenticator app** → **Next**

**Step 3: Set up the authenticator app**
1. AWS shows a QR code. Open your authenticator app (Google Authenticator, Authy, etc.)
2. Scan the QR code — this shares the TOTP secret seed with your app
3. Your app starts generating 6-digit codes that change every 30 seconds
4. Enter **two consecutive codes** from your app (wait for the second one to appear)
5. Click **Add MFA** — done

> ⚠️ **Caveat:** "Two consecutive codes" means two *different* codes — enter the first, wait ~30 seconds for it to change, then enter the second. This proves your device is correctly synchronised with AWS.

### Console path: enabling MFA on root

1. Sign in as root (use the root email and password)
2. Click your account name (top-right) → **Security credentials**
3. Under **Multi-factor authentication (MFA)** → **Assign MFA device**
4. Follow the same QR code + two-code process as above
5. **Store backup codes** if offered — without these, losing your MFA device means losing root access

### CLI path: enabling virtual MFA for an IAM user

```bash
# Step 1: Create the virtual MFA device — this outputs the QR seed as a Base32 string
aws iam create-virtual-mfa-device \
  --virtual-mfa-device-name mfa-tutorial-admin \
  --outfile /tmp/mfa-qr.png \
  --bootstrap-method QRCodePNG

# Step 2: Scan /tmp/mfa-qr.png with your authenticator app
# (Open the PNG file and scan the QR code)

# Step 3: Enable MFA by providing two consecutive TOTP codes from your app
aws iam enable-mfa-device \
  --user-name s3-tutorial-admin \
  --serial-number arn:aws:iam::123456789012:mfa/mfa-tutorial-admin \
  --authentication-code1 123456 \
  --authentication-code2 789012

# Step 4: Verify MFA is enabled
aws iam list-mfa-devices --user-name s3-tutorial-admin
```

### CLI path: getting MFA-authenticated session credentials

```bash
# Your regular access keys don't carry the MFA flag.
# To satisfy MFA conditions, get temporary credentials:
aws sts get-session-token \
  --serial-number arn:aws:iam::123456789012:mfa/mfa-tutorial-admin \
  --token-code 123456 \
  --duration-seconds 3600

# Use the output to set up an MFA-authenticated profile:
aws configure set aws_access_key_id ASIAEXAMPLE --profile mfa-session
aws configure set aws_secret_access_key SECRETEXAMPLE --profile mfa-session
aws configure set aws_session_token TOKENEXAMPLE --profile mfa-session
aws configure set region us-east-1 --profile mfa-session
```

### CLI path: generating a credential report

```bash
# Step 1: Request the report (AWS generates it asynchronously)
aws iam generate-credential-report

# Step 2: Wait a few seconds, then download it
# The output is Base64-encoded CSV
aws iam get-credential-report --query 'Content' --output text | base64 --decode > /tmp/credential-report.csv

# Step 3: Inspect it
# Look at the column headers first:
head -1 /tmp/credential-report.csv | tr ',' '\n' | cat -n

# Check who has MFA enabled:
awk -F',' 'NR>1 {print $1, $8}' /tmp/credential-report.csv
# Column 1 = user, Column 8 = mfa_active

# Check for old access keys (columns vary — look for access_key_1_last_rotated):
cat /tmp/credential-report.csv | column -t -s','
```

### CLI path: setting a password policy

```bash
# Set a strong password policy for the account
aws iam update-account-password-policy \
  --minimum-password-length 14 \
  --require-symbols \
  --require-numbers \
  --require-uppercase-characters \
  --require-lowercase-characters \
  --max-password-age 90 \
  --password-reuse-prevention 24 \
  --allow-users-to-change-password

# Verify the policy
aws iam get-account-password-policy
```

### CLI path: access key rotation

```bash
# Step 1: Create a new (second) access key
aws iam create-access-key --user-name s3-tutorial-admin
# Save the new AccessKeyId and SecretAccessKey

# Step 2: Update your CLI configuration to use the new key
aws configure set aws_access_key_id AKIANEWKEY --profile default
aws configure set aws_secret_access_key NEWSECRETKEY --profile default

# Step 3: Verify the new key works
aws sts get-caller-identity

# Step 4: Deactivate (not delete) the old key
aws iam update-access-key \
  --user-name s3-tutorial-admin \
  --access-key-id AKIAOLDKEY \
  --status Inactive

# Step 5: After testing, delete the old key
aws iam delete-access-key \
  --user-name s3-tutorial-admin \
  --access-key-id AKIAOLDKEY
```

### SDK (boto3): generating and parsing a credential report

```python
import boto3
import csv
import base64
import io
import time

iam = boto3.client('iam')

# Generate the report
iam.generate_credential_report()
time.sleep(5)  # Wait for generation

# Download and decode
response = iam.get_credential_report()
csv_content = response['Content'].decode('utf-8')

# Parse and check for security issues
reader = csv.DictReader(io.StringIO(csv_content))
for row in reader:
    issues = []
    if row['mfa_active'] == 'false' and row['user'] != '<root_account>':
        issues.append('NO MFA')
    if row['access_key_1_active'] == 'true' and row['access_key_1_last_used_date'] == 'N/A':
        issues.append('Key 1 never used (orphaned?)')
    if row['password_enabled'] == 'true' and row['password_last_used'] == 'N/A':
        issues.append('Password never used (orphaned?)')

    if issues:
        print(f"⚠️  {row['user']}: {', '.join(issues)}")
    else:
        print(f"✅ {row['user']}: OK")
```

---

## Hands-on lab

### Prerequisites

- Your `s3-tutorial-admin` user from the setup lesson
- An authenticator app installed on your phone (Google Authenticator, Authy, Microsoft Authenticator, or similar)
- A test S3 bucket (create one: `aws s3 mb s3://mfa-lab-XXXXXX` — replace XXXXXX with random characters)

### Part 1: Enable MFA on your tutorial admin user

1. Go to **IAM → Users → s3-tutorial-admin → Security credentials**
2. Under **Multi-factor authentication (MFA)**, click **Assign MFA device**
3. Name it `my-phone`, select **Authenticator app**, click **Next**
4. Scan the QR code with your authenticator app
5. Enter two consecutive TOTP codes → **Add MFA**
6. Verify with CLI:

```bash
aws iam list-mfa-devices --user-name s3-tutorial-admin
```

### Part 2: Create an MFA-gated S3 delete policy

Create a customer-managed policy that allows S3 read always, but requires MFA for delete operations:

```bash
cat > /tmp/mfa-s3-policy.json << 'EOF'
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowS3ReadAlways",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:ListBucket",
                "s3:ListAllMyBuckets"
            ],
            "Resource": "*"
        },
        {
            "Sid": "AllowS3DeleteOnlyWithMFA",
            "Effect": "Allow",
            "Action": [
                "s3:DeleteObject"
            ],
            "Resource": "*",
            "Condition": {
                "Bool": {
                    "aws:MultiFactorAuthPresent": "true"
                }
            }
        }
    ]
}
EOF

aws iam create-policy \
  --policy-name S3ReadAndMFADelete \
  --policy-document file:///tmp/mfa-s3-policy.json
```

Save the policy ARN from the output — you'll need it in the next step.

### Part 3: Create a test user and attach the policy

```bash
# Create test user
aws iam create-user --user-name mfa-test-user

# Attach the MFA-gated policy
aws iam attach-user-policy \
  --user-name mfa-test-user \
  --policy-arn arn:aws:iam::123456789012:policy/S3ReadAndMFADelete

# Create access keys
aws iam create-access-key --user-name mfa-test-user

# Configure a profile for this user
aws configure set aws_access_key_id AKIA... --profile mfa-test
aws configure set aws_secret_access_key wJal... --profile mfa-test
aws configure set region us-east-1 --profile mfa-test
```

### Part 4: Positive test — S3 read works without MFA

```bash
# Upload a test object with your admin user
echo "important data" > /tmp/mfa-test-file.txt
aws s3 cp /tmp/mfa-test-file.txt s3://mfa-lab-XXXXXX/data.txt

# Read as the test user — should SUCCEED (no MFA required for read)
aws s3 ls --profile mfa-test
aws s3 ls s3://mfa-lab-XXXXXX/ --profile mfa-test
aws s3 cp s3://mfa-lab-XXXXXX/data.txt /tmp/mfa-read-test.txt --profile mfa-test
cat /tmp/mfa-read-test.txt
# Expected: "important data"
```

### Part 5: Negative test — S3 delete fails without MFA

```bash
# Try to delete as the test user WITHOUT MFA — should FAIL
aws s3 rm s3://mfa-lab-XXXXXX/data.txt --profile mfa-test
# Expected: "delete failed: ... An error occurred (AccessDenied)"
```

**Why it fails:** The `mfa-test-user` has long-term access keys. These keys do *not* carry the MFA flag. The `AllowS3DeleteOnlyWithMFA` statement requires `aws:MultiFactorAuthPresent` to be `true`, which it isn't — so the delete action has no matching Allow, and IAM's default-deny takes effect.

> ✅ **Best part:** This policy pattern — "allow reads always, require MFA for destructive actions" — is exactly how production environments protect critical data. You're learning the real-world approach, not a toy example.

### Part 6: Generate and inspect a credential report

**Console path:**
1. Go to **IAM → Credential report** (in the left sidebar under **Access reports**)
2. Click **Download credential report**
3. Open the CSV and check:
   - Is MFA enabled for every user? (column: `mfa_active`)
   - Are there any unused access keys? (column: `access_key_1_last_used_date`)
   - When were access keys last rotated? (column: `access_key_1_last_rotated`)

**CLI path:**
```bash
# Generate and download
aws iam generate-credential-report
sleep 5
aws iam get-credential-report --query 'Content' --output text | base64 --decode > /tmp/credential-report.csv

# Quick security scan:
echo "=== Users without MFA ==="
awk -F',' 'NR>1 && $8=="false" {print $1}' /tmp/credential-report.csv

echo ""
echo "=== Users with active access keys ==="
awk -F',' 'NR>1 && $9=="true" {print $1, "Key1 last rotated:", $10}' /tmp/credential-report.csv

echo ""
echo "=== Full report ==="
cat /tmp/credential-report.csv | column -t -s','
```

### Part 7: Review the IAM security recommendations

1. Go to **IAM → Dashboard**
2. Look at the **Security recommendations** section
3. AWS shows you actionable items:
   - Root MFA status
   - Users without MFA
   - Unused credentials
   - Password policy strength
   - Access keys age

Note any items flagged as needing attention. These are the same issues the credential report surfaces, but in a more visual format.

### Success criteria

- [ ] MFA is enabled on `s3-tutorial-admin` (verified with `list-mfa-devices`)
- [ ] `S3ReadAndMFADelete` customer-managed policy exists with the MFA condition
- [ ] `mfa-test-user` can list and read S3 objects without MFA (positive test)
- [ ] `mfa-test-user` gets `AccessDenied` on `s3:DeleteObject` without MFA (negative test)
- [ ] You can generate a credential report and identify users without MFA
- [ ] You've reviewed the IAM security recommendations dashboard

---

## Common pitfalls

1. **Not enabling MFA on root.** Root with no MFA is the most dangerous configuration in AWS. If root credentials leak (from an old email, a compromised machine, a phishing attack), the attacker has total control. This is not theoretical — it happens regularly. Enable root MFA *today*.

2. **Confusing `aws:MultiFactorAuthPresent` with `aws:MultiFactorAuthAge`.** `MultiFactorAuthPresent` is a boolean — was MFA used at all? `MultiFactorAuthAge` is how many seconds ago MFA was authenticated. Use `Present` for simple gates; use `Age` if you need to require *recent* MFA (e.g. within the last hour).

3. **Expecting MFA conditions to work with long-term access keys directly.** Long-term access keys (AKIA...) don't carry MFA context. You must call `sts get-session-token` with MFA to get temporary credentials (ASIA...) that have the MFA flag. This is a common source of confusion when testing.

4. **Deleting the old key before testing the new one.** During rotation, always deactivate first, test, *then* delete. If you delete the old key and the new one doesn't work (misconfigured app, wrong profile), you're locked out.

5. **Ignoring credential reports.** Running a credential report monthly takes 2 minutes and can prevent breaches. Orphaned access keys from former team members are one of the most common attack vectors.

6. **Setting password policies without allowing self-change.** If you enforce password expiration but don't allow users to change their own passwords (`--no-allow-users-to-change-password`), users are locked out when their password expires. Always include `--allow-users-to-change-password`.

---

> ✅ **Best part:** MFA conditions in policies give you *surgical* security control. You can allow everyday read access for convenience while requiring MFA only for destructive operations — the security/usability balance that actually works in production.

> ⚠️ **Caveat:** MFA policies only protect against *credential theft*. They don't protect against a compromised machine where the attacker has access to both the keys *and* the authenticator app. Defense in depth — combining MFA with IP restrictions, short-lived credentials, and monitoring — is the real answer.

---

## Knowledge check

1. **What two factors does MFA combine, and why is one factor alone insufficient?**

2. **A developer has MFA enabled on their IAM user. They run `aws s3 rm s3://bucket/file.txt` from their terminal and get AccessDenied, even though their policy allows `s3:DeleteObject` with an MFA condition. What's wrong, and how do they fix it?**

3. **Your team has 10 IAM users. You've been asked to ensure that all delete operations on S3 require MFA. Should you add the MFA condition to each user's policy individually, or is there a better approach?** (Judgement question.)

4. **You're rotating an access key. You've created the new key and updated your application. Should you delete the old key immediately? Why or why not?**

5. **A credential report shows a user with `mfa_active=false`, `access_key_1_active=true`, and `access_key_1_last_used_date=N/A`. What actions should you take?**

<details>
<summary>Answer key</summary>

1. MFA combines **something you know** (password or access key) and **something you have** (authenticator device). One factor alone is insufficient because if it's compromised (key leaked, password phished), the attacker has full access. With two factors, the attacker needs to compromise *both* independently — which is dramatically harder.

2. The developer is using **long-term access keys** (AKIA...), which don't carry the MFA flag. They need to call `aws sts get-session-token --serial-number <mfa-arn> --token-code <code>` to get temporary credentials that include MFA context, then use those credentials for the delete operation. The MFA condition key `aws:MultiFactorAuthPresent` is only `true` for sessions authenticated with MFA.

3. **Use a group.** Create a group (e.g. `s3-mfa-delete-users`), attach the MFA-conditioned policy to the group, and add all 10 users. This is more maintainable — when the 11th user joins, you add them to the group instead of modifying policies. You could also use a customer-managed policy attached to a role, depending on your access pattern.

4. **No, don't delete immediately.** Deactivate the old key first and wait several days. This gives you a safety net: if you missed an application still using the old key, it will fail and you can reactivate the old key while you fix it. If you delete immediately and something breaks, you can't recover the old key.

5. Three actions: (a) **Investigate why MFA is not enabled** — is this a human user or a service account? If human, enforce MFA. (b) **Investigate the unused access key** — `last_used_date=N/A` means it was created but never used. This is likely an orphaned credential — deactivate it. (c) **Check if this user is still needed** — an unused key plus no MFA suggests an abandoned account. Confirm with the team and consider deleting the user entirely.

</details>

---

## Cleanup

```bash
# --- Remove MFA from test user ---
# (mfa-test-user likely has no MFA device, but check)
aws iam list-mfa-devices --user-name mfa-test-user

# --- Remove the test user ---
# Delete access keys
aws iam list-access-keys --user-name mfa-test-user
aws iam delete-access-key --user-name mfa-test-user --access-key-id AKIA...

# Detach the policy
aws iam detach-user-policy \
  --user-name mfa-test-user \
  --policy-arn arn:aws:iam::123456789012:policy/S3ReadAndMFADelete

# Delete the user
aws iam delete-user --user-name mfa-test-user

# --- Delete the customer-managed policy ---
aws iam delete-policy \
  --policy-arn arn:aws:iam::123456789012:policy/S3ReadAndMFADelete

# --- Delete the test bucket ---
aws s3 rb s3://mfa-lab-XXXXXX --force

# --- Remove the MFA device from your admin user (optional — you may want to keep it) ---
# If you want to remove it:
aws iam deactivate-mfa-device \
  --user-name s3-tutorial-admin \
  --serial-number arn:aws:iam::123456789012:mfa/mfa-tutorial-admin
aws iam delete-virtual-mfa-device \
  --serial-number arn:aws:iam::123456789012:mfa/mfa-tutorial-admin

# --- Remove the CLI profile for the test user ---
aws configure set aws_access_key_id "" --profile mfa-test
aws configure set aws_secret_access_key "" --profile mfa-test
aws configure set aws_access_key_id "" --profile mfa-session
aws configure set aws_secret_access_key "" --profile mfa-session
aws configure set aws_session_token "" --profile mfa-session

# --- Revert password policy (optional — set to your preferred values) ---
aws iam delete-account-password-policy

# --- Verify cleanup ---
aws iam get-user --user-name mfa-test-user 2>&1 | grep -q "NoSuchEntity" && echo "✅ mfa-test-user deleted"
aws iam get-policy --policy-arn arn:aws:iam::123456789012:policy/S3ReadAndMFADelete 2>&1 | grep -q "NoSuchEntity" && echo "✅ Policy deleted"
aws s3 ls s3://mfa-lab-XXXXXX 2>&1 | grep -q "NoSuchBucket" && echo "✅ Bucket deleted"
echo "Cleanup complete."
```

---

## Going deeper

- [Using multi-factor authentication (MFA) in AWS](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_mfa.html) — Official MFA guide covering all device types
- [IAM: Allows MFA-authenticated IAM users to manage their own credentials](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_examples_iam_mfa-selfmanage.html) — Policy example for self-service MFA
- [Getting credential reports for your AWS account](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_getting-report.html) — Credential report columns and usage
- [Security best practices in IAM](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html) — AWS's own checklist
- **Try this next:** IAM-07 introduces AWS IAM Identity Center (SSO) — the modern way to manage human access across multiple AWS accounts, replacing per-account IAM users entirely.
