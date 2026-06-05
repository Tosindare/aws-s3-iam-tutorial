---
tier: 0
lesson_id: "0002"
title: "First Bucket Three Ways"
competencies: [1]
prerequisites: ["0001"]
est_minutes: 60
aws_services_touched: [s3]
est_cost_usd: 0.01
cleanup_required: true
localstack_compatible: true
---

# Lesson 0002 — First Bucket Three Ways

## Scenario hook

You've just joined a team and need to store a configuration file in S3 for a shared service. The senior engineer says, "Put it in S3 — use whichever method you're comfortable with." You realise you've never actually created a bucket or uploaded an object yourself. By the end of this lesson, you'll have done it four ways: Console, CLI, SDK, and Terraform.

## Learning objectives

By the end of this lesson you can:

1. Create an S3 bucket via the Console, CLI, and boto3 SDK
2. Upload, download, and delete an object using all three methods
3. Explain what happens behind the scenes for each method (they all call the same API)
4. Provision a bucket with Terraform and understand why IaC matters
5. Verify operations succeeded and clean up all resources

---

## Inductive discovery

### Observe: what does creating a bucket actually do?

Let's start with the CLI and watch closely:

```bash
# Create a bucket (replace XXXXXX with random characters for uniqueness)
aws s3api create-bucket \
  --bucket my-first-bucket-XXXXXX \
  --region us-east-1
```

Now check it exists:
```bash
aws s3api list-buckets --query "Buckets[?Name=='my-first-bucket-XXXXXX']"
```

Now open the Console: **Services → S3 → General purpose buckets**. Your bucket appears there too.

### Question

You created the bucket with the CLI, but it shows up in the Console. Are these two different systems? How does the Console know about a bucket created via CLI?

### Principle

**All roads lead to the same API.** The Console, the CLI, and the SDK are all just different interfaces to the same underlying S3 REST API. When you click "Create bucket" in the Console, it sends the same `CreateBucket` HTTP request that `aws s3api create-bucket` sends. This means:
- Anything you can do in the Console, you can do in the CLI (and vice versa)
- The CLI is scriptable; the Console is visual
- The SDK embeds the API calls in your application code
- Terraform calls the same API but tracks the state so it can update or destroy resources later

---

## Concept

### What is a bucket?

A **bucket** is S3's top-level container for objects. Key properties:

- **Globally unique name** — across all AWS accounts worldwide. If `my-bucket` is taken by anyone, you can't use it
- **Region-specific** — a bucket lives in one AWS Region. Objects in it are replicated across AZs within that Region
- **Flat namespace inside** — as you learned in lesson 0001, no real folders
- **Configurable** — encryption, versioning, access policies, lifecycle rules, logging — all set on the bucket

**Naming rules:**
- 3–63 characters long
- Lowercase letters, numbers, and hyphens only
- Must start with a letter or number
- No dots (dots break TLS with virtual-hosted-style URLs)

### What is an object?

An **object** is a single unit of data stored in a bucket. It consists of:

- **Key** — the name (e.g. `config/app.json`)
- **Value** — the actual data (bytes)
- **Metadata** — key-value pairs (Content-Type, custom headers, etc.)
- **ETag** — a hash that uniquely identifies the object's content (used for integrity and caching)

### The four methods compared

| Method | Best for | Scriptable? | State tracking? |
|--------|----------|-------------|-----------------|
| 🖥️ Console | Exploring, debugging, one-off tasks | No | No |
| ⌨️ CLI (`aws s3` / `aws s3api`) | Quick operations, shell scripts, CI/CD | Yes | No |
| 🐍 SDK (boto3) | Application code, automation, testing | Yes | No |
| 🏗️ Terraform | Reproducible infrastructure, team collaboration | Yes | **Yes** |

### What is Terraform?

**Terraform** is an Infrastructure-as-Code (IaC) tool. Instead of creating resources by clicking or typing commands, you describe the *desired state* in a configuration file. Terraform then figures out what API calls to make to reach that state.

