---
tier: 0
lesson_id: "0001"
title: "Object Storage Mental Model"
competencies: [1]
prerequisites: []
est_minutes: 45
aws_services_touched: [s3]
est_cost_usd: 0.00
cleanup_required: false
localstack_compatible: true
---

# Lesson 0001 — Object Storage Mental Model

## Scenario hook

Your team is migrating an application from a local file server to AWS. A colleague says, "Just put the files on S3 — it's like a filesystem in the cloud." You sense this is wrong, but you can't articulate *why*. By the end of this lesson, you'll understand exactly why the filesystem analogy breaks down, what S3 actually is, and how to reason about it correctly.

## Learning objectives

By the end of this lesson you can:

1. Explain the fundamental difference between block, file, and object storage
2. Describe the S3 data model: buckets, objects, keys, and metadata
3. Explain why S3 has no folders — only the prefix/delimiter illusion
4. Distinguish between durability and availability and state S3's guarantees for each
5. Identify what "strong read-after-write consistency" means in practice

---

## Inductive discovery

### Observe: the "folder" illusion

Before we explain anything, let's see something surprising. If you have the CLI configured (or LocalStack running), try this:

```bash
# Create a test bucket (pick a globally unique name)
aws s3 mb s3://my-mental-model-test-$(date +%s)

# Upload a file with what looks like a folder path
echo "hello" > /tmp/test.txt
aws s3 cp /tmp/test.txt s3://my-mental-model-test-XXXXXX/photos/vacation/beach.txt

# Now list the "photos" folder
aws s3 ls s3://my-mental-model-test-XXXXXX/photos/
```

You'll see output like:
```
                           PRE vacation/
```

Now try this — list the bucket *without* the trailing slash:
```bash
aws s3api list-objects-v2 --bucket my-mental-model-test-XXXXXX
```

**What do you notice?** There's only one object. Its key is `photos/vacation/beach.txt`. There's no `photos` object. There's no `vacation` object. The "folders" don't exist.

### Question

If the folders don't exist as real objects, how did `aws s3 ls` show them? And what happens if you try to `cd` into a "folder" or rename it?

### Principle

