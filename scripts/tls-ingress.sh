#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${SCRIPT_DIR}/lib/common.sh"

write_output "tls-ingress"

header "TLS and Ingress"

# Ingress classes
section 2 "Ingress Classes"
echo ""
ic_output=$(k_try "ingressclasses" get ingressclasses --no-headers) || ic_output=""
if [[ -n "$ic_output" ]]; then
  table_header "Name" "Controller"
  echo "$ic_output" | sort | while read -r name controller _; do
    table_row "$name" "$controller"
  done
else
  echo "(no IngressClasses found)"
fi

# Ingress inventory
section 2 "Ingress Inventory"
echo ""
ing_json=$(k_try "ingresses" get ingress -A -o json) || { echo "(not accessible)"; exit 0; }
ing_count=$(echo "$ing_json" | jq '.items | length')

table_header "Namespace" "Name" "Class" "TLS Secret" "Hosts"
echo "$ing_json" | jq -r '
  .items[] |
  [
    .metadata.namespace,
    .metadata.name,
    (.spec.ingressClassName // "--"),
    ((.spec.tls // [])[0].secretName // "--"),
    ([(.spec.tls // [])[].hosts // [] | .[]] | join(","))
  ] | @tsv' | sort | while IFS=$'\t' read -r ns name class tls hosts; do
    table_row "$ns" "$name" "$class" "$tls" "$hosts"
  done
echo ""
tls_count=$(echo "$ing_json" | jq '[.items[] | select((.spec.tls // []) | length > 0)] | length')
echo "**${ing_count} ingresses total, ${tls_count} with TLS configured.**"

# cert-manager
section 2 "cert-manager"
echo ""
cm_pods=$(k_try "cert-manager" get pods -n cert-manager --no-headers 2>/dev/null) || cm_pods=""
if [[ -n "$cm_pods" ]]; then
  echo "$(echo "$cm_pods" | wc -l | tr -d ' ') cert-manager pods running."
  echo ""
  issuers=$(k_try "clusterissuers" get clusterissuers --no-headers 2>/dev/null) || issuers=""
  if [[ -n "$issuers" ]]; then
    section 3 "ClusterIssuers"
    echo ""
    table_header "Name" "Ready"
    echo "$issuers" | sort | while read -r name ready _; do
      table_row "$name" "$ready"
    done
  fi
  echo ""
  cert_count=$(k_try "certificates" get certificates -A --no-headers 2>/dev/null | wc -l | tr -d ' ') || cert_count="N/A"
  echo "**${cert_count} Certificate resources across all namespaces.**"
else
  echo "**cert-manager not deployed.**"
fi

# Ingress controller ConfigMap check
section 2 "Ingress Controller Configuration"
echo ""
echo "Checking for ingress-nginx controller ConfigMaps with explicit settings..."
echo ""
ing_cms=$(k_try "ingress configmaps" get configmaps -A --no-headers 2>/dev/null | grep "ingress-nginx" | sort) || ing_cms=""
if [[ -n "$ing_cms" ]]; then
  table_header "Namespace" "ConfigMap" "Data Keys"
  echo "$ing_cms" | while read -r ns name data_count _; do
    table_row "$ns" "$name" "$data_count"
    if [[ "$data_count" == "0" ]]; then
      echo ""
      echo "> **Warning:** ConfigMap \`${ns}/${name}\` has no data -- relying on compiled-in defaults for TLS, ciphers, and headers."
    fi
  done
else
  echo "(no ingress-nginx controller ConfigMaps found)"
fi

# Findings
findings_header
empty_cms=$(echo "$ing_cms" | awk '$3 == 0' | wc -l | tr -d ' ')
if [[ "${empty_cms:-0}" -gt 0 ]]; then
  finding "TLS-1" "Ingress controller ConfigMaps empty; no explicit TLS/cipher/header hardening" "**High**" "SYS.1.6.A8, APP.4.4.A9"
fi
