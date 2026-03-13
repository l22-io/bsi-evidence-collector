#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "rbac"

header "RBAC"

# ClusterRoleBindings
section 2 "ClusterRoleBindings"
echo ""
crb_json=$(k_try "clusterrolebindings" get clusterrolebindings -o json) || { echo "(not accessible)"; exit 0; }

table_header "Name" "ClusterRole" "Subject Kind" "Subject Name" "Subject Namespace"
echo "$crb_json" | jq -r '
  .items[] |
  . as $crb |
  (.subjects // [])[] |
  [
    $crb.metadata.name,
    $crb.roleRef.name,
    .kind,
    .name,
    (.namespace // "--")
  ] | @tsv' | sort | while IFS=$'\t' read -r name role skind sname sns; do
    table_row "$name" "$role" "$skind" "$sname" "$sns"
  done

# Wildcard permissions
section 2 "Overprivileged ClusterRoles"
echo ""
echo "ClusterRoles with wildcard (\`*\`) permissions on apiGroups, resources, or verbs:"
echo ""
cr_json=$(k_try "clusterroles" get clusterroles -o json) || cr_json=""
if [[ -n "$cr_json" ]]; then
  table_header "ClusterRole" "Rule" "apiGroups" "Resources" "Verbs"
  echo "$cr_json" | jq -r '
    .items[] |
    . as $cr |
    (.rules // [])[] |
    select(
      (.apiGroups // [] | any(. == "*")) or
      (.resources // [] | any(. == "*")) or
      (.verbs // [] | any(. == "*"))
    ) |
    [
      $cr.metadata.name,
      "wildcard",
      (.apiGroups // [] | join(",")),
      (.resources // [] | join(",")),
      (.verbs // [] | join(","))
    ] | @tsv' | sort -u | while IFS=$'\t' read -r name rule ag res verbs; do
      table_row "$name" "$rule" "$ag" "$res" "$verbs"
    done
fi

# Service account token secrets
section 2 "Legacy SA Token Secrets"
echo ""
sa_tokens=$(k_try "sa-token-secrets" get secrets -A --field-selector type=kubernetes.io/service-account-token --no-headers 2>/dev/null | wc -l | tr -d ' ') || sa_tokens="N/A"
echo "**${sa_tokens} legacy ServiceAccount token secrets found.**"

# Findings
findings_header
cluster_admin_bindings=$(echo "$crb_json" | jq '[.items[] | select(.roleRef.name == "cluster-admin")] | length')
if [[ "$cluster_admin_bindings" -gt 0 ]]; then
  finding "RBAC-1" "${cluster_admin_bindings} ClusterRoleBindings grant cluster-admin" "**High**" "APP.4.4.A3, APP.4.4.A18"
fi
