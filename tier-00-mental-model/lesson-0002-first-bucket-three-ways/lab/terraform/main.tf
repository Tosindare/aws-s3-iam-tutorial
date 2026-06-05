# Lesson 0002 — First Bucket via Terraform
# Creates a simple S3 bucket to demonstrate IaC

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Generate a random suffix so the bucket name is globally unique
resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "first_bucket" {
  bucket = "tf-demo-${random_id.suffix.hex}"

  tags = {
    Project = "s3-zero-to-hero"
    Tier    = "0"
    Lesson  = "0002"
  }
}

# Upload a sample object
resource "aws_s3_object" "sample_config" {
  bucket       = aws_s3_bucket.first_bucket.id
  key          = "config/app.json"
  content      = jsonencode({ app = "s3-tutorial", version = "1.0" })
  content_type = "application/json"
}

output "bucket_name" {
  value       = aws_s3_bucket.first_bucket.id
  description = "Name of the bucket created by Terraform"
}

output "object_key" {
  value       = aws_s3_object.sample_config.key
  description = "Key of the sample object uploaded"
}

variable "aws_region" {
  description = "AWS region to create the bucket in"
  type        = string
  default     = "us-east-1"
}