Why this matters:
- **Reproducible** — run `terraform apply` on any machine and get the same result
- **Version-controlled** — the config file goes in git, so you can review and audit changes
- **Destroyable** — `terraform destroy` removes everything it created, cleanly
- **Collaborative** — your team sees exactly what infrastructure exists, in code

---

## Worked example

We'll create a bucket, upload a file, download it, and verify — four ways.

### Method 1: Console

**Create the bucket:**
1. Go to **Services → S3 → Create bucket**
2. Bucket name: `console-demo-XXXXXX` (replace XXXXXX with random characters)
3. Region: **US East (N. Virginia) us-east-1**
4. Leave all other settings as defaults (Block Public Access = ON, which is correct)
5. Click **Create bucket**

**Upload an object:**
1. Click into your new bucket
2. Click **Upload → Add files**
3. Select any small file from your computer (or create a text file)
4. Click **Upload**

**Download the object:**
1. Click the object name
2. Click **Download** (or click **Open** to view in browser)

**Verify:**
- The **Objects** tab shows your file with its size and last modified time
- Click the object and check the **Properties** tab: you'll see the ETag, Content-Type, and storage class

### Method 2: CLI

```bash
# Create the bucket
aws s3api create-bucket \
  --bucket cli-demo-XXXXXX \
  --region us-east-1

# Create a test file
echo '{"app": "s3-tutorial", "version": "1.0"}' > /tmp/app-config.json

# Upload it (high-level command)
aws s3 cp /tmp/app-config.json s3://cli-demo-XXXXXX/config/app.json

# List the bucket contents
aws s3 ls s3://cli-demo-XXXXXX/config/

# Download it to a different local path
aws s3 cp s3://cli-demo-XXXXXX/config/app.json /tmp/downloaded-config.json

# Verify the contents match
diff /tmp/app-config.json /tmp/downloaded-config.json
# (No output = files are identical)

# Check object metadata
aws s3api head-object --bucket cli-demo-XXXXXX --key config/app.json
```

Expected output from `head-object`:
```json
{
    "ContentType": "application/json",
    "ContentLength": 42,
    "ETag": "\"some-hash-value\"",
    "LastModified": "2026-06-05T...",
    "StorageClass": "STANDARD"
}
```

### Method 3: Python / boto3

```python
#!/usr/bin/env python3
"""Create a bucket, upload, download, and verify using boto3."""

import boto3
import json

s3 = boto3.client('s3', region_name='us-east-1')

bucket_name = 'sdk-demo-XXXXXX'  # Replace with unique name

# Create the bucket
s3.create_bucket(Bucket=bucket_name)
print(f"✅ Bucket '{bucket_name}' created")

# Upload an object
config_data = json.dumps({"app": "s3-tutorial", "version": "1.0"})
s3.put_object(
    Bucket=bucket_name,
    Key='config/app.json',
    Body=config_data,
    ContentType='application/json'
)
print("✅ Object uploaded: config/app.json")

# Download and verify
response = s3.get_object(Bucket=bucket_name, Key='config/app.json')
downloaded = response['Body'].read().decode('utf-8')
print(f"✅ Downloaded content: {downloaded}")

# Check it matches
assert downloaded == config_data, "Content mismatch!"
print("✅ Content verified — upload and download match")

# List objects
objects = s3.list_objects_v2(Bucket=bucket_name)
for obj in objects.get('Contents', []):
    print(f"   📄 {obj['Key']} ({obj['Size']} bytes)")
```

Save this as `lab/scripts/first_bucket_sdk.py` and run:
```bash
python3 tier-00-mental-model/lesson-0002-first-bucket-three-ways/lab/scripts/first_bucket_sdk.py
```

### Method 4: Terraform

See `lab/terraform/main.tf` in this lesson directory.

```bash
cd tier-00-mental-model/lesson-0002-first-bucket-three-ways/lab/terraform
terraform init
terraform apply
```

Terraform will show you a plan (what it intends to create) and ask for confirmation. Type `yes`.

---

## Hands-on lab

### Instructions

1. Pick **two** of the four methods above and create a bucket + upload an object with each
2. Cross-verify: create with CLI, check it exists in Console. Create with Console, read it with CLI
3. For at least one bucket, use `aws s3api head-object` to inspect the metadata

