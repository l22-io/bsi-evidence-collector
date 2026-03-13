#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "resources"

header "Resource Controls"

ns_count=$(all_namespaces | wc -l | tr -d ' ')

# ResourceQuota
section 2 "ResourceQuota"
echo ""
rq_output=$(k_try "resourcequotas" get resourcequota -A --no-headers) || rq_output=""
rq_count=$(echo "$rq_output" | grep -c '[^ ]' || true)

table_header "Namespace" "Quota Name" "Hard Limits"
if [[ "$rq_count" -gt 0 ]]; then
  echo "$rq_output" | sort | while read -r ns name _ limits _; do
    table_row "$ns" "$name" "$limits"
  done
else
  table_row "(none found)" "" ""
fi
echo ""
echo "**${rq_count} namespaces have ResourceQuota configured.**"

# LimitRange
section 2 "LimitRange"
echo ""
lr_output=$(k_try "limitranges" get limitrange -A -o json) || lr_output=""
lr_count=0
if [[ -n "$lr_output" ]]; then
  lr_count=$(echo "$lr_output" | jq '.items | length')
fi

table_header "Namespace" "LimitRange Name" "Type" "Default CPU" "Default Memory"
if [[ "$lr_count" -gt 0 ]]; then
  echo "$lr_output" | jq -r '
    .items[] |
    .metadata.namespace as $ns |
    .metadata.name as $name |
    .spec.limits[] |
    [$ns, $name, .type, (.default.cpu // "--"), (.default.memory // "--")] | @tsv' | sort | while IFS=$'\t' read -r ns name type cpu mem; do
    table_row "$ns" "$name" "$type" "$cpu" "$mem"
  done
else
  table_row "(none found)" "" "" "" ""
fi
echo ""
echo "**${lr_count} namespaces have LimitRange configured.**"

# Findings
findings_header
if [[ "$rq_count" -eq 0 ]]; then
  finding "RES-1" "No ResourceQuota in any namespace (0/${ns_count})" "**Critical**" "APP.4.4.A15, APP.4.4.A18"
fi
if [[ "$lr_count" -eq 0 ]]; then
  finding "RES-2" "No LimitRange in any namespace (0/${ns_count})" "**Critical**" "APP.4.4.A15"
fi
