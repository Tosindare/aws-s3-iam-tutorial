---
tier: iam-foundations
lesson_id: "IAM-07"
title: "IAM Identity Center (SSO)"
competencies: [2]
prerequisites: ["IAM-06"]
est_minutes: 45
aws_services_touched: [iam-identity-center, s3, organizations]
est_cost_usd: 0.00
cleanup_required: true
localstack_compatible: false
---

# IAM-07 — IAM Identity Center (SSO)

## Scenario hook

Your company has grown from three developers sharing one AWS account to forty engineers across four AWS accounts (dev, staging, prod, shared-services). Each person has their own IAM user in each account — some have two or three sets of access keys. Onboarding a new hire means creating users in four places. Someone leaves and their keys in the prod account go undiscovered for months.

Your security team tells you: "Stop creating IAM users for humans. Use IAM Identity Center."

This lesson teaches you what IAM Identity Center is, why it replaced IAM users for human access, and how it connects to S3 — including a preview of S3 Access Grants, where corporate identities flow all the way down to object-level permissions.

## Learning objectives

By the end of this lesson you can:

1. Explain what IAM Identity Center is and why it replaced AWS SSO
2. Distinguish when to use IAM Identity Center (humans) vs IAM roles (services)
3. Describe the three core concepts: identity source, permission sets, and the AWS access portal
4. Explain how federation with external IdPs (Okta, Microsoft Entra ID, Google Workspace) works using SAML and SCIM
5. Walk through creating a permission set that grants S3 read access across multiple accounts
6. Describe how S3 Access Grants and Trusted Identity Propagation extend Identity Center to object-level S3 access

---

## Inductive discovery

### Observe: the IAM user sprawl problem

Imagine you manage four AWS accounts. Let's see what the IAM user situation looks like:

```bash
# Check how many IAM users exist in your current account
aws iam list-users --query "Users[].UserName" --output table

# Check how many access keys exist (each is a credential to manage)
aws iam list-users --query "Users[].UserName" --output text | \
  xargs -I {} aws iam list-access-keys --user-name {} \
  --query "AccessKeyMetadata[].{User:UserName,KeyId:AccessKeyId,Status:Status,Created:CreateDate}" \
  --output table
```

In a real multi-account organisation, you'd run these commands in every account. Each IAM user needs:
- A unique username and password per account
- Access keys per account (often multiple sets)
- Individual policy attachments or group memberships per account
- Manual deactivation in every account when someone leaves

**That's the problem Identity Center solves.** One identity, one login, access to every account — managed centrally.

### Question

What if you could have a single directory of users, log in once, and choose which AWS account and role you need — without creating IAM users at all? And what if that directory could be your company's existing Okta or Microsoft Entra ID, so there are zero extra passwords?

### Principle

**IAM Identity Center** (formerly AWS SSO) is AWS's centralised service for managing human access to AWS accounts and applications. Instead of creating IAM users in each account, you create *people* in one place — or connect your existing corporate directory — and assign them **permission sets** that become IAM roles in target accounts. Users log into a single **AWS access portal** and select where they need to go.

---

## Concept

### What IAM Identity Center is

IAM Identity Center is the **successor to AWS SSO** (renamed in July 2022). Despite the name change, the service is the same — AWS unified it under the IAM brand to signal that it's the recommended way to manage human access.

At its core, Identity Center does three things:

1. **Manages identities** — either in its own built-in directory or by federating with an external identity provider (IdP)
2. **Maps identities to permissions** — through permission sets that become IAM roles in target accounts
3. **Provides a portal** — a web-based access portal where users log in once and select which account/role to use

```mermaid
graph LR
    subgraph "Identity Source"
        IS["Built-in Directory<br/>— or —<br/>External IdP<br/>(Okta, Entra ID, etc.)"]
    end
    subgraph "IAM Identity Center"
        IC["Identity Center<br/>(Management Account)"]
        PS1["Permission Set:<br/>S3ReadOnly"]
        PS2["Permission Set:<br/>AdminAccess"]
    end
    subgraph "AWS Accounts"
        A1["Dev Account<br/>→ IAM Role created"]
        A2["Prod Account<br/>→ IAM Role created"]
    end
    Portal["AWS Access Portal<br/>portal.awsapps.com"]

    IS --> IC
    IC --> PS1
    IC --> PS2
    PS1 --> A1
    PS1 --> A2
    PS2 --> A1
    IC --> Portal
    Portal --> A1
    Portal --> A2
```

