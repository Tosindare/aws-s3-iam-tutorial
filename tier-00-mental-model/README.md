# Tier 0 — Mental Model & First Contact

> **Competency focus:** Data model fluency
> **Estimated effort:** 2–3 hours
> **Prerequisites:** 00-setup completed (budget alarm active, CLI configured)

## What this tier is about

Before you touch a single S3 API, you need the right mental model. Most people think of S3 as "a file system in the cloud" — this is wrong, and the misconception causes real bugs and design mistakes later.

This tier gives you the foundational understanding of *what S3 actually is*, how it differs from filesystems and block storage, and lets you create and interact with your first bucket three different ways.

## Spaced recall (skip if this is your first tier)

Before starting, take 2 minutes to recall the key principles from the prior tier. Write your recall in `PROGRESS.md`.

## Lessons

| # | Lesson | What you'll learn |
|---|--------|-------------------|
| 0001 | [Object Storage Mental Model](./lesson-0001-object-storage-mental-model/lesson.md) | Object vs block vs file storage, the S3 data model, regions, durability vs availability |
| 0002 | [First Bucket Three Ways](./lesson-0002-first-bucket-three-ways/lesson.md) | Create a bucket and round-trip an object via Console, CLI, SDK, and Terraform |

## By the end of this tier you can…

- Explain why S3 is not a filesystem and what "flat namespace with prefix illusion" means
- Describe the S3 data model: buckets, objects, keys, metadata
- Reason about durability (eleven 9s) vs availability and when each matters
- Create a bucket and upload/download objects via Console, CLI, and SDK
- Identify the three ways to talk to S3 and when each is appropriate
