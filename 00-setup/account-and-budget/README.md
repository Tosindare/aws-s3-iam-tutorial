# Account & Budget Setup

> ⚠️ **Complete this before any other lesson.** This sets up cost guardrails so you never get a surprise AWS bill.

## What you'll set up

1. An AWS account configured for learning
2. An IAM admin user (so you're not using the root account)
3. AWS CLI v2 on your machine
4. A budget alarm that emails you if spend exceeds $10
5. A quick orientation to the AWS Console

---

## 1. AWS Account

### What is an AWS account?

An AWS account is your isolated container for all AWS resources. It has its own billing, its own users, and its own resource limits. Think of it like a separate workspace — anything you create lives inside this account, and you pay for what you use.

### What to do

If you already have an AWS account for learning, use it. Otherwise:

1. Go to [https://aws.amazon.com/](https://aws.amazon.com/) → **Create an AWS Account**
2. Follow the sign-up wizard (you'll need a credit card, but we'll set up a budget alarm immediately)
3. Choose the **Basic (Free)** support plan

> 💡 **Recommended:** Use a dedicated account for this tutorial, separate from any production work. This avoids accidental interference and makes cleanup easier.

---

## 2. IAM Admin User

### What is IAM?

**IAM (Identity and Access Management)** is how AWS controls *who* can do *what*. When you first create an AWS account, you get a **root user** — this has unlimited power over everything in the account, including billing and account closure. Using root for daily work is dangerous: one leaked credential and an attacker owns your entire account.

Instead, you create **IAM users** with only the permissions they need. For this tutorial, we'll create an admin user that has full access to AWS services but is still separate from root.

### What is an IAM policy?

A **policy** is a JSON document that defines permissions — which actions are allowed or denied on which resources. AWS provides pre-built policies (like `AdministratorAccess`) so you don't have to write them from scratch.

### Console path

1. Sign in to the [AWS Console](https://console.aws.amazon.com/) as the **root user**
2. Navigate: **Services → IAM → Users → Create user**
3. Username: `s3-tutorial-admin`
4. Check **Provide user access to the AWS Management Console**
5. Choose **I want to create an IAM user** (not Identity Center for now)
6. Set a strong password
7. Click **Next** → **Attach policies directly**
8. Search for and select `AdministratorAccess`
9. Click **Next → Create user**
10. Save the sign-in URL, username, and password securely
11. **Sign out of root** and sign back in as `s3-tutorial-admin`

### CLI equivalent

```bash
# Create the user
aws iam create-user --user-name s3-tutorial-admin

# Attach admin policy
aws iam attach-user-policy \
  --user-name s3-tutorial-admin \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess

# Create access keys for CLI use (store these safely!)
aws iam create-access-key --user-name s3-tutorial-admin
```

> ⚠️ **Never commit access keys to git.** The `.gitignore` in this repo blocks credential files, but always be vigilant.

---

## 3. AWS CLI v2

### What is the AWS CLI?

The **AWS Command Line Interface (CLI)** is a tool that lets you interact with AWS services from your terminal. Instead of clicking through the Console, you type commands. This is faster for repetitive tasks, scriptable, and essential for automation.

The CLI has two tiers of S3 commands:
- **`aws s3`** — high-level commands (`cp`, `sync`, `ls`, `rm`) that handle multipart uploads automatically
- **`aws s3api`** — low-level commands that map 1:1 to the S3 API, giving you full control over every parameter

### Install

**macOS:**
```bash
curl "https://awscli.amazonaws.com/AWSCLIV2.pkg" -o "AWSCLIV2.pkg"
sudo installer -pkg AWSCLIV2.pkg -target /
rm AWSCLIV2.pkg
```

**Verify:**
```bash
aws --version
# Expected: aws-cli/2.x.x ...
```

### Configure

```bash
aws configure
```

You'll be prompted for:
- **Access Key ID** — from the IAM user you created
- **Secret Access Key** — from the IAM user you created
- **Default region** — use `us-east-1` (most examples/docs assume it; you can change later)
- **Output format** — use `json`

This stores config in `~/.aws/config` and credentials in `~/.aws/credentials`. Both are blocked by our `.gitignore`.

### Verify it works

```bash
aws sts get-caller-identity
```

Expected output (your values will differ):
```json
{
    "UserId": "AIDAEXAMPLEID",
    "Account": "123456789012",
    "Arn": "arn:aws:iam::123456789012:user/s3-tutorial-admin"
}
```

---

## 4. Budget Alarm

### What is an AWS Budget?

AWS Budgets lets you set a spending threshold and get alerted (via email) when your actual or forecasted cost crosses it. This is your safety net — if a lab's cleanup step fails or you forget to tear something down, the alarm catches it before costs spiral.

### Why $10?

The entire curriculum is designed to cost single-digit dollars if you follow cleanup steps. A $10 alarm gives you a safety margin while catching any runaway resources quickly.

### Console path

1. Navigate: **Services → Billing and Cost Management → Budgets → Create budget**
2. Choose **Customize (advanced)**
3. Budget type: **Cost budget**
4. Name: `s3-tutorial-budget`
5. Period: **Monthly**, amount: `10.00`
6. Under **Configure alerts**:
   - Threshold: `80%` of budgeted amount (alerts at $8)
   - Add your email address
7. Add a second alert at `100%` ($10)
8. Click **Create budget**

### CLI equivalent

```bash
# Create a budget (replace YOUR_EMAIL and YOUR_ACCOUNT_ID)
aws budgets create-budget \
  --account-id YOUR_ACCOUNT_ID \
  --budget '{
    "BudgetName": "s3-tutorial-budget",
    "BudgetLimit": {"Amount": "10", "Unit": "USD"},
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST"
  }' \
  --notifications-with-subscribers '[
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 80,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [
        {"SubscriptionType": "EMAIL", "Address": "YOUR_EMAIL"}
      ]
    },
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [
        {"SubscriptionType": "EMAIL", "Address": "YOUR_EMAIL"}
      ]
    }
  ]'
```

### Terraform

See `terraform/` in this directory for the IaC version. To use it:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your email and account ID
terraform init
terraform apply
```

---

## 5. Console Orientation

### What is the AWS Management Console?

The **Console** is AWS's web-based UI. It's where you'll visually explore resources, check metrics, debug issues, and learn what's happening behind the CLI commands. Throughout this curriculum, we teach Console alongside CLI and SDK so you're comfortable with all three.

### S3 Console quick tour

Navigate to **Services → S3** (or search "S3" in the top bar). Here's what you'll see:

- **General purpose buckets** — the list of your S3 buckets in this region
- **Table buckets** — S3 Tables (managed Iceberg) — covered in Tier 8
- **Access Grants** — covered in Tier 4
- **Storage Lens** — covered in Tier 9
- **Block Public Access settings** — account-level safety toggle (Tier 4)

When you click into a bucket, the tabs are:
- **Objects** — browse, upload, download, delete objects (the file browser)
- **Properties** — versioning, encryption, static website hosting, Transfer Acceleration
- **Permissions** — bucket policy, ACLs, Block Public Access, CORS
- **Metrics** — request counts, storage size, errors
- **Management** — lifecycle rules, replication, inventory
- **Access Points** — isolated access endpoints

> 💡 You don't need to memorise this now. We'll reference specific tabs and settings as we encounter them in each tier.

### Cost Explorer orientation

Navigate to **Billing and Cost Management → Cost Explorer**. This is where you'll verify that labs are costing what they should. After completing a few labs, come back here and filter by **Service = Amazon Simple Storage Service** to see your S3-specific costs.

---

## Next step

You're ready to start learning. Head to:

```
cd ../../tier-00-mental-model
```
