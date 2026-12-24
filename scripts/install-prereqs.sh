#!/usr/bin/env bash
set -euo pipefail

echo "[1/4] Adding Helm repositories (cilium & spiffe)..."
helm repo add cilium https://helm.cilium.io >/dev/null 2>&1 || true
helm repo add spiffe https://spiffe.github.io/helm-charts-hardened/ >/dev/null 2>&1 || true
helm repo update

echo "[2/4] Installing Cilium Tetragon (for TracingPolicy CRD)..."
helm upgrade --install tetragon cilium/tetragon \
  --namespace kube-system \
  --wait

echo "[3/4] Installing SPIRE CRDs & SPIRE Server/Agent (for ClusterSPIFFEID CRD)..."
helm upgrade --install spire-crds spiffe/spire-crds \
  --namespace spire-system \
  --create-namespace \
  --wait

helm upgrade --install spire spiffe/spire \
  --namespace spire-system \
  --wait

echo "[4/4] Verifying CRDs are registered..."
kubectl wait --for=condition=Established crd/tracingpolicies.cilium.io --timeout=60s
kubectl wait --for=condition=Established crd/clusterspiffeids.spire.spiffe.io --timeout=60s

echo "Prerequisites installed! You can now apply k8s/02-tetragon-tracingpolicy.yaml and k8s/03-spire-agent-identity.yaml."
