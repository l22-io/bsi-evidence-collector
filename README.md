# bsi-evidence-collector

A read-only evidence collection tool for BSI IT-Grundschutz (APP.4.4, SYS.1.6) and CIS Kubernetes Benchmark audits. Connects to a Kubernetes cluster via `kubectl` and produces structured Markdown reports covering pod security, RBAC, network policies, resource limits, image provenance, secrets handling, and more.

All cluster access is **read-only**. No resources are created, modified, or deleted. No `exec` calls are made. Secret values are never read or stored.

## Prerequisites

- Bash 4.0+
- kubectl 1.28+
- jq 1.6+
- A valid `KUBECONFIG` pointing to the target cluster

## Quick Start

```bash
# 1. Copy the example config and fill in your cluster details
cp clusters/example.env clusters/mycluster.env
vi clusters/mycluster.env

# 2. Make sure KUBECONFIG is set
export KUBECONFIG=~/.kube/config

# 3. Run collection
./collect.sh --cluster mycluster
```

Output is written to `output/<date>/` as one Markdown file per domain.

### Single domain

```bash
./collect.sh --cluster mycluster --domain pod-security
```

## Repository Structure

```
bsi-evidence-collector/
├── README.md
├── LICENSE
├── .gitignore
├── collect.sh
├── lib/
│   └── common.sh
├── clusters/
│   └── example.env
├── scripts/
│   ├── baseline.sh
│   ├── pod-security.sh
│   ├── rbac.sh
│   ├── network.sh
│   ├── resources.sh
│   ├── kyverno.sh
│   ├── namespaces.sh
│   ├── images.sh
│   ├── secrets.sh
│   ├── audit-logging.sh
│   ├── tls-ingress.sh
│   ├── kubelet.sh
│   └── admission.sh
└── output/
```

### Key components

| Path | Purpose |
|------|---------|
| `collect.sh` | Main runner. Loads cluster config, validates connectivity, runs domain scripts. |
| `lib/common.sh` | Shared functions: kubectl wrappers, Markdown formatting, namespace classification. |
| `clusters/*.env` | Per-cluster configuration (name, context, exclusions). Not committed except the example. |
| `scripts/*.sh` | One script per audit domain. Each produces a Markdown report in `output/`. |
| `output/` | Generated reports (git-ignored). |

## Safety Guarantees

- **Read-only access**: Only `get`, `list`, and `describe` verbs are used. No `create`, `patch`, `delete`, or `exec`.
- **No secret content**: Secret resources are inventoried by name and type only. Values are never retrieved.
- **No workload disruption**: No pods are restarted, scaled, or modified.
- **No cluster-side artifacts**: Nothing is written to the cluster. All output stays local.
- **Connectivity check**: The runner verifies cluster reachability before executing any domain script.

## License

MIT. See [LICENSE](LICENSE).

---

This is a read-only reference implementation. Contributions are not accepted.
