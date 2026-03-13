#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "admission"

header "Admission Controllers"

# ValidatingWebhookConfigurations
section 2 "ValidatingWebhookConfigurations"
echo ""
vwc_json=$(k_try "validatingwebhookconfigurations" get validatingwebhookconfigurations -o json) || vwc_json=""
if [[ -n "$vwc_json" ]]; then
  vwc_count=$(echo "$vwc_json" | jq '.items | length')
  table_header "Name" "Webhooks" "Failure Policy" "Resources"
  echo "$vwc_json" | jq -r '
    .items[] |
    . as $vwc |
    [
      .metadata.name,
      (.webhooks | length | tostring),
      ((.webhooks // [])[0].failurePolicy // "--"),
      ([(.webhooks // [])[].rules // [] | .[] | .resources // [] | .[]] | unique | join(","))
    ] | @tsv' | sort | while IFS=$'\t' read -r name count fp resources; do
      table_row "$name" "$count" "$fp" "$resources"
    done
  echo ""
  echo "**${vwc_count} ValidatingWebhookConfigurations.**"
else
  echo "(not accessible)"
fi

# MutatingWebhookConfigurations
section 2 "MutatingWebhookConfigurations"
echo ""
mwc_json=$(k_try "mutatingwebhookconfigurations" get mutatingwebhookconfigurations -o json) || mwc_json=""
if [[ -n "$mwc_json" ]]; then
  mwc_count=$(echo "$mwc_json" | jq '.items | length')
  table_header "Name" "Webhooks" "Failure Policy" "Resources"
  echo "$mwc_json" | jq -r '
    .items[] |
    . as $mwc |
    [
      .metadata.name,
      (.webhooks | length | tostring),
      ((.webhooks // [])[0].failurePolicy // "--"),
      ([(.webhooks // [])[].rules // [] | .[] | .resources // [] | .[]] | unique | join(","))
    ] | @tsv' | sort | while IFS=$'\t' read -r name count fp resources; do
      table_row "$name" "$count" "$fp" "$resources"
    done
  echo ""
  echo "**${mwc_count} MutatingWebhookConfigurations.**"

  # Check for empty webhook configs
  empty_mwc=$(echo "$mwc_json" | jq '[.items[] | select((.webhooks // []) | length == 0)] | length')
else
  echo "(not accessible)"
  empty_mwc=0
fi

# Findings
findings_header
finding "ADM-1" "PSA labels: see namespaces.sh output for PSA coverage" "ref" "APP.4.4.A3"
if [[ "${empty_mwc:-0}" -gt 0 ]]; then
  finding "ADM-2" "${empty_mwc} MutatingWebhookConfigurations have 0 webhook entries" "**High**" "APP.4.4.A3, APP.4.4.A17"
fi
