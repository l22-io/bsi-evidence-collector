#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "images"

header "Container Images"

pods_json=$(k_try "pods" get pods -A -o json) || { echo "(not accessible)"; exit 0; }

# All images
section 2 "Image Inventory"
echo ""
all_images=$(echo "$pods_json" | jq -r '.items[].spec.containers[].image' | sort -u)
image_count=$(echo "$all_images" | wc -l | tr -d ' ')
echo "**${image_count} unique container images in use.**"

# Registry distribution
section 2 "Registry Distribution"
echo ""
table_header "Registry" "Image Count"
echo "$all_images" | sed 's|/.*||' | sort | uniq -c | sort -rn | while read -r count registry; do
  table_row "$registry" "$count"
done

# :latest or untagged images
section 2 "Images Using :latest or No Tag"
echo ""
latest_images=$(echo "$pods_json" | jq -r '
  .items[] |
  . as $pod |
  .spec.containers[] |
  select(.image | test(":latest$") or (contains(":") | not)) |
  [$pod.metadata.namespace, $pod.metadata.name, .name, .image] | @tsv' | sort -u)
latest_count=$(echo "$latest_images" | grep -c '[^ ]' || true)

if [[ "$latest_count" -gt 0 ]]; then
  table_header "Namespace" "Pod" "Container" "Image"
  echo "$latest_images" | while IFS=$'\t' read -r ns pod container image; do
    table_row "$ns" "$pod" "$container" "$image"
  done
else
  echo "(none found)"
fi
echo ""
echo "**${latest_count} containers use :latest or untagged images.**"

# Findings
findings_header
if [[ "$latest_count" -gt 0 ]]; then
  finding "IMG-1" "${latest_count} images using :latest or no tag in production" "**Critical**" "SYS.1.6.A10"
fi
