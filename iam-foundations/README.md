# IAM Foundations — Zero to Hero

> **Prerequisites:** 00-setup completed, Tier 0 completed
> **Estimated effort:** 6–8 hours
> **Why now:** IAM is the security backbone of everything you do in AWS. Before you can properly secure S3 (Tier 4), you need to understand how AWS decides who can do what. This module teaches IAM from first principles, using S3 as the playground for every lab.

## What is IAM?

**AWS Identity and Access Management (IAM)** is the service that controls *who* (authentication) can do *what* (authorization) in your AWS account. Every API call — whether from the Console, CLI, SDK, or Terraform — is evaluated by IAM before it's allowed to proceed.

Without understanding IAM, you can't:
- Explain why an `aws s3 cp` command got `AccessDenied`
- Design a secure S3 bucket policy
- Set up cross-account data sharing
- Use roles for Lambda, EC2, or CI/CD pipelines
- Pass an AWS certification exam

This module takes you from "what is a policy?" to "I can design cross-account, least-privilege, MFA-protected access architectures."

## How this connects to S3

Every lab in this module uses S3 as the target service. You're not learning IAM in the abstract — you're learning it by controlling access to buckets and objects. When you reach Tier 4 (Security & Access Control), you'll already have the IAM vocabulary and muscle memory to tackle S3-specific security patterns.

## Lessons

| # | Lesson | What you'll learn |
|---|--------|-------------------|
| IAM-01 | [IAM Mental Model](./lesson-iam01-mental-model/lesson.md) | Authentication vs authorization, principal types, the root user danger |
| IAM-02 | [Users, Groups & Policies](./lesson-iam02-users-groups-policies/lesson.md) | Create users/groups, policy JSON anatomy, managed vs inline policies |
| IAM-03 | [IAM Roles & STS](./lesson-iam03-roles-and-sts/lesson.md) | Roles vs users, trust policies, AssumeRole, temporary credentials |
| IAM-04 | [Least Privilege in Practice](./lesson-iam04-least-privilege/lesson.md) | Permission boundaries, Access Analyzer, Policy Simulator, narrowing wildcards |
| IAM-05 | [Cross-Account Access](./lesson-iam05-cross-account-access/lesson.md) | Resource vs identity policies, cross-account role assumption, org-wide conditions |
| IAM-06 | [MFA, Key Rotation & Best Practices](./lesson-iam06-mfa-keys-best-practices/lesson.md) | MFA enforcement, access key lifecycle, credential reports, security checklist |
| IAM-07 | [IAM Identity Center (SSO)](./lesson-iam07-identity-center/lesson.md) | Workforce identity management, federation, permission sets, S3 Access Grants preview |

## By the end of this module you can…

- Create IAM users, groups, and roles from scratch (Console, CLI, and Terraform)
- Read, write, and debug IAM policy JSON fluently
- Assume an IAM role with STS and use temporary credentials
- Apply the principle of least privilege using Access Analyzer and Policy Simulator
- Set up cross-account S3 access with proper trust policies
- Enforce MFA on sensitive operations
- Explain when to use IAM users vs IAM Identity Center for human access
- Walk into Tier 4 (S3 Security & Access Control) with full confidence
