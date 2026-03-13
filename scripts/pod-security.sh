#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "pod-security"

header "Pod Security"

pods_json=$(k_try "pods" get pods -A -o json) || { echo "(not accessible)"; exit 0; }
total_pods=$(echo "$pods_json" | jq '.items | length')
total_containers=$(echo "$pods_json" | jq '[.items[].spec.containers[]] | length')

section 2 "Overview"
echo ""
echo "**${total_pods} pods, ${total_containers} containers.**"

# Seccomp analysis
section 2 "Seccomp Profiles"
echo ""
no_seccomp=$(echo "$pods_json" | jq '[.items[] | select((.spec.securityContext.seccompProfile // null) == null) | select([.spec.containers[].securityContext.seccompProfile // null] | all(. == null))] | length')
echo "**${no_seccomp}/${total_pods} pods have no seccomp profile (pod or container level).**"

# Privilege escalation
section 2 "Privilege Escalation"
echo ""
no_privesc=$(echo "$pods_json" | jq '[.items[].spec.containers[] | select((.securityContext.allowPrivilegeEscalation // true) == true)] | length')
echo "**${no_privesc}/${total_containers} containers do not block privilege escalation.**"

# Root filesystem
section 2 "Root Filesystem"
echo ""
rw_rootfs=$(echo "$pods_json" | jq '[.items[].spec.containers[] | select((.securityContext.readOnlyRootFilesystem // false) == false)] | length')
echo "**${rw_rootfs}/${total_containers} containers have read-write root filesystem.**"

# runAsNonRoot
section 2 "Run as Non-Root"
echo ""
no_nonroot=$(echo "$pods_json" | jq '[.items[] | select((.spec.securityContext.runAsNonRoot // false) == false) | select([.spec.containers[].securityContext.runAsNonRoot // false] | all(. == false))] | length')
echo "**${no_nonroot}/${total_pods} pods do not enforce runAsNonRoot.**"

# Privileged / hostNetwork / hostPID pods
section 2 "Privileged and Host-Access Pods"
echo ""
table_header "Namespace" "Pod" "Privileged" "hostNetwork" "hostPID"
echo "$pods_json" | jq -r '
  .items[] |
  select(
    (.spec.hostNetwork // false) == true or
    (.spec.hostPID // false) == true or
    ([.spec.containers[].securityContext.privileged // false] | any(. == true))
  ) |
  [
    .metadata.namespace,
    .metadata.name,
    ([.spec.containers[].securityContext.privileged // false] | any(. == true) | tostring),
    ((.spec.hostNetwork // false) | tostring),
    ((.spec.hostPID // false) | tostring)
  ] | @tsv' | sort | while IFS=$'\t' read -r ns pod priv hostnet hostpid; do
    table_row "$ns" "$pod" "$priv" "$hostnet" "$hostpid"
  done

# Findings
findings_header
if [[ "$no_seccomp" -gt 0 ]]; then
  finding "POD-1" "No seccomp profile on ${no_seccomp} pods (${total_containers} containers)" "**Critical**" "SYS.1.6.A8, APP.4.4.A3"
fi
if [[ "$no_privesc" -gt 0 ]]; then
  pct=$((no_privesc * 100 / total_containers))
  finding "POD-2" "Privilege escalation not blocked on ~${pct}% of containers (${no_privesc}/${total_containers})" "**Critical**" "SYS.1.6.A8, APP.4.4.A3"
fi
if [[ "$rw_rootfs" -gt 0 ]]; then
  pct=$((rw_rootfs * 100 / total_containers))
  finding "POD-3" "~${pct}% of containers have read-write root filesystem (${rw_rootfs}/${total_containers})" "**High**" "SYS.1.6.A8"
fi
if [[ "$no_nonroot" -gt 0 ]]; then
  pct=$((no_nonroot * 100 / total_pods))
  finding "POD-4" "~${pct}% of pods don't enforce runAsNonRoot (${no_nonroot}/${total_pods})" "**High**" "SYS.1.6.A8, APP.4.4.A3"
fi
