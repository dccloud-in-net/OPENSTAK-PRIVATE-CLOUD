# Open-Source AIOps Stack (`k8s-apps`)

This folder documents the open-source AIOps tools installed on **`k8s-apps`**
on top of the **OpenTelemetry + Prometheus + Grafana + Loki + Tempo**
observability stack:

| Tool | Namespace | Purpose | Connection |
| --- | --- | --- | --- |
| **Kyverno (`v1.20.0`)** | `kyverno` | Kubernetes policy-as-code guardrails | Admission controller in `k8s-apps` |
| **K8sGPT Operator** | `k8sgpt-operator-system` | Continuous cluster diagnostics in plain English | Uses local `Ollama` (`http://172.29.100.1:11434/v1`, `llama3.2:3b`) |
| **KeepHQ** | `aiops` | Unified alert correlation, noise reduction & workflows | UI exposed via `NodePort 30350` (`http://192.168.88.14:30350`) |
| **HolmesGPT** | `aiops` | Automated incident investigation & root-cause analysis | Uses `Ollama` + Prometheus (`prometheus.observability.svc.cluster.local:9090`) |

## Quick L1 / L2 Checks

```sh
# Check K8sGPT plain-English diagnostic findings
kubectl -n k8sgpt-operator-system get results

# Check Kyverno & AIOps pods
kubectl get pods -n kyverno -n k8sgpt-operator-system -n aiops
```
