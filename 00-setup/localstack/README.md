# LocalStack Setup (Optional)

## What is LocalStack?

**LocalStack** is a tool that runs a fake version of AWS on your own machine. It emulates AWS services (including S3) locally inside a Docker container, so you can practice AWS commands without spending any money or needing an internet connection.

Think of it like a flight simulator for AWS — the controls look and feel the same, but you're not actually flying. Your CLI commands (`aws s3 cp`, `aws s3api put-object`, etc.) work the same way, but they talk to a local server on your laptop instead of the real AWS.

## Why use it?

| Benefit | Explanation |
|---------|-------------|
| **Zero cost** | Nothing you do in LocalStack costs money — no AWS charges |
| **Fast iteration** | No network round-trips to AWS; operations are nearly instant |
| **Safe experimentation** | Can't accidentally create public buckets or incur charges |
| **Offline learning** | Works without internet (after initial Docker image download) |
| **Test automation** | Run tests against S3 in CI/CD without AWS credentials |

## When NOT to use it

LocalStack is great for basic S3 operations, but it doesn't perfectly replicate every AWS behaviour. **Use real AWS** when:

- Learning IAM policies and access control (LocalStack doesn't enforce IAM the same way)
- Testing encryption (SSE-KMS, bucket keys) — these need real KMS
- Working with newer features (S3 Tables, S3 Vectors, S3 Metadata, conditional writes)
- Verifying cost, performance, or replication behaviour
- Doing anything in Tiers 4+ where security semantics matter

Throughout this curriculum, each lesson specifies whether it works with LocalStack or requires real AWS.

## Prerequisites

- **Docker** — [install guide](https://docs.docker.com/get-docker/)
- **Docker Compose** — included with Docker Desktop on macOS/Windows

Verify Docker is running:
```bash
docker --version
docker compose version
```

## Setup

### 1. Start LocalStack

From this directory:

```bash
docker compose up -d
```

This starts a LocalStack container with S3 enabled, accessible at `http://localhost:4566`.

### 2. Configure AWS CLI to talk to LocalStack

You can either use the `--endpoint-url` flag on every command:

```bash
aws --endpoint-url=http://localhost:4566 s3 mb s3://test-bucket
aws --endpoint-url=http://localhost:4566 s3 ls
```

Or create a named profile in `~/.aws/config`:

```ini
[profile localstack]
region = us-east-1
endpoint_url = http://localhost:4566
```

And in `~/.aws/credentials`:
```ini
[localstack]
aws_access_key_id = test
aws_secret_access_key = test
```

Then use it with:
```bash
aws --profile localstack s3 ls
```

### 3. Verify it works

```bash
# Create a test bucket
aws --endpoint-url=http://localhost:4566 s3 mb s3://hello-localstack

# Upload a file
echo "Hello from LocalStack!" > /tmp/hello.txt
aws --endpoint-url=http://localhost:4566 s3 cp /tmp/hello.txt s3://hello-localstack/

# List it
aws --endpoint-url=http://localhost:4566 s3 ls s3://hello-localstack/

# Download it back
aws --endpoint-url=http://localhost:4566 s3 cp s3://hello-localstack/hello.txt /tmp/hello-back.txt
cat /tmp/hello-back.txt
# Expected: Hello from LocalStack!

# Clean up
aws --endpoint-url=http://localhost:4566 s3 rb s3://hello-localstack --force
rm /tmp/hello.txt /tmp/hello-back.txt
```

### 4. Stop LocalStack

```bash
docker compose down
```

This removes the container and all data inside it. LocalStack data is ephemeral by default — nothing persists between restarts.

## How LocalStack fits into the curriculum

- **Tier 0–1 (basics):** Most exercises work on LocalStack for free practice
- **Tier 2+ (storage classes, replication):** Requires real AWS — LocalStack doesn't have real storage classes
- **Tier 4+ (security, encryption):** Requires real AWS — IAM enforcement isn't realistic on LocalStack
- **Testing (Tier 10):** LocalStack is used alongside `moto` for automated testing of S3 code

Each lesson's frontmatter includes a `localstack_compatible` field so you always know.
