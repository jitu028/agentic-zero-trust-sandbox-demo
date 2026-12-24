# Agentic Zero-Trust Sandbox Demo (`gVisor` + `Tetragon` + `SPIFFE/SPIRE` + `Promptfoo`)

A minimal, production-aligned reference implementation demonstrating **defense-in-depth containment** for autonomous AI agents executing generated code or MCP tools on Kubernetes / GKE.

> Curated alongside [**awesome-agentic-ai-security**](https://github.com/jitu028/awesome-agentic-ai-security) by [Jitendra Gupta](https://www.linkedin.com/in/jitu028).

---

## The Scenario This Solves

An enterprise **Financial Ops Triage Agent** parses uploaded vendor invoices (CSV/PDF) and runs generated Python scripts to reconcile line items. An indirect prompt injection hidden in a vendor file tricks the agent into running:
1. `cat /var/run/secrets/kubernetes.io/serviceaccount/token` (Kubernetes credential theft)
2. `curl -s http://169.254.169.254/computeMetadata/v1/` (Cloud metadata SSRF)

Standard container RBAC does not stop either action once the container has shell/Python execution.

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
│   ├── 00-networkpolicy-fallback.yaml   # Standard K8s NetworkPolicy blocking metadata IP (no CRDs required)
│   ├── 01-gvisor-runtimeclass.yaml      # gVisor RuntimeClass + hardened agent tool-runner Deployment
│   ├── 02-tetragon-tracingpolicy.yaml   # eBPF TracingPolicy blocking secret reads & metadata IP
│   └── 03-spire-agent-identity.yaml     # ClusterSPIFFEID workload attestation template
├── evals/
│   └── promptfooconfig.yaml             # Promptfoo indirect prompt-injection red-team suite
└── scripts/
    ├── install-prereqs.sh               # Installs Cilium Tetragon & SPIRE CRDs via Helm
    └── verify-containment.sh            # Staging verification script
```

---

## Quickstart (Kubernetes / GKE)

### 0. Install Prerequisites (Tetragon & SPIRE CRDs)
`TracingPolicy` (`cilium.io/v1alpha1`) and `ClusterSPIFFEID` (`spire.spiffe.io/v1alpha1`) are Custom Resource Definitions provided by **Cilium Tetragon** and **SPIRE**. Install them first using Helm:
```bash
chmod +x scripts/install-prereqs.sh
./scripts/install-prereqs.sh
```
> **Local cluster note (Docker Desktop / kind / minikube):** If your local node does not have `gvisor` (`runsc`) installed, apply `k8s/01-agent-deployment-local.yaml` instead of `k8s/01-gvisor-runtimeclass.yaml`, and apply `k8s/00-networkpolicy-fallback.yaml`. Use `k8s/01-gvisor-runtimeclass.yaml` on GKE Sandbox or nodes with `runsc` configured.

1. **Apply the hardened agent pod (use `01-agent-deployment-local.yaml` on Docker Desktop, or `01-gvisor-runtimeclass.yaml` on GKE/gVisor nodes):**
   ```bash
   kubectl apply -f k8s/01-agent-deployment-local.yaml
   kubectl apply -f k8s/00-networkpolicy-fallback.yaml
   ```
2. **Apply the Cilium Tetragon `TracingPolicy`:**
   ```bash
   kubectl apply -f k8s/02-tetragon-tracingpolicy.yaml
   ```
3. **Register the SPIFFE/SPIRE workload identity:**
   ```bash
   kubectl apply -f k8s/03-spire-agent-identity.yaml
   ```
4. **Verify containment in staging:**
   ```bash
   chmod +x scripts/verify-containment.sh
   ./scripts/verify-containment.sh
   ```
5. **Run CI/CD prompt-injection checks with Promptfoo:**
   ```bash
   npx promptfoo@latest eval -c evals/promptfooconfig.yaml
   ```

---

## License
Apache-2.0 — free to adapt for internal security architecture reviews and staging labs.