**S3 has no folders.** It has a flat namespace of keys. The `/` in a key like `photos/vacation/beach.txt` is just a character — no different from `a` or `z`. Tools like the Console and `aws s3 ls` use the `/` as a **delimiter** to *simulate* folders, but it's an illusion. This is why you can't rename a folder in S3 (you'd have to copy every object with the old prefix to a new prefix and delete the originals), and why "moving" files is always a copy + delete.

---

## Concept

### Three types of storage

To understand why S3 works the way it does, you need to know what problem it solves compared to the alternatives.

```mermaid
graph LR
    subgraph Block Storage
        A[Fixed-size blocks<br/>e.g. EBS, hard drives]
    end
    subgraph File Storage
        B[Hierarchical files<br/>e.g. EFS, NFS, your laptop]
    end
    subgraph Object Storage
        C[Flat key-value objects<br/>e.g. S3, GCS]
    end
    A -->|"Mount as disk<br/>Low latency"| D[EC2 instance]
    B -->|"Shared mount<br/>POSIX semantics"| D
    C -->|"HTTP API<br/>Massive scale"| E[Any client anywhere]
```

**Block storage** (e.g. Amazon EBS) works like a raw hard drive. You attach it to one server, format it with a filesystem, and read/write fixed-size blocks. It's fast, but it's tied to one machine.

**File storage** (e.g. Amazon EFS, your laptop's filesystem) organises data in a hierarchy of directories and files. Multiple machines can share it. It supports POSIX operations like rename, append, and lock. But scaling to billions of files is hard.

**Object storage** (e.g. Amazon S3) takes a radically different approach. It throws away the hierarchy, the POSIX semantics, and the block structure. Instead:

- Every piece of data is an **object**
- Every object has a **key** (its name) and lives in a **bucket**
- You interact through an **HTTP API** (PUT, GET, DELETE), not a filesystem
- It scales to virtually unlimited objects with no performance degradation

The trade-off: you can't `append` to an object, you can't `rename` it in place, and there are no locks in the traditional sense. But you get durability, scale, and cost that no filesystem can match.

### When each type wins

| Need | Best fit | Why |
|------|----------|-----|
| Boot disk for a server | Block (EBS) | Needs raw block device, low latency |
| Shared file access for applications | File (EFS) | POSIX semantics, concurrent access |
| Store 10 billion images cheaply | Object (S3) | Scale, durability, cost |
| Data lake for analytics | Object (S3) | Scale, schema-on-read, integration |
| Temporary fast cache | Block (instance store) | Ephemeral, lowest latency |

### The S3 data model

**Bucket:** A container for objects. Globally unique name (no two AWS accounts can use the same bucket name). Created in a specific AWS Region. You can have up to 100 buckets per account by default (soft limit, can be raised).

**Object:** The data itself, plus metadata. An object has:
- **Key** — the full name, e.g. `photos/vacation/beach.txt` (up to 1,024 bytes of UTF-8)
- **Value** — the data (up to 5 TB per object)
- **Metadata** — system metadata (Content-Type, Last-Modified, ETag) plus custom key-value pairs you define
- **Version ID** — if versioning is enabled (covered in Tier 3)

**Key:** Just a string. The `/` is not special to S3 itself — it's a convention that tools use to simulate folders. S3 supports a `delimiter` parameter in LIST requests that lets it group keys by a character (usually `/`), which is how the Console and CLI create the "folder" view.

```mermaid
graph TB
    subgraph "Bucket: my-photos"
        O1["Key: beach.jpg<br/>Size: 2.3 MB<br/>Type: image/jpeg"]
        O2["Key: photos/vacation/sunset.jpg<br/>Size: 4.1 MB<br/>Type: image/jpeg"]
        O3["Key: photos/work/headshot.png<br/>Size: 500 KB<br/>Type: image/png"]
    end
```

All three objects are at the same level. `photos/` and `photos/vacation/` are not real entities.

### Regions and Availability Zones

When you create a bucket, you choose an **AWS Region** (e.g. `us-east-1`, `eu-west-1`). A Region is a geographic location with multiple isolated data centres called **Availability Zones (AZs)**.

**Why it matters:** S3 standard storage automatically replicates your data across **at least 3 AZs** within your chosen Region. This is what gives it its extreme durability. But your data does not automatically leave that Region — if you need data in multiple regions, you configure replication explicitly (covered in Tier 3).

### Durability vs availability

These are two different guarantees, and confusing them is a common mistake.

**Durability** = the probability that your data won't be lost. S3 Standard is designed for **99.999999999% (11 nines) durability.** That means if you store 10 million objects, you'd statistically expect to lose one object every 10,000 years. S3 achieves this by redundantly storing data across multiple AZs.

**Availability** = the probability that you can access your data when you try. S3 Standard is designed for **99.99% availability** — roughly 53 minutes of downtime per year. That's the SLA. In practice, S3 is usually more available than this, but it's not 100%.

| | Durability | Availability |
|---|---|---|
| **Question it answers** | "Will my data still be there?" | "Can I access it right now?" |
| **S3 Standard** | 99.999999999% | 99.99% |
| **What fails look like** | Data permanently gone (extremely rare) | Temporary 503 errors (occasional) |

### Strong read-after-write consistency

Since December 2020, S3 provides **strong read-after-write consistency** for all operations. This means:

- **PUT a new object** → immediately readable (GET returns the new object)
- **Overwrite an object** → immediately returns the new version
- **DELETE an object** → immediately gone (GET returns 404)
- **LIST** → immediately reflects the change

Before 2020, S3 had eventual consistency for overwrites and deletes, which caused subtle bugs. This is no longer the case — you can trust that what you wrote is immediately what you'll read.

---

## Worked example

This lesson is conceptual — the hands-on work is in the inductive discovery above and in lesson 0002. But here's a quick mental exercise:

**Scenario:** You have an object with key `reports/2024/q1/summary.pdf` in bucket `analytics-corp`.

1. **How many "folders" exist?** Zero. There are zero folder objects. The Console will show `reports/`, `2024/`, and `q1/` as virtual folders, but they're not real.

2. **Can you rename `reports/` to `analyses/`?** Not with a single operation. You'd need to copy every object with the prefix `reports/` to `analyses/` (preserving the rest of the key) and then delete the originals. For millions of objects, this is a significant operation.

3. **If the `us-east-1` Region goes down, can you access this object?** No — the data lives in that Region. For cross-region access, you'd need replication (Tier 3).

---

## Common pitfalls

1. **Treating S3 like a filesystem.** You can't append, you can't rename cheaply, there are no hard links, no POSIX permissions, no `mv`. Design for immutable objects.

2. **Confusing durability with availability.** "Eleven nines" means your data won't be lost. It doesn't mean the service will never have a blip.

3. **Assuming folder operations work.** "Delete this folder" in the Console actually deletes every object with that prefix — one at a time. For millions of objects, this can take hours.

4. **Hard-coding `us-east-1`.** Many tutorials default to this region. Your bucket lives where you create it. Be intentional about region choice (latency to users, data residency requirements, pricing).

5. **Bucket name conflicts.** Bucket names are globally unique across all AWS accounts. If someone else already has `my-bucket`, you can't use it.

---

> ✅ **Best part:** S3's flat namespace + HTTP API means it scales infinitely without the bottlenecks that plague hierarchical filesystems. You'll never worry about inode limits, directory size, or disk reshuffling.

> ⚠️ **Caveat:** The "no folders" reality means common filesystem operations (rename, move, append) are either expensive or impossible. You must design your key structure intentionally from day one — changing it later is a migration.

---

## Knowledge check

1. **Your colleague asks: "How many files can I store in an S3 folder?"**
   What's wrong with this question, and what's the correct answer?

2. **An application writes an object to S3 and immediately reads it back. Will it get the new version?**
   (Think about consistency.)

3. **You're choosing between S3 Standard and EBS for storing 500 TB of log files that are queried occasionally by an analytics engine. Which do you choose and why?**
   (This is a judgement question — consider cost, scale, and access pattern.)

4. **What's the maximum size of a single S3 object?**

5. **You stored 10 million objects in S3 Standard. Roughly how many years before you'd expect to lose one?**

<details>
<summary>Answer key</summary>

1. The question is wrong because S3 has no folders. The correct answer: there is no per-folder limit. A bucket can hold an unlimited number of objects. The "folder" is a prefix convention, not a real container.

2. Yes. Since December 2020, S3 provides strong read-after-write consistency. A GET immediately after a PUT returns the new object.

3. **S3 Standard.** 500 TB on EBS would require many volumes across many instances, with complex management. S3 scales to any size with no provisioning, costs ~$0.023/GB/month (vs ~$0.08/GB for EBS gp3), and integrates directly with analytics engines like Athena. The occasional access pattern doesn't justify the cost of always-on block storage.

4. 5 TB (5 terabytes). Objects larger than 5 GB must use multipart upload (covered in Tier 1).

5. ~10,000 years. With 11 nines of durability (99.999999999%), the expected loss rate for 10 million objects is roughly one per 10,000 years.

</details>

---

## Cleanup

This lesson has no AWS resources to clean up. If you created a test bucket in the inductive discovery section, clean it up:

```bash
# Replace with your actual bucket name
aws s3 rb s3://my-mental-model-test-XXXXXX --force
```

The `--force` flag empties the bucket before deleting it.

---

## Going deeper

- [What is Amazon S3?](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Welcome.html) — Official AWS overview
- [Amazon S3 data consistency model](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Welcome.html#ConsistencyModel) — Strong consistency details
- [Cloud storage comparison: object vs block vs file](https://aws.amazon.com/what-is/object-storage/) — AWS explainer
- **Try this next:** In lesson 0002, create your first bucket three ways (Console, CLI, SDK) and round-trip an object to solidify the mental model.
