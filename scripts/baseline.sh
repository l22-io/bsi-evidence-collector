#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "baseline"

header "Cluster Baseline"

# Kubernetes version
section 2 "Kubernetes Version"
echo ""
k_try "server version" version --short || true

# Node inventory
section 2 "Node Inventory"
echo ""
nodes_json=$(k_try "nodes" get nodes -o json) || { echo "(not accessible)"; exit 0; }
node_count=$(echo "$nodes_json" | jq '.items | length')
echo "**${node_count} nodes total.**"
echo ""
table_header "Node" "Roles" "Version" "OS" "Container Runtime"
echo "$nodes_json" | jq -r '
  .items[] |
  [
    .metadata.name,
    ((.metadata.labels // {}) | to_entries | map(select(.key | startswith("node-role.kubernetes.io/"))) | map(.key | ltrimstr("node-role.kubernetes.io/")) | if length == 0 then "<none>" else join(",") end),
    .status.nodeInfo.kubeletVersion,
    .status.nodeInfo.osImage,
    .status.nodeInfo.containerRuntimeVersion
  ] | @tsv' | sort | while IFS=$'\t' read -r name roles version os runtime; do
    table_row "$name" "$roles" "$version" "$os" "$runtime"
  done

# CRD summary
section 2 "Custom Resource Definitions"
echo ""
crd_count=$(k_try "crds" get crds --no-headers 2>/dev/null | wc -l | tr -d ' ') || crd_count="N/A"
echo "**${crd_count} CRDs installed.**"
echo ""
if [[ "$crd_count" != "N/A" && "$crd_count" -gt 0 ]]; then
  table_header "Group" "Count"
  k get crds -o jsonpath='{.items[*].spec.group}' | tr ' ' '\n' | sort | uniq -c | sort -rn | while read -r count group; do
    table_row "$group" "$count"
  done
fi

# Namespace count
section 2 "Namespaces"
echo ""
ns_count=$(all_namespaces | wc -l | tr -d ' ')
workload_count=$(workload_namespaces | wc -l | tr -d ' ')
system_count=$(system_namespaces | wc -l | tr -d ' ')
echo "**${ns_count} namespaces** (${workload_count} workload, ${system_count} system)."
