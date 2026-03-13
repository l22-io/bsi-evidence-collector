#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "namespaces"

header "Namespace Inventory"

# Namespace listing with PSA labels
section 2 "Namespaces and PSA Labels"
echo ""

ns_json=$(k_try "namespaces" get namespaces -o json) || { echo "(not accessible)"; exit 0; }
ns_count=$(echo "$ns_json" | jq '.items | length')

table_header "Namespace" "Type" "PSA Enforce" "PSA Warn" "PSA Audit"
psa_configured=0
while IFS=$'\t' read -r name enforce warn audit; do
    ns_type=$(classify_namespace "$name")
    table_row "$name" "$ns_type" "$enforce" "$warn" "$audit"
    if [[ "$enforce" != "--" || "$warn" != "--" || "$audit" != "--" ]]; then
      psa_configured=$((psa_configured + 1))
    fi
done < <(echo "$ns_json" | jq -r '
  .items[] |
  [
    .metadata.name,
    (.metadata.labels["pod-security.kubernetes.io/enforce"] // "--"),
    (.metadata.labels["pod-security.kubernetes.io/warn"] // "--"),
    (.metadata.labels["pod-security.kubernetes.io/audit"] // "--")
  ] | @tsv' | sort)

echo ""
echo "**${psa_configured}/${ns_count} namespaces have PSA labels configured.**"

# Stale/empty namespaces
section 2 "Potentially Stale Namespaces"
echo ""
table_header "Namespace" "Pods" "Observation"
for ns in $(all_namespaces); do
  pod_count=$(k get pods -n "$ns" --no-headers 2>/dev/null | wc -l | tr -d ' ')
  deploy_count=$(k get deployments -n "$ns" --no-headers 2>/dev/null | wc -l | tr -d ' ')
  if [[ "$pod_count" -eq 0 && "$deploy_count" -eq 0 ]]; then
    table_row "$ns" "$pod_count" "Empty -- no pods or deployments"
  fi
done

# Findings
findings_header
if [[ "$psa_configured" -eq 0 ]]; then
  finding "NS-1" "No PSA labels on any namespace (0/${ns_count})" "**High**" "APP.4.4.A3"
fi
