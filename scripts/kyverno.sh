#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "kyverno"

header "Kyverno Policy Engine"

# Check if Kyverno is deployed
section 2 "Kyverno Deployment"
echo ""
kyverno_pods=$(k_try "kyverno pods" get pods -n kyverno --no-headers 2>/dev/null) || kyverno_pods=""
if [[ -z "$kyverno_pods" ]]; then
  echo "**Kyverno is not deployed or the kyverno namespace is not accessible.**"
  findings_header
  finding "KYV-0" "Kyverno not deployed or not accessible" "**Critical**" "APP.4.4.A3, APP.4.4.A17"
  exit 0
fi
echo "$kyverno_pods" | wc -l | tr -d ' ' | xargs -I{} echo "**{} Kyverno pods running.**"

# ClusterPolicies
section 2 "ClusterPolicies"
echo ""
cp_json=$(k_try "clusterpolicies" get clusterpolicies -o json) || cp_json=""
if [[ -n "$cp_json" ]]; then
  cp_count=$(echo "$cp_json" | jq '.items | length')
  table_header "Policy" "Mode" "Ready" "Message"
  echo "$cp_json" | jq -r '
    .items[] |
    [
      .metadata.name,
      (.spec.validationFailureAction // "audit"),
      ((.status.conditions // [])[] | select(.type == "Ready") | .status // "Unknown"),
      ((.status.conditions // [])[] | select(.type == "Ready") | .message // "--")
    ] | @tsv' | sort | while IFS=$'\t' read -r name mode ready msg; do
      table_row "$name" "$mode" "$ready" "$msg"
    done
  echo ""
  echo "**${cp_count} ClusterPolicies deployed.**"

  # Count enforce vs audit
  enforce_count=$(echo "$cp_json" | jq '[.items[] | select(.spec.validationFailureAction == "Enforce")] | length')
  audit_count=$(echo "$cp_json" | jq "[.items[] | select(.spec.validationFailureAction != \"Enforce\")] | length")
  echo "**Enforce: ${enforce_count}, Audit: ${audit_count}.**"

  # Ready status
  not_ready=$(echo "$cp_json" | jq '[.items[] | select((.status.conditions // [])[] | select(.type == "Ready" and .status != "True"))] | length')
else
  cp_count=0
  enforce_count=0
  not_ready=0
fi

# Policy violations
section 2 "Policy Violations"
echo ""
violations=$(k_try "policyreports" get policyreports -A -o json 2>/dev/null) || violations=""
if [[ -n "$violations" ]]; then
  fail_count=$(echo "$violations" | jq '[.items[].results // [] | .[] | select(.result == "fail")] | length')
  echo "**${fail_count} policy violations across all namespaces.**"
else
  echo "(PolicyReports not accessible)"
fi

# Findings
findings_header
if [[ "$cp_count" -eq 0 ]]; then
  finding "KYV-1" "No ClusterPolicies deployed" "**Critical**" "APP.4.4.A3, SYS.1.6.A8"
fi
if [[ "${not_ready:-0}" -gt 0 ]]; then
  finding "KYV-2" "${not_ready} policies show Ready=False" "**High**" "APP.4.4.A17"
fi
if [[ "$enforce_count" -eq 0 && "$cp_count" -gt 0 ]]; then
  finding "KYV-3" "Zero policies in enforce mode" "**High**" "APP.4.4.A3"
fi
