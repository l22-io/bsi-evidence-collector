#!/usr/bin/env bash
# collect.sh -- BSI/CIS evidence collection runner
# Usage: ./collect.sh --cluster <name-or-path> [--domain <domain>]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Argument parsing ---
CLUSTER_ARG=""
DOMAIN_ARG=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cluster) CLUSTER_ARG="$2"; shift 2 ;;
    --domain)  DOMAIN_ARG="$2"; shift 2 ;;
    -h|--help)
      echo "Usage: ./collect.sh --cluster <name-or-path> [--domain <domain>]"
      echo ""
      echo "  --cluster   Cluster env file name (looks in clusters/) or absolute path"
      echo "  --domain    Run a single domain script (e.g., pod-security)"
      exit 0
      ;;
    *) echo "Unknown argument: $1"; exit 1 ;;
  esac
done

if [[ -z "$CLUSTER_ARG" ]]; then
  echo "Error: --cluster is required"
  echo "Usage: ./collect.sh --cluster <name-or-path> [--domain <domain>]"
  exit 1
fi

# --- Load cluster env file ---
if [[ -f "$CLUSTER_ARG" ]]; then
  CLUSTER_ENV="$CLUSTER_ARG"
elif [[ -f "${SCRIPT_DIR}/clusters/${CLUSTER_ARG}.env" ]]; then
  CLUSTER_ENV="${SCRIPT_DIR}/clusters/${CLUSTER_ARG}.env"
else
  echo "Error: cluster config not found: $CLUSTER_ARG"
  echo "Tried: $CLUSTER_ARG, ${SCRIPT_DIR}/clusters/${CLUSTER_ARG}.env"
  exit 1
fi

# shellcheck source=/dev/null
source "$CLUSTER_ENV"

# Validate required variables
if [[ -z "${CLUSTER_NAME:-}" || -z "${CLUSTER_CONTEXT:-}" ]]; then
  echo "Error: CLUSTER_NAME and CLUSTER_CONTEXT must be set in $CLUSTER_ENV"
  exit 1
fi

# Export for domain scripts (run as child processes)
export CLUSTER_NAME CLUSTER_CONTEXT
export EXCLUDED_NAMESPACES="${EXCLUDED_NAMESPACES:-}"

# Source shared library
source "${SCRIPT_DIR}/lib/common.sh"

# --- Validate cluster connectivity ---
echo "Connecting to ${CLUSTER_NAME} (context: ${CLUSTER_CONTEXT})..."
if ! k cluster-info > /dev/null 2>&1; then
  echo "Error: cannot connect to cluster. Check KUBECONFIG and context '${CLUSTER_CONTEXT}'."
  exit 1
fi
echo "Connected."

# --- Setup output directory ---
export OUTPUT_DIR="${SCRIPT_DIR}/output/$(date +%Y-%m-%d)"
mkdir -p "$OUTPUT_DIR"

# --- Collect domains ---
DOMAINS=(
  baseline
  namespaces
  pod-security
  rbac
  network
  resources
  kyverno
  images
  secrets
  audit-logging
  tls-ingress
  kubelet
  admission
)

if [[ -n "$DOMAIN_ARG" ]]; then
  DOMAINS=("$DOMAIN_ARG")
fi

PASSED=0
FAILED=0
FAILED_DOMAINS=""

for domain in "${DOMAINS[@]}"; do
  script="${SCRIPT_DIR}/scripts/${domain}.sh"
  if [[ ! -f "$script" ]]; then
    echo "  [SKIP] ${domain} (script not found)"
    continue
  fi
  echo "  [....] ${domain}"
  if bash "$script"; then
    echo -e "\033[1A  [DONE] ${domain}"
    PASSED=$((PASSED + 1))
  else
    echo -e "\033[1A  [FAIL] ${domain}"
    FAILED=$((FAILED + 1))
    FAILED_DOMAINS="${FAILED_DOMAINS} ${domain}"
  fi
done

# --- Summary ---
echo ""
echo "--- Collection Summary ---"
echo "Cluster: ${CLUSTER_NAME}"
echo "Output:  ${OUTPUT_DIR}/"
echo "Passed:  ${PASSED}"
echo "Failed:  ${FAILED}"
if [[ $FAILED -gt 0 ]]; then
  echo "Failed domains:${FAILED_DOMAINS}"
fi
