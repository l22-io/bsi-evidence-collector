#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "network"

header "Network Policies"

# NetworkPolicy inventory
section 2 "NetworkPolicy Coverage"
echo ""

all_ns=$(all_namespaces)
ns_count=$(echo "$all_ns" | wc -l | tr -d ' ')

np_json=$(k_try "networkpolicies" get networkpolicies -A -o json) || { echo "(not accessible)"; exit 0; }
total_np=$(echo "$np_json" | jq '.items | length')

table_header "Namespace" "NetworkPolicy Count" "Type"
ns_with_np=0
ns_without_np=0

for ns in $all_ns; do
  np_count=$(echo "$np_json" | jq --arg ns "$ns" '[.items[] | select(.metadata.namespace == $ns)] | length')
  ns_type=$(classify_namespace "$ns")
  if [[ "$np_count" -gt 0 ]]; then
    table_row "$ns" "$np_count" "$ns_type"
    ns_with_np=$((ns_with_np + 1))
  else
    table_row "$ns" "0" "$ns_type"
    ns_without_np=$((ns_without_np + 1))
  fi
done

echo ""
echo "**${total_np} NetworkPolicies across ${ns_with_np}/${ns_count} namespaces. ${ns_without_np} namespaces have zero.**"

# Default-deny check
section 2 "Default-Deny Analysis"
echo ""
deny_count=0
for ns in $all_ns; do
  has_deny=$(echo "$np_json" | jq --arg ns "$ns" '[.items[] | select(.metadata.namespace == $ns) | select(.spec.podSelector == {} or .spec.podSelector == null) | select((.spec.ingress // []) | length == 0)] | length')
  if [[ "$has_deny" -gt 0 ]]; then
    deny_count=$((deny_count + 1))
  fi
done
echo "**${deny_count}/${ns_count} namespaces have a default-deny NetworkPolicy.**"

# Findings
findings_header
if [[ "$deny_count" -eq 0 ]]; then
  finding "NET-1" "No default-deny NetworkPolicy in any namespace" "**Critical**" "APP.4.4.A5, APP.4.4.A18"
fi
if [[ "$ns_without_np" -gt 0 ]]; then
  finding "NET-2" "${ns_without_np} of ${ns_count} namespaces have zero NetworkPolicies" "**High**" "APP.4.4.A5"
fi
