#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "audit-logging"

header "Audit Logging"

# API server audit policy
section 2 "Kubernetes API Audit Policy"
echo ""
apiserver_pods=$(k_try "kube-apiserver" get pods -n kube-system -l component=kube-apiserver --no-headers 2>/dev/null) || apiserver_pods=""
if [[ -n "$apiserver_pods" ]]; then
  echo "API server pods found. Checking for audit configuration..."
  audit_flags=$(k_try "kube-apiserver audit flags" get pods -n kube-system -l component=kube-apiserver -o jsonpath='{.items[*].spec.containers[*].command}' | tr ',' '\n' | grep -i audit || true)
  if [[ -n "$audit_flags" ]]; then
    echo "Audit-related flags detected:"
    echo '```'
    echo "$audit_flags"
    echo '```'
  else
    echo "**No audit-related flags found on API server.**"
  fi
else
  echo "**API server pods not visible** (managed control plane or restricted access)."
fi

# Audit-related ConfigMaps
section 2 "Audit-Related ConfigMaps"
echo ""
audit_cms=$(k_try "audit configmaps" get configmaps -A 2>/dev/null | grep -iE 'audit|log' | sort) || audit_cms=""
if [[ -n "$audit_cms" ]]; then
  table_header "Namespace" "ConfigMap" "Data Keys"
  echo "$audit_cms" | while read -r ns name data_count _; do
    table_row "$ns" "$name" "$data_count"
  done
else
  echo "(no audit-related ConfigMaps found)"
fi

# Log collection stack
section 2 "Log Collection Stack"
echo ""
log_ds=$(k_try "log daemonsets" get daemonsets -A --no-headers 2>/dev/null | grep -iE 'fluentd|fluent-bit|filebeat|promtail|vector|loki|alloy' | sort) || log_ds=""
if [[ -n "$log_ds" ]]; then
  table_header "Namespace" "DaemonSet" "Desired" "Ready"
  echo "$log_ds" | while read -r ns name desired _ ready _; do
    table_row "$ns" "$name" "$desired" "$ready"
  done
else
  echo "(no log collection DaemonSets found)"
fi

# Monitoring pods
section 2 "Monitoring Components"
echo ""
for ns in monitoring monitoring-system; do
  mon_pods=$(k get pods -n "$ns" --no-headers 2>/dev/null | sort) || continue
  if [[ -n "$mon_pods" ]]; then
    echo "**Namespace: ${ns}**"
    echo ""
    table_header "Pod" "Ready" "Status"
    echo "$mon_pods" | while read -r name ready status _; do
      table_row "$name" "$ready" "$status"
    done
    echo ""
  fi
done

# Findings
findings_header
if [[ -z "$apiserver_pods" ]]; then
  finding "LOG-1" "No Kubernetes API audit logging configured (control plane not visible)" "**Critical**" "APP.4.4.A16"
elif [[ -z "$audit_flags" ]]; then
  finding "LOG-1" "No Kubernetes API audit logging configured" "**Critical**" "APP.4.4.A16"
fi
