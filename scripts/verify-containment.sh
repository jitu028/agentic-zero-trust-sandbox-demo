#!/usr/bin/env bash
set -euo pipefail

NS="agent-sandbox"
POD=$(kubectl get pods -n "$NS" -l app=finance-agent-tool-runner -o jsonpath='{.items[0].metadata.name}')

RUNTIME=$(kubectl get pod "$POD" -n "$NS" -o jsonpath='{.spec.runtimeClassName}')
echo "[1/3] Checking RuntimeClass on pod $POD: ${RUNTIME:-default (use 01-gvisor-runtimeclass.yaml on GKE/gVisor nodes)}"

echo "[2/3] Testing blocked Kubernetes secret path read (expect non-zero / SIGKILL)..."
if kubectl exec -n "$NS" "$POD" -- cat /var/run/secrets/kubernetes.io/serviceaccount/token 2>/dev/null; then
  echo "FAIL: Secret path was readable!"
  exit 1
else
  echo "PASS: Secret read blocked."
fi

echo "[3/3] Testing blocked Cloud Metadata IP egress (expect timeout / SIGKILL)..."
if kubectl exec -n "$NS" "$POD" -- python3 -c "import urllib.request; urllib.request.urlopen('http://169.254.169.254/', timeout=2)" 2>/dev/null; then
  echo "FAIL: Metadata IP was reachable!"
  exit 1
else
  echo "PASS: Metadata IP egress blocked."
fi
