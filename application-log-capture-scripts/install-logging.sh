#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"

command -v kubectl >/dev/null 2>&1 || { echo "ERROR: kubectl is required." >&2; exit 1; }
command -v helm >/dev/null 2>&1 || { echo "ERROR: Helm 3 is required." >&2; exit 1; }

CONTEXT="$(kubectl config current-context)"
echo "Kubernetes context: ${CONTEXT}"
echo "Target namespace: default"

kubectl get namespace default >/dev/null

# Loki's chart will create a PVC. Require an actual default StorageClass so
# the claim does not silently remain Pending.
if ! kubectl get storageclass -o jsonpath='{range .items[*]}{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}{"\n"}{end}' | grep -qx 'true'; then
  echo "ERROR: No default Kubernetes StorageClass is configured." >&2
  echo "Run: kubectl get storageclass" >&2
  echo "Do not install Loki until a usable default StorageClass exists." >&2
  exit 1
fi

echo
echo "Adding/updating Helm repositories..."
helm repo add grafana-community https://grafana-community.github.io/helm-charts --force-update
helm repo add grafana https://grafana.github.io/helm-charts --force-update
helm repo update

echo
echo "Installing/upgrading Loki in namespace default..."
helm upgrade --install loki grafana-community/loki \
  --namespace default \
  --values "${ROOT_DIR}/loki/values.yaml" \
  --wait --timeout 10m

echo
echo "Installing/upgrading Alloy in namespace default..."
helm upgrade --install alloy grafana/alloy \
  --namespace default \
  --values "${ROOT_DIR}/alloy/values.yaml" \
  --wait --timeout 10m

echo
echo "Install commands completed. Run scripts/verify-logging.sh next."
