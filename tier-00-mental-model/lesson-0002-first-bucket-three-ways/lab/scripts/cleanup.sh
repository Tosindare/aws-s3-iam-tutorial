#!/usr/bin/env bash
# Lesson 0002 — Cleanup script
# Removes all demo buckets created during the lesson
#
# Usage: ./cleanup.sh [bucket-name ...]
# If no arguments, attempts to find and remove common demo bucket patterns.

set -euo pipefail

if [ $# -gt 0 ]; then
    # Clean up specific buckets passed as arguments
    for bucket in "$@"; do
        echo "🗑️  Removing s3://${bucket} ..."
        aws s3 rb "s3://${bucket}" --force 2>/dev/null && \
            echo "   ✅ Deleted ${bucket}" || \
            echo "   ⚠️  ${bucket} not found or already deleted"
    done
else
    # Auto-detect demo buckets by prefix pattern
    echo "🔍 Looking for demo buckets (cli-demo-*, sdk-demo-*, console-demo-*, tf-demo-*)..."
    buckets=$(aws s3 ls | awk '{print $3}' | grep -E '^(cli-demo-|sdk-demo-|console-demo-|tf-demo-|my-first-bucket-)' || true)

    if [ -z "$buckets" ]; then
        echo "✅ No demo buckets found. Nothing to clean up."
        exit 0
    fi

    echo "Found these demo buckets:"
    echo "$buckets" | sed 's/^/   /'
    echo ""
    read -p "Delete all of them? (y/N) " confirm
    if [[ "$confirm" =~ ^[Yy]$ ]]; then
        for bucket in $buckets; do
            echo "🗑️  Removing s3://${bucket} ..."
            aws s3 rb "s3://${bucket}" --force
            echo "   ✅ Deleted ${bucket}"
        done
    else
        echo "Aborted."
    fi
fi

echo ""
echo "🔍 Verifying — your remaining buckets:"
aws s3 ls
