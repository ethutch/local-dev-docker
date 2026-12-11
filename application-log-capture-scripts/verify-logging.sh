#!/usr/bin/env bash
set -euo pipefail

echo "=== Loki and Alloy workloads (namespace default) ==="
kubectl -n default get pods -o wide | grep -E '(^NAME|loki|alloy)' || true

echo
echo "=== Services ==="
kubectl -n default get services | grep -E '(^NAME|loki|alloy)' || true

echo
echo "=== Persistent volume claims ==="
kubectl -n default get pvc

echo
echo "=== Loki readiness through Docker Desktop NodePort ==="
if command -v curl >/dev/null 2>&1; then
  curl --fail --show-error --silent http://localhost:31000/ready
  echo
else
  echo "curl not installed; skip HTTP readiness test."
fi

echo
echo "=== Recent Alloy logs ==="
kubectl -n default logs -l app.kubernetes.io/instance=alloy \
  --all-containers=true --tail=40 || true

echo
echo "If Loki is ready but Grafana shows no logs, confirm its Loki datasource URL:"
echo "  http://host.docker.internal:31000"
