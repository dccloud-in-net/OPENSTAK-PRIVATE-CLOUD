# How Our Private Cloud Is Built (L1 / L2 Team Guide)

This guide explains in plain English what we have built on our Ubuntu server
(`192.168.88.14`), how OpenStack and Kubernetes work together, and how the L1/L2
operations team can check health and fix common issues.

> [!NOTE]
> Never save passwords, tokens, or private SSH keys in this file or in Git.

---

## 1. Big Picture: What Is Running Where

Everything runs on one physical Ubuntu server named **`dccloud-Precision-7820`**
(`192.168.88.14`) with 40 vCPUs, 61 GiB RAM, and a 916 GiB disk:

1. **OpenStack (Kolla-Ansible)** runs directly on `192.168.88.14` inside Docker containers. It provides VMs (`Nova`), virtual networks (`Neutron/OVN`), block storage (`Cinder`), load balancing (`Octavia`), and Kubernetes cluster management (`Magnum`).
2. **`capi-management` VM (`172.29.100.136`)** is a helper VM inside OpenStack. Magnum uses it (via `k3s`, Cluster API, `CAPO`, and `ORC`) to create, monitor, and delete Kubernetes clusters.
3. **`k8s-apps` Kubernetes Cluster (`v1.33.12`)** is our workload cluster created by Magnum. It has 3 VMs:
   - 1 Control Plane VM (`10.20.30.97`, Floating IP `172.29.100.134`)
   - 2 Worker VMs (`10.20.30.134` with Floating IP `172.29.100.125`, and `10.20.30.89`)
4. **Applications inside `k8s-apps`**:
   - `freshmart` (online store + SQL database)
   - `edutrack` (learning platform + MongoDB)
   - `cloudops` (CloudOps 365 portal + API gateway)
   - `dc-system` (DC-CTO Console + FastAPI + OPA + PostgreSQL)
   - `microservices` (`learner-navigator-ai`, `medico-bloom`)
5. **Host `Ollama` (`192.168.88.14:11434`)** runs the local AI models (`llama3.2:3b` and `qwen2.5-coder:1.5b`). The `dc-core-api` pod inside `k8s-apps` connects to it through `172.29.100.1:11434`.

---

## 2. How User Traffic Reaches the Apps

Users on the office/lab network open `http://192.168.88.14:<port>` in their browser:

```text
User Browser (http://192.168.88.14:<port>)
  -> socat port forwarder on Ubuntu host (192.168.88.14)
    -> OpenStack Floating IP 172.29.100.125 (k8s-apps Worker 1)
      -> Kubernetes NodePort service inside k8s-apps
        -> Application Pod
```

| App | Browser URL |
| --- | --- |
| DC-CTO Console (AI Assistant) | `http://192.168.88.14:30085` |
| DC-CTO Streamlit | `http://192.168.88.14:30086` |
| CloudOps 365 Frontend | `http://192.168.88.14:30090` |
| CloudOps 365 API Gateway | `http://192.168.88.14:30091` |
| EduTrack Pro Frontend | `http://192.168.88.14:30080` |
| EduTrack Pro API Gateway | `http://192.168.88.14:30081` |
| FreshMart Web | `http://192.168.88.14:30095` |

---

## 3. How OpenStack & Magnum Were Set Up

If you ever need to understand or rebuild the Container Infra (`Magnum`) setup:

1. **Compute (`Nova`) must be enabled**:
   - In OpenStack, Kubernetes nodes are VMs. If `nova-compute` is `disabled`, no VM or Kubernetes cluster can start.
   - Check with: `openstack compute service list`
   - Re-enable if needed: `openstack compute service set --enable dccloud-Precision-7820 nova-compute`
2. **Magnum needs Nova API version `2.15`**:
   - Magnum creates VMs using `soft-anti-affinity` server groups, which requires `api_version = 2.15` under `[nova_client]` in `/etc/kolla/magnum-conductor/magnum.conf` and `/etc/kolla/magnum-api/magnum.conf`.
3. **`capi-management` VM (`172.29.100.136`)**:
   - Runs `k3s` (with `--tls-san 172.29.100.136`), `helm`, `clusterctl`, Cluster API + OpenStack provider (`CAPO v0.15.2`), and **ORC** (`orc-system`, required by `CAPO v0.15.2` so `openstackserver` objects sync properly).
   - Its kubeconfig (pointing to `https://172.29.100.136:6443`) is saved at `/var/lib/docker/volumes/magnum/_data/.kube/config` on `192.168.88.14`.
4. **Persistent Storage (`cinder-csi`)**:
   - Inside `k8s-apps`, `cinder-csi` is set as the default `StorageClass` so databases (`PostgreSQL`, `MongoDB`) automatically get Cinder volumes from OpenStack (`lvm-1`).

---

## 4. L1 / L2 Daily Health Checks (Read-Only)

Log in to `192.168.88.14` (`ssh vmadmin@192.168.88.14`), load your OpenStack credentials, and run:

```sh
# 1. Check OpenStack compute, network, storage, and clusters
openstack compute service list
openstack network agent list
openstack volume service list
openstack coe cluster list
openstack server list

# 2. Check k8s-apps nodes and pods (via capi-management)
ssh ubuntu@172.29.100.136 '
  K=$(mktemp); trap "rm -f $K" EXIT
  sudo k3s kubectl -n magnum-system get secret kube-4cmea-kubeconfig -o jsonpath="{.data.value}" | base64 -d > "$K"
  sudo k3s kubectl --kubeconfig="$K" get nodes
  sudo k3s kubectl --kubeconfig="$K" get pods -A
'
```

### Common L1 / L2 Issues & Quick Fixes

- **Issue: New VMs or clusters fail to schedule**
  - Check `openstack compute service list`. If `nova-compute` says `disabled` after a host/network blip, confirm `nova_libvirt` container is healthy (`docker ps | grep libvirt`) and re-enable `nova-compute`.
- **Issue: Browser links (`http://192.168.88.14:300xx`) time out**
  - Check that `socat` forwarders are running on `192.168.88.14` (`pgrep -a socat`), and check if CAPO removed the `30000:32767` rule from `k8s-cluster-magnum-system-kube-4cmea-secgroup-worker`.
- **Issue: DC-CTO Console says *"I can't reach the language model service."***
  - Check that `host-ollama` is running on `192.168.88.14:11434` (`curl -s http://172.29.100.1:11434/api/tags`) and `socat` is forwarding `172.29.100.1:11434` → `127.0.0.1:11434`.

---

## 5. How `OPENSTACK-HUB-SPOKE` Fits In

This repository provides the **repeatable, reviewed Terraform and Python layer** on top of OpenStack:
- **Python discovery & audit**: [discover.py](../python/discovery/discover.py) and [audit.py](../python/operations/audit.py) inspect OpenStack safely without making changes.
- **Terraform modules & roots**: `terraform/identity`, `platform`, `tenant`, and `workload` manage projects, quotas, private networks, security groups, and workloads with strict checks (`python3 -B scripts/check.py`).

## 6. What Is Still Needed Before Production

Right now this is a **working single-host lab**, not a production setup. Before going to production, the team still needs:
1. **HTTPS everywhere** (replace plain HTTP endpoints with trusted TLS certificates).
2. **More than one server (HA)** (currently everything runs on one host, `192.168.88.14`).
3. **Remote Terraform state** (encrypted, locked remote storage instead of local files).
4. **Backups, DR drills, and central monitoring** (Prometheus/Grafana/OpenTelemetry + tested restore steps).
