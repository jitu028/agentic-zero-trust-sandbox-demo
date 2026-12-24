#!/usr/bin/env bash
set -euo pipefail

echo "[1/4] Adding Helm repositories (cilium & spiffe)..."
helm repo add cilium https://helm.cilium.io >/dev/null 2>&1 || true
helm repo add spiffe https://spiffe.github.io/helm-charts-hardened/ >/dev/null 2>&1 || true
helm repo update

echo "[2/4] Installing Cilium Tetragon (v1.6.1) with Helm-managed CRDs..."
helm upgrade --install tetragon cilium/tetragon \
  --version 1.6.1 \
  --namespace kube-system \
  --set crds.installMethod=helm

echo "[3/4] Installing SPIRE CRDs & SPIRE Server/Agent..."
helm upgrade --install spire-crds spiffe/spire-crds \
  --namespace spire-system \
  --create-namespace

helm upgrade --install spire spiffe/spire \
  --namespace spire-system

echo "[4/4] Waiting for CRDs to be registered..."
kubectl wait --for=condition=Established crd/tracingpolicies.cilium.io --timeout=90s
kubectl wait --for=condition=Established crd/clusterspiffeids.spire.spiffe.io --timeout=90s

echo ""
echo "CRDs are ready! You can now apply k8s/02-tetragon-tracingpolicy.yaml and k8s/03-spire-agent-identity.yaml."
