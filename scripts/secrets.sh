#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "secrets"

header "Secrets and Encryption"

# Secret inventory by type
section 2 "Secret Inventory"
echo ""
secrets_output=$(k_try "secrets" get secrets -A -o json) || { echo "(not accessible)"; exit 0; }
total_secrets=$(echo "$secrets_output" | jq '.items | length')
echo "**${total_secrets} secrets total.**"
echo ""
table_header "Type" "Count"
echo "$secrets_output" | jq -r '.items[].type' | sort | uniq -c | sort -rn | while read -r count stype; do
  table_row "$stype" "$count"
done

# External Secrets Operator
section 2 "External Secrets Operator"
echo ""
eso_pods=$(k_try "ESO pods" get pods -n external-secrets-system --no-headers 2>/dev/null) || eso_pods=""
if [[ -n "$eso_pods" ]]; then
  eso_count=$(echo "$eso_pods" | wc -l | tr -d ' ')
  echo "**ESO deployed: ${eso_count} pods running.**"
  echo ""
  table_header "Pod" "Ready" "Status"
  echo "$eso_pods" | sort | while read -r name ready status _; do
    table_row "$name" "$ready" "$status"
  done
else
  echo "**External Secrets Operator not deployed.**"
fi

# etcd encryption-at-rest indicators
section 2 "etcd Encryption-at-Rest"
echo ""
k0s_config=$(k_try "k0s-config" get configmap -n kube-system k0s-config -o yaml 2>/dev/null) || k0s_config=""
if [[ -n "$k0s_config" ]]; then
  if echo "$k0s_config" | grep -qi "encrypt"; then
    echo "k0s configuration references encryption settings."
  else
    echo "k0s configuration found but **no encryption references detected**."
  fi
else
  echo "**etcd encryption status not verifiable** (no k0s-config ConfigMap or control plane not accessible)."
fi

# Findings
findings_header
if [[ -z "$k0s_config" ]] || ! echo "$k0s_config" | grep -qi "encrypt"; then
  finding "ENC-1" "etcd encryption-at-rest status unverifiable or not enabled" "**High**" "SYS.1.6.A8, APP.4.4.A3"
fi
