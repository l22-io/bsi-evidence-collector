#!/usr/bin/env bash
# lib/common.sh -- shared functions for BSI evidence collection scripts
# Sourced by all domain scripts and collect.sh

set -euo pipefail

# --- kubectl wrapper ---
# Uses CLUSTER_CONTEXT from env file. All cluster access goes through this.
# Unlike k_try, stderr is captured and discarded. Use for commands
# where you handle errors yourself (e.g., inside conditionals).
k() {
  kubectl --context="${CLUSTER_CONTEXT}" "$@" 2>/dev/null
}

# Attempt a kubectl command with proper error classification:
#   Category 1 (connectivity): handled by collect.sh preflight, not here
#   Category 2 (RBAC denial): logs "Access denied" notice, returns 1
#   Category 3 (unexpected): logs stderr in output, returns 1
k_try() {
  local resource="$1"; shift
  local result stderr_output
  stderr_output=$(mktemp)
  if result=$(kubectl --context="${CLUSTER_CONTEXT}" "$@" 2>"$stderr_output"); then
    rm -f "$stderr_output"
    echo "$result"
    return 0
  fi
  local err
  err=$(<"$stderr_output")
  rm -f "$stderr_output"
  echo ""
  if echo "$err" | grep -qiE 'forbidden|unauthorized|cannot list|cannot get'; then
    echo "> **Access denied:** \`${resource}\` -- ${err}"
  else
    echo "> **Error collecting** \`${resource}\`: ${err}"
  fi
  echo ""
  return 1
}

# --- Markdown formatting ---

header() {
  local domain="$1"
  echo "# ${domain} - ${CLUSTER_NAME}"
}

section() {
  local level="${1}"   # 2 or 3
  local title="${2}"
  local prefix
  prefix=$(printf '#%.0s' $(seq 1 "$level"))
  echo ""
  echo "${prefix} ${title}"
}

table_header() {
  # Usage: table_header "Col1" "Col2" "Col3"
  local header_row=""
  local separator_row=""
  for col in "$@"; do
    header_row="${header_row}| ${col} "
    separator_row="${separator_row}|---"
  done
  echo "${header_row}|"
  echo "${separator_row}|"
}

table_row() {
  # Usage: table_row "val1" "val2" "val3"
  local row=""
  for val in "$@"; do
    row="${row}| ${val} "
  done
  echo "${row}|"
}

finding() {
  # Usage: finding "ID" "Description" "Severity" "BSI Ref"
  table_row "$1" "$2" "$3" "$4"
}

# --- Namespace classification ---

# Known system namespace prefixes/names. Workload = everything else.
SYSTEM_NAMESPACES_PATTERN="^(kube-system|kube-public|kube-node-lease|default|cert-manager|cilium.*|ingress-.*|kyverno|monitoring-.*|eraser-.*|external-secrets-.*|snapshot-.*|velero-.*|k0s-.*)$"

classify_namespace() {
  local ns="$1"
  if echo "$ns" | grep -qE "${SYSTEM_NAMESPACES_PATTERN}"; then
    echo "system"
  else
    echo "workload"
  fi
}

all_namespaces() {
  k get namespaces -o jsonpath='{.items[*].metadata.name}' | tr ' ' '\n' | sort
}

workload_namespaces() {
  local ns
  for ns in $(all_namespaces); do
    # Skip excluded namespaces
    if [[ -n "${EXCLUDED_NAMESPACES:-}" ]] && echo "${EXCLUDED_NAMESPACES}" | grep -qw "$ns"; then
      continue
    fi
    if [[ "$(classify_namespace "$ns")" == "workload" ]]; then
      echo "$ns"
    fi
  done
}

system_namespaces() {
  local ns
  for ns in $(all_namespaces); do
    if [[ "$(classify_namespace "$ns")" == "system" ]]; then
      echo "$ns"
    fi
  done
}

# --- Output helpers ---

write_output() {
  # Redirect stdout of the calling script to the output file.
  # Usage: write_output "domain-name"
  local domain="$1"
  exec > "${OUTPUT_DIR}/${domain}.md"
}

findings_header() {
  section 2 "Findings"
  echo ""
  table_header "ID" "Finding" "Severity" "BSI Ref"
}