### Success criteria

- [ ] At least two buckets created (via different methods)
- [ ] At least one object uploaded and downloaded with verified content
- [ ] `aws s3api head-object` run on at least one object, showing ETag and ContentType
- [ ] Cross-method verification: resource created with one tool, visible in another

---

## Common pitfalls

1. **Forgetting bucket names are global.** `my-bucket` is almost certainly taken. Use a unique suffix like your initials + date or a random string.

2. **Region mismatch on `create-bucket`.** In `us-east-1`, you don't need `--create-bucket-configuration`. In *any other region*, you must add `--create-bucket-configuration LocationConstraint=REGION`. The CLI's `aws s3 mb` handles this for you — `aws s3api create-bucket` does not.

3. **Forgetting to clean up.** Every bucket you create is a resource that could accumulate charges (though empty buckets are free). Build the cleanup habit now.

4. **Confusing `aws s3` and `aws s3api`.** `aws s3 cp` is high-level (handles multipart, mimetype). `aws s3api put-object` is low-level (you control everything). Use `s3` for daily tasks, `s3api` when you need precision.

---

> ✅ **Best part:** Once you've done this, you know that Console, CLI, SDK, and Terraform all talk to the same API. You can mix and match freely — create in Terraform, debug in Console, script in CLI, automate in SDK.

> ⚠️ **Caveat:** Mixing methods on the *same resource* can cause drift. If you create a bucket with Terraform, then change its settings in the Console, Terraform won't know about the change until the next `terraform plan`. For production, stick to one method per resource.

---

## Knowledge check

1. **You create a bucket in `eu-west-1` using the CLI. Where do you need to go in the Console to see it?**

2. **What's the difference between `aws s3 cp` and `aws s3api put-object`?**

3. **A colleague created infrastructure with Terraform but then manually changed a setting in the Console. What happens on the next `terraform apply`?** (Judgement question.)

4. **Why do bucket names need to be globally unique?**

<details>
<summary>Answer key</summary>

1. Make sure the Console's region selector (top-right) is set to **EU (Ireland) eu-west-1**. S3 buckets are listed per-region in the Console (though `aws s3 ls` shows all buckets regardless of region).

2. `aws s3 cp` is a high-level command that automatically handles multipart uploads for large files, infers Content-Type, and supports recursive directory copies. `aws s3api put-object` is a 1:1 mapping to the S3 PutObject API — you control every parameter but must handle multipart yourself for large files.

3. Terraform will detect the drift. On the next `terraform plan`, it will show the difference between its recorded state and the actual state. `terraform apply` will revert the manual change to match the Terraform config. This is why mixing methods is risky for production infrastructure.

4. Because S3 bucket names map to DNS hostnames (e.g. `my-bucket.s3.amazonaws.com`). DNS names must be globally unique, so bucket names must be too.

</details>

---

## Cleanup

**Delete every bucket and object you created in this lesson:**

### Console
1. Go to **S3 → Buckets**
2. Select the bucket → **Empty** → confirm → **Delete** → type the bucket name → confirm

### CLI
```bash
# For each bucket you created:
aws s3 rb s3://cli-demo-XXXXXX --force
aws s3 rb s3://console-demo-XXXXXX --force
aws s3 rb s3://sdk-demo-XXXXXX --force
```

### Terraform
```bash
cd lab/terraform
terraform destroy
# Type 'yes' to confirm
```

### Verify cleanup
```bash
# List all your buckets — the demo buckets should be gone
aws s3 ls
```

---

## Going deeper

- [Creating a bucket](https://docs.aws.amazon.com/AmazonS3/latest/userguide/create-bucket-overview.html) — Official AWS guide
- [AWS CLI S3 command reference](https://docs.aws.amazon.com/cli/latest/reference/s3/) — All high-level S3 commands
- [boto3 S3 client reference](https://boto3.amazonaws.com/v1/documentation/api/latest/reference/services/s3.html) — Full SDK documentation
- **Try this next:** Tier 1 dives into the full set of object operations — PUT, GET, DELETE, multipart upload, presigned URLs, and more.