### Why Identity Center exists: IAM users don't scale for humans

IAM users were AWS's original way to give people access. They work fine for a small team on one account. They break down as you grow:

**IAM users — the problems:**
- **One user per account.** Three accounts means three IAM users per person, with three sets of credentials.
- **No single sign-on.** Each account is a separate login. People reuse passwords or write them down.
- **No automatic provisioning.** New hire? Manually create users everywhere. Someone leaves? Manually delete everywhere — and hope you don't miss an account.
- **Credential sprawl.** Access keys accumulate. Rotating them across multiple accounts is painful.
- **No connection to corporate identity.** Your company already manages employees in Okta/Entra ID. IAM users are a disconnected parallel system.

**Identity Center fixes all of these:**
- One identity, regardless of how many accounts exist
- One login via the access portal or CLI (`aws sso login`)
- Automatic provisioning/deprovisioning via SCIM from your corporate IdP
- Temporary credentials — no long-lived access keys
- Your existing corporate directory *is* the source of truth

### IAM users vs Identity Center: when to use which

This is the decision rule:

- **Humans** → IAM Identity Center. Always. This includes developers, ops engineers, security teams, data scientists — anyone who interacts with AWS as a person.
- **Services and applications** → IAM roles (with policies). EC2 instances, Lambda functions, CI/CD pipelines — these don't log into a portal. They assume roles.
- **The only exception:** If you have a single-account personal project and don't want to set up Organizations, a single IAM user with MFA (as you learned in IAM-06) is acceptable. For anything with a team, use Identity Center.

```mermaid
graph TD
    Q["Who needs access?"]
    Q -->|"A person"| IC["Use IAM Identity Center"]
    Q -->|"An application<br/>or service"| R["Use IAM Roles"]
    IC --> FU["Federate with corporate IdP<br/>or use built-in directory"]
    R --> SR["Attach policies to the role<br/>(EC2 instance profile,<br/>Lambda execution role, etc.)"]
```

### Core concept 1: Identity source

The **identity source** is where your users and groups live. Identity Center supports three options:

**1. Identity Center directory (built-in)**
- Identity Center has its own built-in user directory
- You create users and groups directly in the Identity Center console
- Each user gets an email, first/last name, and optional attributes
- Good for: small teams, learning, or when you don't have a corporate IdP
- Limitation: you're managing yet another user directory

**2. Microsoft Entra ID (formerly Azure AD)**
- Connect via SAML 2.0 for authentication and SCIM for automatic user/group provisioning
- When someone is added/removed in Entra ID, Identity Center automatically reflects it
- This is the most common enterprise setup alongside Okta

**3. External identity provider (Okta, Google Workspace, OneLogin, etc.)**
- Also uses SAML 2.0 + SCIM
- Your corporate IdP remains the single source of truth
- Disable a user in Okta → they lose AWS access within minutes

### Core concept 2: Permission sets

A **permission set** is a template that defines what someone can do. Think of it as a blueprint for an IAM role.

Here's the key insight: **a permission set is not an IAM role itself**. When you *assign* a permission set to a user/group for a specific account, Identity Center **creates an IAM role in that account** based on the permission set template. The role is named something like `AWSReservedSSO_S3ReadOnly_abc123def`.

Permission sets can contain:
- **AWS managed policies** (e.g. `AmazonS3ReadOnlyAccess`)
- **Customer managed policies** (your own policies, referenced by name — they must exist in the target account)
- **Inline policy** (JSON embedded directly in the permission set)
- **Permissions boundary** (a ceiling on what the permission set can grant)

```mermaid
graph TD
    PS["Permission Set:<br/>S3ReadOnly<br/>(template)"]
    PS -->|"Assigned to Dev Account"| R1["IAM Role in Dev Account<br/>AWSReservedSSO_S3ReadOnly_..."]
    PS -->|"Assigned to Prod Account"| R2["IAM Role in Prod Account<br/>AWSReservedSSO_S3ReadOnly_..."]
    R1 --> P1["Allows s3:Get*, s3:List*<br/>in Dev Account"]
    R2 --> P2["Allows s3:Get*, s3:List*<br/>in Prod Account"]
```

