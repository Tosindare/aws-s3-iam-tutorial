#!/usr/bin/env python3
"""
Lesson 0002 — Create a bucket, upload, download, and verify using boto3.

Usage:
    python3 first_bucket_sdk.py

Requires: boto3 (pip install boto3)
"""

import boto3
import json
import uuid
import sys


def main():
    region = "us-east-1"
    s3 = boto3.client("s3", region_name=region)

    # Generate a unique bucket name
    suffix = uuid.uuid4().hex[:8]
    bucket_name = f"sdk-demo-{suffix}"

    try:
        # 1. Create the bucket
        s3.create_bucket(Bucket=bucket_name)
        print(f"✅ Bucket '{bucket_name}' created in {region}")

        # 2. Upload an object
        config_data = json.dumps({"app": "s3-tutorial", "version": "1.0"})
        s3.put_object(
            Bucket=bucket_name,
            Key="config/app.json",
            Body=config_data,
            ContentType="application/json",
        )
        print("✅ Object uploaded: config/app.json")

        # 3. Download and verify
        response = s3.get_object(Bucket=bucket_name, Key="config/app.json")
        downloaded = response["Body"].read().decode("utf-8")
        print(f"✅ Downloaded content: {downloaded}")

        assert downloaded == config_data, "Content mismatch!"
        print("✅ Content verified — upload and download match")

        # 4. Inspect metadata
        head = s3.head_object(Bucket=bucket_name, Key="config/app.json")
        print(f"\n📋 Object metadata:")
        print(f"   Content-Type: {head['ContentType']}")
        print(f"   Content-Length: {head['ContentLength']} bytes")
        print(f"   ETag: {head['ETag']}")
        print(f"   Last-Modified: {head['LastModified']}")

        # 5. List objects
        objects = s3.list_objects_v2(Bucket=bucket_name)
        print(f"\n📂 Objects in {bucket_name}:")
        for obj in objects.get("Contents", []):
            print(f"   📄 {obj['Key']} ({obj['Size']} bytes)")

        print(f"\n🧹 To clean up, run:")
        print(f"   aws s3 rb s3://{bucket_name} --force")

    except Exception as e:
        print(f"❌ Error: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
