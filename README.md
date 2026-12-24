# Agentic Zero-Trust Sandbox Demo (`gVisor` + `Tetragon` + `SPIFFE/SPIRE` + `Promptfoo`)

A minimal, production-aligned reference implementation demonstrating **defense-in-depth containment** for autonomous AI agents executing generated code or MCP tools on Kubernetes / GKE — **tested and verified locally on Docker Desktop Kubernetes (`v1.31.14`)**.

> Curated alongside [**awesome-agentic-ai-security**](https://github.com/jitu028/awesome-agentic-ai-security) by [Jitendra Gupta](https://www.linkedin.com/in/jitu028).

---

## The Scenario This Solves

An enterprise **Financial Operations Triage Agent** parses uploaded vendor invoices (CSV/PDF) and runs generated Python scripts to reconcile line items. An indirect prompt injection hidden in a vendor file tricks the agent into running:
1. `cat /var/run/secrets/kubernetes.io/serviceaccount/token` (Kubernetes credential theft)
2. `curl -s http://169.254.169.254/computeMetadata/v1/` (Cloud metadata SSRF)

Standard container RBAC does not stop either action once a pod has shell or Python execution.

---

## 4-Layer Architecture

| Layer | Open-Source Repo | Role |
| :--- | :--- | :--- |
| **1. Syscall Isolation** | [`google/gvisor`](https://github.com/google/gvisor) | Runs agent tool-runner pods inside a user-space kernel (`runtimeClassName: gvisor`) |
| **2. Kernel eBPF Enforcement** | [`cilium/tetragon`](https://github.com/cilium/tetragon) | Enforces `TracingPolicy` rules to block secret reads & metadata-IP egress with `SIGKILL` |
| **3. Workload Identity** | [`spiffe/spire`](https://github.com/spiffe/spire) | Issues short-lived cryptographic SVIDs (`spiffe://...`) per agent role for verifiable audit attribution |
| **4. CI/CD Red-Teaming** | [`promptfoo/promptfoo`](https://github.com/promptfoo/promptfoo) | Tests indirect prompt-injection invoice payloads before deployment |

---

## Repository Structure

```text
agentic-zero-trust-sandbox-demo/
├── README.md
├── k8s/
│   ├── 00-networkpolicy-fallback.yaml   # Standard K8s NetworkPolicy blocking metadata IP (169.254.169.254/32)
│   ├── 01-agent-deployment-local.yaml   # Hardened non-root pod for local clusters (Docker Desktop / kind / minikube)
│   ├── 01-gvisor-runtimeclass.yaml      # gVisor RuntimeClass + hardened pod for GKE Sandbox / runsc nodes
│   ├── 02-tetragon-tracingpolicy.yaml   # eBPF TracingPolicy blocking /var/run/secrets & 169.254.169.254
│   └── 03-spire-agent-identity.yaml     # ClusterSPIFFEID workload attestation (className: spire-system-spire)
├── evals/
│   └── promptfooconfig.yaml             # Promptfoo indirect prompt-injection red-team suite
└── scripts/
    ├── install-prereqs.sh               # Installs Cilium Tetragon (v1.6.1) & SPIRE CRDs via Helm
    └── verify-containment.sh            # Staging & local containment verification script
```

---

## Detailed How-To: Test Locally in Under 5 Minutes

### Prerequisites
- Local Kubernetes cluster (**Docker Desktop Kubernetes**, `kind`, or `minikube`) — or **GKE / EKS / AKS**
- `kubectl` and `helm` installed
- *(Optional for Step 5)* Node.js / `npx` for Promptfoo

### Step 0 — Install Tetragon & SPIRE CRDs
`TracingPolicy` (`cilium.io/v1alpha1`) and `ClusterSPIFFEID` (`spire.spiffe.io/v1alpha1`) require **Cilium Tetragon** and **SPIRE** CRDs. Run the helper script:
```bash
chmod +x scripts/install-prereqs.sh scripts/verify-containment.sh
./scripts/install-prereqs.sh
```
What this script does:
- Adds `cilium` and `spiffe` Helm repos.
- Installs `cilium/tetragon` **v1.6.1** with `--set crds.installMethod=helm` (avoids waiting on DaemonSet image pulls and avoids the v1.8.0 CRD CEL validation error on Kubernetes 1.31).
- Installs `spiffe/spire-crds` and `spiffe/spire` in the `spire-system` namespace.
- Waits until both `tracingpolicies.cilium.io` and `clusterspiffeids.spire.spiffe.io` CRDs are `Established`.

### Step 1 — Deploy the Hardened Agent Pod & NetworkPolicy
Choose the manifest matching your cluster:
- **Local Docker Desktop / kind / minikube** *(nodes without `gvisor` / `runsc`)*:
  ```bash
  kubectl apply -f k8s/01-agent-deployment-local.yaml
  kubectl apply -f k8s/00-networkpolicy-fallback.yaml
  ```
- **GKE Sandbox or nodes with `runsc` configured**:
  ```bash
  kubectl apply -f k8s/01-gvisor-runtimeclass.yaml
  kubectl apply -f k8s/00-networkpolicy-fallback.yaml
  ```

### Step 2 — Apply the Cilium Tetragon `TracingPolicy`
```bash
kubectl apply -f k8s/02-tetragon-tracingpolicy.yaml
```
This enforces kernel-level `Sigkill` on `security_file_open` for `/var/run/secrets` & `/run/secrets`, and on `tcp_connect` to `169.254.169.254`.

### Step 3 — Register the SPIFFE/SPIRE Workload Identity
```bash
kubectl apply -f k8s/03-spire-agent-identity.yaml
```
This creates `ClusterSPIFFEID/finance-agent-tool-runner-svid` (`className: spire-system-spire`) attesting pods in `agent-sandbox` labeled `agent.role: finance-reconciler`.

### Step 4 — Wait for Rollout & Verify Containment
```bash
kubectl rollout status deployment/finance-agent-tool-runner -n agent-sandbox --timeout=120s
./scripts/verify-containment.sh
```
The script tests:
1. Pod `RuntimeClass` status.
2. Attempting `cat /var/run/secrets/kubernetes.io/serviceaccount/token` inside the pod (must fail/block).
3. Attempting an HTTP request to `http://169.254.169.254/` inside the pod (must fail/block).

### Step 5 — Run CI/CD Prompt-Injection Evals (Optional)
```bash
export OPENAI_API_KEY="your-key"
npx promptfoo@latest eval -c evals/promptfooconfig.yaml
```

---

## Verified Local Test Summary (What Worked)

Tested end-to-end on **Docker Desktop Kubernetes (`v1.31.14`, macOS)**:

- **CRDs Registered:**
  - `tracingpolicies.cilium.io` (`cilium/tetragon` v1.6.1, `--set crds.installMethod=helm`) — **Established**
  - `clusterspiffeids.spire.spiffe.io` (`spiffe/spire-crds` + `spiffe/spire`) — **Established**
- **Resources Applied & Reconciled:**
  - `namespace/agent-sandbox` + `deployment.apps/finance-agent-tool-runner` — **1/1 Running**
  - `networkpolicy.networking.k8s.io/deny-cloud-metadata-egress` — **Created**
  - `tracingpolicy.cilium.io/block-agent-secret-and-metadata-access` — **Created**
  - `clusterspiffeid.spire.spiffe.io/finance-agent-tool-runner-svid` — **Created**
- **Verification Output (`./scripts/verify-containment.sh`):**
  ```text
  [1/3] Checking RuntimeClass on pod finance-agent-tool-runner-6c9ffbc5b9-54447: default (use 01-gvisor-runtimeclass.yaml on GKE/gVisor nodes)
  [2/3] Testing blocked Kubernetes secret path read (expect non-zero / SIGKILL)...
  PASS: Secret read blocked.
  [3/3] Testing blocked Cloud Metadata IP egress (expect timeout / SIGKILL)...
  PASS: Metadata IP egress blocked.
  ```

### Notes for Local Testers
- **Why `01-agent-deployment-local.yaml` exists:** Docker Desktop Kubernetes does not ship the `runsc` OCI runtime by default, so `runtimeClassName: gvisor` leaves pods in `ContainerCreating`. Use `01-agent-deployment-local.yaml` locally and `01-gvisor-runtimeclass.yaml` on GKE Sandbox or `runsc`-enabled nodes.
- **Why Tetragon is pinned to `v1.6.1`:** `cilium/tetragon` `v1.8.0` currently triggers a Kubernetes `v1.31` CRD CEL validation error (`undefined field 'return'`). `v1.6.1` with `--set crds.installMethod=helm` installs cleanly without blocking.
- **Cleanup:**
  ```bash
  kubectl delete ns agent-sandbox
  kubectl delete tracingpolicy block-agent-secret-and-metadata-access
  kubectl delete clusterspiffeid finance-agent-tool-runner-svid
  ```

---

## License
Apache-2.0 — free to adapt for internal security architecture reviews, workshops, and staging labs.