**Session duration:** Each permission set has a session duration (default: 1 hour, max: 12 hours). When a user selects an account/role in the portal, they get temporary credentials that expire after this period. No long-lived access keys.

### Core concept 3: AWS access portal

The **AWS access portal** is a web page (typically `https://your-org.awsapps.com/start`) where users:

1. Log in with their Identity Center credentials (or get redirected to their corporate IdP)
2. See a list of AWS accounts they have access to
3. For each account, see which permission sets (roles) are available
4. Click to open the Console with that role, or copy temporary CLI credentials

The portal replaces the need for IAM user console passwords and long-lived access keys.

**CLI access via the portal:**

Users can also authenticate via the CLI:

```bash
# One-time setup: create an SSO profile
aws configure sso
# Prompts for:
#   SSO session name: my-org
#   SSO start URL: https://your-org.awsapps.com/start
#   SSO region: us-east-1
#   SSO registration scopes: sso:account:access

# Daily login: opens browser, authenticates, gets temporary credentials
aws sso login --profile my-dev-account

# Use it normally — credentials are temporary and auto-managed
aws s3 ls --profile my-dev-account
```

No access keys to rotate. No credentials stored in `~/.aws/credentials`. The CLI fetches short-lived tokens via the SSO session.

### Federation with external IdPs: SAML and SCIM explained

When you connect Identity Center to an external IdP, two protocols are involved:

**SAML 2.0 (Security Assertion Markup Language)** — handles **authentication**:
- When a user logs into the AWS access portal, they're redirected to the IdP (e.g. Okta login page)
- After authenticating, the IdP sends a signed SAML assertion back to AWS saying "this is alice@company.com and she's authenticated"
- AWS trusts the assertion because you've configured a trust relationship (exchanged metadata between IdP and Identity Center)
- The user never enters AWS-specific credentials — their corporate password is the only password

**SCIM 2.0 (System for Cross-domain Identity Management)** — handles **provisioning**:
- SCIM automatically synchronises users and groups from the IdP to Identity Center
- Add someone to the "Engineering" group in Okta → they appear in Identity Center's "Engineering" group within minutes
- Remove someone from the IdP → they lose AWS access
- Without SCIM, you'd manually create users in Identity Center even if they authenticate via SAML — SCIM eliminates that manual step

```mermaid
sequenceDiagram
    participant User
    participant IdP as Corporate IdP<br/>(Okta/Entra ID)
    participant IC as IAM Identity Center
    participant AWS as Target AWS Account

    Note over IdP,IC: SCIM: Auto-sync users & groups

    User->>IC: Access AWS portal
    IC->>IdP: Redirect to IdP login (SAML)
    User->>IdP: Enter corporate credentials
    IdP->>IC: SAML assertion (authenticated!)
    IC->>User: Show available accounts & roles
    User->>IC: Select "Prod Account / S3ReadOnly"
    IC->>AWS: Assume role AWSReservedSSO_S3ReadOnly_...
    AWS->>User: Temporary credentials (1-12 hours)
```

### Multi-account access

This is where Identity Center truly shines. With one Identity Center instance (deployed in the management account of your AWS Organization):

- **One user directory** serves all accounts
- **Permission sets** can be assigned to any combination of users/groups and accounts
- A user might have `S3ReadOnly` in dev but `S3FullAccess` in staging and no access to prod
- The access portal shows all their accounts and roles in one place

**Example assignment matrix:**

- **alice** (Engineering group):
  - Dev account → `PowerUserAccess` permission set
  - Staging account → `S3ReadOnly` permission set
  - Prod account → no access
- **bob** (Data team):
  - Dev account → `S3FullAccess` permission set
  - Analytics account → `AthenaFullAccess` permission set
- **carol** (Security group):
  - All accounts → `SecurityAudit` permission set

This replaces the nightmare of creating IAM users in every account.

### How Identity Center connects to S3 Access Grants (Tier 4 preview)

In Tier 4, you'll learn about **S3 Access Grants** — a feature that lets you grant S3 access based on corporate directory identities rather than IAM principals.

