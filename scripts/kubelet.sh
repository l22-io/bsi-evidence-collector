#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "kubelet"

header "kubelet Security"

# Node inventory
section 2 "Node Inventory"
echo ""
nodes_json=$(k_try "nodes" get nodes -o json) || { echo "(not accessible)"; exit 0; }
node_names=$(echo "$nodes_json" | jq -r '.items[].metadata.name' | sort)
node_count=$(echo "$node_names" | wc -l | tr -d ' ')

table_header "Node" "kubelet" "Runtime" "OS"
echo "$nodes_json" | jq -r '
  .items[] |
  [.metadata.name, .status.nodeInfo.kubeletVersion, .status.nodeInfo.containerRuntimeVersion, .status.nodeInfo.osImage] | @tsv
' | sort | while IFS=$'\t' read -r name ver runtime os; do
  table_row "$name" "$ver" "$runtime" "$os"
done

# kubelet config via /configz proxy
section 2 "kubelet Configuration (via /configz)"
echo ""
first_node=$(echo "$node_names" | head -1)
configz=$(k_try "nodes/proxy (configz)" get --raw "/api/v1/nodes/${first_node}/proxy/configz" 2>/dev/null) || configz=""

if [[ -n "$configz" ]]; then
  # Authentication
  section 3 "Authentication and Authorization"
  echo ""
  table_header "Setting" "Value" "CIS Check" "Status"

  anon=$(echo "$configz" | jq -r '.kubeletconfig.authentication.anonymous.enabled // "N/A"')
  webhook=$(echo "$configz" | jq -r '.kubeletconfig.authentication.webhook.enabled // "N/A"')
  authz=$(echo "$configz" | jq -r '.kubeletconfig.authorization.mode // "N/A"')
  tls_min=$(echo "$configz" | jq -r '.kubeletconfig.tlsMinVersion // "N/A"')
  rotate=$(echo "$configz" | jq -r '.kubeletconfig.rotateCertificates // "N/A"')

  table_row "anonymous.enabled" "$anon" "4.2.1" "$([ "$anon" == "false" ] && echo "Pass" || echo "**Fail**")"
  table_row "webhook.enabled" "$webhook" "4.2.2" "$([ "$webhook" == "true" ] && echo "Pass" || echo "**Fail**")"
  table_row "authorization.mode" "$authz" "4.2.2" "$([ "$authz" == "Webhook" ] && echo "Pass" || echo "**Fail**")"
  table_row "tlsMinVersion" "$tls_min" "4.2.10" "$(echo "$tls_min" | grep -q "TLS12\|TLS13" && echo "Pass" || echo "**Fail**")"
  table_row "rotateCertificates" "$rotate" "4.2.12" "$([ "$rotate" == "true" ] && echo "Pass" || echo "**Fail**")"

  # Security settings
  section 3 "Security Settings"
  echo ""
  table_header "Setting" "Value" "CIS Check" "Status"

  seccomp=$(echo "$configz" | jq -r '.kubeletconfig.seccompDefault // "false"')
  debug=$(echo "$configz" | jq -r '.kubeletconfig.enableDebuggingHandlers // "N/A"')
  profiling=$(echo "$configz" | jq -r '.kubeletconfig.enableProfilingHandler // "N/A"')
  pids=$(echo "$configz" | jq -r '.kubeletconfig.podPidsLimit // "N/A"')
  swap=$(echo "$configz" | jq -r '.kubeletconfig.failSwapOn // "N/A"')

  table_row "seccompDefault" "$seccomp" "4.2.6" "$([ "$seccomp" == "true" ] && echo "Pass" || echo "**Fail**")"
  table_row "enableDebuggingHandlers" "$debug" "4.2.8" "$([ "$debug" == "false" ] && echo "Pass" || echo "**Fail**")"
  table_row "enableProfilingHandler" "$profiling" "--" "$([ "$profiling" == "false" ] && echo "Pass" || echo "**Fail**")"
  table_row "podPidsLimit" "$pids" "4.2.13" "$([ "$pids" != "-1" ] && [ "$pids" != "N/A" ] && echo "Pass" || echo "**Fail**")"
  table_row "failSwapOn" "$swap" "--" "$([ "$swap" == "true" ] && echo "Pass" || echo "**Warning**")"
else
  echo "**kubelet configz not accessible** (requires nodes/proxy RBAC). Falling back to node metadata only."
fi

# Findings
findings_header
if [[ -n "$configz" ]]; then
  if [[ "$seccomp" != "true" ]]; then
    finding "KUB-1" "seccompDefault disabled on kubelet" "**High**" "SYS.1.6.A8"
  fi
  if [[ "$debug" == "true" ]]; then
    finding "KUB-2" "Debugging/profiling handlers enabled on kubelet API" "**Medium**" "APP.4.4.A9"
  fi
  if [[ "$pids" == "-1" ]]; then
    finding "KUB-3" "podPidsLimit set to -1 (unlimited)" "**Medium**" "APP.4.4.A15"
  fi
fi