Here's the connection: Identity Center provides the *identity layer* that S3 Access Grants relies on.

**Traditional model:**
1. User authenticates via Identity Center
2. Gets temporary credentials for an IAM role
3. Role's policies determine S3 access
4. CloudTrail shows the role ARN, not the person

**S3 Access Grants model:**
1. User authenticates via Identity Center
2. Identity Center provides the user's directory identity (e.g. `alice@company.com`, member of `engineering` group)
3. S3 Access Grants maps that identity to S3 prefixes:
   - `engineering` group → `s3://data-lake/engineering/*` (READ/WRITE)
   - `alice@company.com` → `s3://data-lake/personal/alice/*` (READ/WRITE)
4. Temporary credentials are scoped to exactly those prefixes
5. CloudTrail shows both the role AND the corporate identity

```mermaid
graph TD
    subgraph "Identity Layer"
        IC["IAM Identity Center"]
        U["alice@company.com<br/>Group: engineering"]
    end
    subgraph "Access Grants"
        AG["S3 Access Grants<br/>Instance"]
        G1["Grant: engineering →<br/>s3://data-lake/engineering/*"]
        G2["Grant: alice →<br/>s3://data-lake/personal/alice/*"]
    end
    subgraph "Storage"
        S3["S3 Bucket:<br/>data-lake"]
    end

    U --> IC
    IC -->|"Directory identity"| AG
    AG --> G1
    AG --> G2
    G1 --> S3
    G2 --> S3
```

### Trusted Identity Propagation

**Trusted Identity Propagation** takes this further by preserving the end-user's identity as requests flow through multiple AWS services.

Without it: A user queries data via an analytics application → the application assumes a single IAM role → CloudTrail logs show the application's role, not which user made the request. All users look the same.

With it: Identity Center passes the user's identity through the chain → CloudTrail logs show `alice@company.com` queried these specific S3 objects → you get per-user audit trails without per-user IAM roles.

This is critical for compliance scenarios (GDPR, HIPAA) where you need to prove exactly which human accessed which data.

---

## Worked example

### Console walkthrough: setting up Identity Center

> ⚠️ **Prerequisite:** IAM Identity Center requires **AWS Organizations**. If you don't have an Organization, see the "Without Organizations" section below.

**Step 1 — Navigate to Identity Center:**
1. Sign in to the AWS Console as the management account administrator
2. Search for **"IAM Identity Center"** in the service search bar (you can also search "SSO" — it redirects)
3. If this is your first time, you'll see the setup wizard

**Step 2 — Enable Identity Center:**
1. Click **Enable** (or **Enable IAM Identity Center** depending on the UI version)
2. Choose your region — Identity Center is a **regional** service. Pick the region closest to your users (e.g. `us-east-1`). You can only have one Identity Center instance per Organization.
3. You'll see the Identity Center dashboard with sections for Users, Groups, Permission sets, and AWS accounts

**Step 3 — Choose your identity source:**
1. In the left sidebar, click **Settings**
2. Under **Identity source**, you'll see "Identity Center directory" (the default)
3. For this lesson, we'll use the built-in directory. In production, you'd click **Change identity source** and configure Okta or Entra ID
4. Leave it as "Identity Center directory"

**Step 4 — Create a user:**
1. Click **Users** in the left sidebar → **Add user**
2. Fill in:
   - **Username:** `test-s3-reader`
   - **Email address:** use a valid email you can access (you'll receive a portal invitation)
   - **First name:** `Test`
   - **Last name:** `Reader`
3. Click **Next** — optionally add the user to a group (we'll create one next)
4. Click **Add user**
5. The user receives an email with a link to set their portal password

**Step 5 — Create a group:**
1. Click **Groups** → **Create group**
2. Group name: `s3-readers`
3. Add `test-s3-reader` to the group
4. Click **Create group**

**Step 6 — Create a permission set with S3 read access:**
1. Click **Permission sets** → **Create permission set**
2. Choose **Custom permission set** (not predefined — we want to see the internals)
3. Under **Inline policy**, paste this JSON:

```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "S3ReadAccess",
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:GetObjectVersion",
                "s3:ListBucket",
                "s3:ListAllMyBuckets",
                "s3:GetBucketLocation"
            ],
            "Resource": "*"
        }
    ]
}
```

4. Set **Session duration** to 1 hour
5. Name it: `S3ReadOnly`
6. Click **Create**

**Step 7 — Assign the permission set to an account:**
1. Click **AWS accounts** in the left sidebar
2. Select the account you want to grant access to (e.g. your dev account)
3. Click **Assign users or groups**
4. Select the `s3-readers` group
5. Select the `S3ReadOnly` permission set
6. Click **Submit**

Identity Center now creates an IAM role named something like `AWSReservedSSO_S3ReadOnly_abc123def` in the target account. You didn't create this role — Identity Center did.

**Step 8 — Test the access portal:**
1. Find your access portal URL: **Settings → AWS access portal → Portal URL** (looks like `https://d-xxxxxxxxxx.awsapps.com/start`)
2. Open the URL in an incognito/private browser window
3. Log in as `test-s3-reader` with the password set via the invitation email
4. You should see the account you assigned, with the `S3ReadOnly` role available
5. Click the account → click **Command line or programmatic access** → copy the temporary credentials
6. Or click **Management console** to open the Console with that role

### CLI path (after Identity Center is enabled)

```bash
# Configure an SSO profile for the test user
# This opens a browser for authentication
aws configure sso
# When prompted:
#   SSO session name: tutorial
#   SSO start URL: https://d-xxxxxxxxxx.awsapps.com/start  (your portal URL)
#   SSO region: us-east-1  (where you enabled Identity Center)
#   SSO registration scopes: sso:account:access
#   Choose the account and S3ReadOnly permission set when listed
#   CLI profile name: sso-s3-reader

# Log in (opens browser for authentication)
aws sso login --profile sso-s3-reader

# Test S3 read access — should succeed
aws s3 ls --profile sso-s3-reader

# Test S3 write access — should be denied
echo "test" > /tmp/sso-write-test.txt
aws s3 cp /tmp/sso-write-test.txt s3://any-bucket/test.txt --profile sso-s3-reader
# Expected: AccessDenied

# View your identity (note: it shows the assumed role, not an IAM user)
aws sts get-caller-identity --profile sso-s3-reader
# Output shows:
#   Arn: arn:aws:sts::ACCOUNT_ID:assumed-role/AWSReservedSSO_S3ReadOnly_.../test-s3-reader
# Notice: no IAM user. It's an assumed role, created by Identity Center.
```

### Without Organizations: conceptual walkthrough

If you don't have AWS Organizations (or can't enable it in your environment), you can still learn the concepts:

**What you'd see in the Console:**

1. **IAM Identity Center dashboard** — a home page showing your identity source, number of users/groups, permission sets, and assigned accounts
2. **Users list** — similar to IAM Users, but these are Identity Center users. They have email addresses and display names, not access keys
3. **Permission sets** — each one shows the policies it contains, session duration, and which accounts it's assigned to. Clicking into one shows the generated IAM role ARN per account
4. **AWS accounts** — a tree view of your Organization's accounts. You select accounts and assign user/group + permission set combinations
5. **AWS access portal** — the login page your users see. After authentication, they see a card for each account they can access, with buttons for Console access or CLI credentials

**The key difference from IAM users:**

When you create an IAM user, you get:
```
User ARN: arn:aws:iam::123456789012:user/alice
Access Key: AKIAEXAMPLEKEYID1234 (permanent until rotated)
```

When Identity Center creates a role, the user gets:
```
Role ARN: arn:aws:sts::123456789012:assumed-role/AWSReservedSSO_S3ReadOnly_abc123/alice
Session Token: (temporary, expires in 1-12 hours)
```

No permanent credentials. No access keys to rotate. The session expires and the user logs in again through the portal.

---

## Hands-on lab

> ⚠️ **Note:** This lab requires AWS Organizations, which is free but needs a management account. If you don't have Organizations, complete the conceptual walkthrough above and answer the knowledge check questions — understanding the concepts is the goal.

### Instructions

**If you have AWS Organizations:**

1. Enable IAM Identity Center in your management account (if not already enabled)
2. Create a user `test-s3-reader` in the Identity Center directory
3. Create a group `s3-readers` and add the user
4. Create a custom permission set `S3ReadOnly` with the inline policy from the worked example
5. Assign the `s3-readers` group with the `S3ReadOnly` permission set to one of your accounts
6. Log into the AWS access portal as `test-s3-reader`
7. **Positive test:** Use the portal credentials to list S3 buckets via Console or CLI
8. **Negative test:** Attempt to upload an object — confirm `AccessDenied`
9. **Inspect the role:** In the target account, go to **IAM → Roles** and find the role Identity Center created (starts with `AWSReservedSSO_S3ReadOnly_`). Look at its trust policy — it trusts the Identity Center service.

**If you don't have Organizations:**

1. Navigate to the IAM Identity Center service page and observe the setup requirements
2. Read through the worked example above and answer all knowledge check questions
3. **Bonus:** Go to **IAM → Roles** in your account and look for any existing roles starting with `AWSReservedSSO_` — if you've ever used Identity Center, you'll see the auto-created roles
4. Open the [AWS SSO CLI integration docs](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html) and read the `aws configure sso` flow

### Success criteria

- [ ] You can explain the three core Identity Center concepts (identity source, permission sets, access portal)
- [ ] You can describe the difference between a permission set and an IAM role
- [ ] (With Organizations) `test-s3-reader` can list S3 buckets via the access portal
- [ ] (With Organizations) `test-s3-reader` gets `AccessDenied` on S3 uploads
- [ ] (With Organizations) You found the auto-created IAM role and inspected its trust policy
- [ ] You can explain when to use Identity Center vs IAM roles

---

## Common pitfalls

1. **Trying to enable Identity Center without Organizations.** Identity Center requires AWS Organizations. If you get an error saying you need an Organization, go to the AWS Organizations console and create one first (it's free). Your current account becomes the management account.

2. **Choosing the wrong region.** Identity Center is regional. You pick one region during setup and that's where it lives. If you enabled it in `eu-west-1` but look for it in `us-east-1`, you won't find your configuration. Check **Settings** for the configured region.

3. **Confusing permission sets with IAM policies.** A permission set is a *container* for policies. It becomes an IAM role when assigned to an account. You don't "attach" a permission set to a user — you *assign* a user/group + permission set combination to an account.

4. **Forgetting to assign the permission set to an account.** Creating a permission set and adding a user to a group isn't enough. You must also go to **AWS accounts**, select the account, and assign the group + permission set. Without this step, the user sees an empty portal.

5. **Using Identity Center for service accounts.** Identity Center is for humans. If your application (Lambda, EC2, ECS) needs S3 access, use IAM roles — not Identity Center. Identity Center doesn't issue long-lived credentials or support programmatic authentication without a browser-based login flow.

6. **Not setting up SCIM when using an external IdP.** If you configure SAML for authentication but skip SCIM for provisioning, you have to manually create users in Identity Center even though they authenticate via your IdP. Always configure both.

---

> **Best part:** Identity Center eliminates the most dangerous pattern in AWS security — long-lived access keys for humans. Every credential is temporary, centrally managed, and automatically revoked when the session expires. One place to onboard, one place to offboard, one place to audit.

> ⚠️ **Caveat:** Identity Center is powerful but Console-heavy. Many configuration steps (enabling it, setting up IdP federation, assigning permission sets to accounts) are done in the Console, not via CLI or IaC. Terraform and CloudFormation support exists but lags behind Console features. Plan for some click-heavy initial setup.

---

## Knowledge check

1. **Your team currently has 10 IAM users across 3 AWS accounts (30 IAM users total). A new engineer joins. Describe what happens with IAM users vs Identity Center.** (Judgement question.)

2. **What is the relationship between a permission set and an IAM role?**

3. **A user logs into the AWS access portal and sees their account, but clicking "Management console" gives an error. What's the most likely cause?**

4. **Your company uses Okta for employee identity. What two protocols would you configure to connect Okta to IAM Identity Center, and what does each one do?**

5. **Why can't you use Identity Center for a Lambda function that needs to read from S3?**

<details>
<summary>Answer key</summary>

1. **IAM users:** You create 3 new IAM users (one per account), generate access keys, send credentials securely, set up MFA in each account, add to the right groups in each account. When they leave, you have to find and delete all 3 users and their keys. **Identity Center:** You create 1 user (or they're auto-provisioned via SCIM from Okta), assign them to a group, and the group already has permission sets assigned to the relevant accounts. They log into one portal and access everything. When they leave, disable one account (or it happens automatically via SCIM). No access keys to hunt down.

2. A permission set is a **template** — it defines what policies should be applied but isn't itself an IAM role. When you assign a permission set to a user/group for a specific account, Identity Center **creates an IAM role** in that account based on the template. The role is named `AWSReservedSSO_<PermissionSetName>_<hash>`. One permission set can become multiple IAM roles — one per assigned account.

3. The most likely cause is that the permission set assignment is incomplete or the IAM role hasn't been created/propagated yet. Check: (a) was the permission set actually assigned to that specific account for that user's group? (b) Has the assignment finished provisioning? In the Identity Center console, check the assignment status. Also verify the permission set wasn't recently modified — changes require reprovisioning.

4. **SAML 2.0** for **authentication** — when a user logs into the AWS access portal, they're redirected to Okta to prove their identity. Okta sends a signed assertion back to AWS confirming who they are. **SCIM 2.0** for **provisioning** — automatically synchronises users and groups from Okta to Identity Center. When you add someone to a group in Okta, they appear in Identity Center. When you disable someone in Okta, they lose AWS access. Without SCIM, you'd have to manually create users in Identity Center.

5. Lambda functions are services, not humans. They don't go through a browser-based authentication flow. Identity Center is designed for interactive human login — a user clicks a link, authenticates in a browser, and gets temporary credentials. Lambda needs an **IAM execution role** with the appropriate S3 policies attached. Identity Center credentials are session-based and require human interaction to initiate.

</details>

---

## Cleanup

If you enabled Identity Center and created resources during this lab:

```bash
# Note: Most cleanup is done in the Console because Identity Center
# is Console-heavy. CLI commands are provided where available.

# Step 1: Remove the permission set assignment from the account
# Console: AWS accounts → select account → remove assignment for s3-readers / S3ReadOnly

# Step 2: Delete the permission set
# Console: Permission sets → S3ReadOnly → Delete
# Or via CLI (if you have the ARN):
# aws sso-admin delete-permission-set \
#   --instance-arn arn:aws:sso:::instance/ssoins-XXXXXXXXX \
#   --permission-set-arn arn:aws:sso:::permissionSet/ssoins-XXXXXXXXX/ps-XXXXXXXXX

# Step 3: Delete the user
# Console: Users → test-s3-reader → Delete user

# Step 4: Delete the group
# Console: Groups → s3-readers → Delete group

# Step 5: Remove the SSO CLI profile
# Delete the profile from ~/.aws/config
# Look for the [profile sso-s3-reader] section and remove it

# Step 6: Clear SSO cache
rm -rf ~/.aws/sso/cache/*

# Step 7: Verify the auto-created role is gone
# After removing the assignment, Identity Center deletes the
# AWSReservedSSO_S3ReadOnly_... role from the target account.
# Verify:
aws iam list-roles --query "Roles[?starts_with(RoleName, 'AWSReservedSSO_S3ReadOnly')].RoleName"
# Expected: empty list []
```

> ⚠️ **Do NOT disable Identity Center itself** unless you're certain you don't need it. Disabling it removes all users, groups, permission sets, and assignments. It's a destructive operation.

---

## Going deeper

- [IAM Identity Center User Guide](https://docs.aws.amazon.com/singlesignon/latest/userguide/what-is.html) — Official comprehensive guide
- [Configuring the AWS CLI to use IAM Identity Center](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html) — `aws configure sso` setup
- [S3 Access Grants](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-grants.html) — Map corporate identities to S3 prefixes (Tier 4 deep dive)
- [Trusted Identity Propagation](https://docs.aws.amazon.com/singlesignon/latest/userguide/trustedidentitypropagation.html) — End-user identity in CloudTrail and cross-service flows
- **Try this next:** In Tier 4 (Security & Access Control), you'll see how S3 Access Grants uses Identity Center identities to grant S3 access at the prefix level — replacing broad IAM policies with fine-grained, identity-aware grants.
