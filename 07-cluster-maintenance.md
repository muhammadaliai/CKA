# Module 7: Cluster Maintenance — Drain, Upgrade, etcd Backup

## ⚡ TL;DR of this whole module

Three admin rituals — memorize them as CHOREOGRAPHY (fixed step order):

| Ritual | Steps in one line |
|---|---|
| **Node maintenance** | cordon → drain → (work) → uncordon |
| **Cluster upgrade** | control plane first, then workers, one at a time, drain around each |
| **etcd backup/restore** | snapshot save → (disaster) → restore to NEW dir → point etcd at it |

Read one section → do the matching drill → next.

---

## 7.1 Drain / Cordon / Uncordon — empty a node safely

🧠 Picture (restaurant): **cordon** = lock the front door (no NEW diners) · **drain** = politely walk existing diners to the branch next door · **uncordon** = reopen.

| Command | Effect |
|---|---|
| `kubectl cordon node01` | mark **unschedulable** — no NEW pods; existing pods untouched |
| `kubectl drain node01` | cordon + **EVICT all pods** (Deployment pods respawn on other nodes) |
| `kubectl uncordon node01` | schedulable again |

```bash
kubectl drain node01 --ignore-daemonsets --delete-emptydir-data
# work on the node (reboot, upgrade...)
kubectl uncordon node01
```

### ⚠️ drain refuses to run without flags — know WHY

| Error mentions | Why drain refuses | Flag / decision |
|---|---|---|
| DaemonSet pods | they CAN'T move (their contract = "one per node", M2) | `--ignore-daemonsets` — leave them; they die with the node's downtime |
| emptyDir data | eviction destroys the pod's scratch data (M5) | `--delete-emptydir-data` — "I accept the loss" |
| bare pods (no owner) | no controller → evicted = GONE forever | `--force` — ⚠️ think first: nothing will recreate that pod |

⭐ **Drain evicts — controllers rebuild.** Deployment pods "move" only because their ReplicaSet respawns them elsewhere. A bare pod has nobody to respawn it.

⚠️ **Uncordon does NOT bring pods back.** The node just becomes eligible; existing pods stay where they landed. Rebalance manually: `kubectl rollout restart deployment <name>`.

Check state: `kubectl get nodes` → `Ready,SchedulingDisabled` = cordoned.

---

### 🏋️ Do these now (Drills 1–2)

**Drill 1 — cordon vs drain (feel the difference).**
```bash
kubectl create deployment maint --image=nginx --replicas=4
kubectl get pods -o wide                  # spread across nodes
kubectl cordon node01
kubectl get nodes                         # node01: Ready,SchedulingDisabled
kubectl get pods -o wide                  # ⭐ pods on node01 STILL THERE — cordon ≠ evict
kubectl drain node01 --ignore-daemonsets
kubectl get pods -o wide                  # NOW they've respawned elsewhere
kubectl uncordon node01
kubectl get pods -o wide                  # ⭐ pods do NOT return — uncordon ≠ rebalance
```
Lesson: cordon blocks, drain evicts, uncordon merely reopens. Three different verbs.

**Drill 2 — drain refusal messages.**
```bash
kubectl run loner --image=nginx           # bare pod, no controller
kubectl drain controlplane --ignore-daemonsets
# expect ERROR: "cannot delete Pods declaring no controller ... loner"
kubectl drain controlplane --ignore-daemonsets --force
kubectl get pod loner                     # GONE — forever. Nothing recreates it.
kubectl uncordon controlplane
```
Lesson: `--force` on bare pods = data loss by design. Deployment pods survive drain; bare pods don't.

---

## 7.2 Cluster upgrade with kubeadm

**Version rules (why order matters):**
- Skipping minor versions ❌ — 1.33 → 1.35 must go through 1.34.
- kubelet may be at most ONE minor BEHIND the apiserver — never AHEAD.
- → hence: **control plane first, workers second.**

### Phase A — control plane node

```bash
# 0. what's available?
kubeadm upgrade plan

# 1. upgrade kubeadm itself (apt pin to the exact patch)
apt-get update && apt-get install -y kubeadm=1.35.x-*

# 2. upgrade the control-plane components (rewrites static-pod manifests! → M1/M3)
kubeadm upgrade apply v1.35.x

# 3. kubelet on THIS node: drain → install → restart → uncordon
kubectl drain controlplane --ignore-daemonsets
apt-get install -y kubelet=1.35.x-* kubectl=1.35.x-*
systemctl daemon-reload && systemctl restart kubelet
kubectl uncordon controlplane
```

### Phase B — each worker, ONE AT A TIME

```bash
kubectl drain node01 --ignore-daemonsets        # run where kubectl works
ssh node01
  apt-get update && apt-get install -y kubeadm=1.35.x-*
  kubeadm upgrade node                           # ⚠️ "node", NOT "apply" — workers just sync config
  apt-get install -y kubelet=1.35.x-*
  systemctl daemon-reload && systemctl restart kubelet
  exit
kubectl uncordon node01
# verify before touching the next worker:
kubectl get nodes                                # node01 Ready + new VERSION
```

### ⚠️ Trap table

| Trap | Truth |
|---|---|
| `kubeadm upgrade apply` on a worker | ❌ workers use `kubeadm upgrade node` |
| upgrading all workers at once | ❌ one at a time = service stays up |
| `get nodes` VERSION didn't change | it shows the KUBELET version — you forgot to install/restart kubelet |
| forgot `apt-get update` first | new version not found |
| repo changed in v1.29+ | `pkgs.k8s.io` per-minor repos — may need to edit `/etc/apt/sources.list.d/kubernetes.list` first |

⭐ Exact commands are in the docs (search "kubeadm upgrade") — allowed in the exam. Memorize the ORDER, copy the commands.

---

### 🏋️ Do this now (Drill 5)

**Drill 5 — upgrade choreography (dry, on paper).**
Write the full command sequence for upgrading a 2-node cluster to 1.35.x from memory — control plane block, then worker block. Check against 7.2.
Lesson: exam gives you docs for exact syntax; the ORDER must come from your head.

---

## 7.3 etcd backup & restore ⭐ (guaranteed exam task)

Why: etcd = the ONLY database (M1). Backup etcd = backup the ENTIRE cluster (every deployment, secret, service...).

### Where the connection details live

etcd = static pod → its manifest lists everything you need:
```bash
cat /etc/kubernetes/manifests/etcd.yaml | grep -E "cert|key|listen"
# --cert-file=/etc/kubernetes/pki/etcd/server.crt
# --key-file=/etc/kubernetes/pki/etcd/server.key
# --trusted-ca-file=/etc/kubernetes/pki/etcd/ca.crt
# --listen-client-urls=https://127.0.0.1:2379
# --data-dir=/var/lib/etcd                        ← current data lives here
```

### Backup (snapshot save)

```bash
ETCDCTL_API=3 etcdctl snapshot save /opt/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
```
- etcd requires TLS both ways → the 3 cert flags. ⚠️ Forgetting them = most common failure.
- 🆕 **Version note (v1.35-era clusters):** `ETCDCTL_API=3` is optional — etcdctl ≥3.4 defaults to API v3. Including it never hurts; commands work with or without it.
- Verify: `etcdctl snapshot status /opt/etcd-backup.db` (or `etcdutl snapshot status` — the modern tool for offline snapshot ops).

### Restore — the 4-step dance

❓ Why not restore INTO `/var/lib/etcd`? etcd is RUNNING there — writing under a live database = corruption.
✅ Restore to a NEW directory, then repoint etcd:

```bash
# 1. unpack snapshot into a NEW dir (local op — no TLS flags needed)
etcdutl snapshot restore /opt/etcd-backup.db \
  --data-dir=/var/lib/etcd-restore
# (older clusters / if etcdutl is missing, the classic form still works:
#  ETCDCTL_API=3 etcdctl snapshot restore /opt/etcd-backup.db --data-dir=/var/lib/etcd-restore
#  — it just prints a deprecation warning on newer versions)

# 2. point the etcd static pod at it
vi /etc/kubernetes/manifests/etcd.yaml
#    volumes:  →  hostPath for etcd-data:  /var/lib/etcd  →  /var/lib/etcd-restore

# 3. kubelet auto-restarts etcd (static pod, M3). Give it 1–2 min.
# 4. verify
kubectl get pods -A       # cluster state = as of the snapshot
```

⚠️ While etcd/apiserver restart, `kubectl` errors out. **Normal.** Wait, retry. `watch crictl ps` to see containers come back.
⭐ Edit the `volumes.hostPath.path` (mounted at the same place) rather than hunting every `--data-dir` flag.

---

### 🏋️ Do these now (Drills 3–4)

**Drill 3 — etcd backup with real TLS flags.**
```bash
cat /etc/kubernetes/manifests/etcd.yaml | grep -- --cert    # find the paths — don't guess
ETCDCTL_API=3 etcdctl snapshot save /opt/backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
ETCDCTL_API=3 etcdctl snapshot status /opt/backup.db        # size + keys = valid
```
Lesson: the manifest TELLS you the cert paths. Reading it beats memorizing it.

**Drill 4 — full disaster + restore (the money drill — repeat until 5 min).**
```bash
kubectl create deployment precious --image=nginx --replicas=2   # (before backup)
# take snapshot (drill 3), THEN cause the "disaster":
kubectl delete deployment precious
# restore (etcdutl = modern; etcdctl form also works with a deprecation warning):
etcdutl snapshot restore /opt/backup.db --data-dir=/var/lib/etcd-restore
vi /etc/kubernetes/manifests/etcd.yaml     # hostPath /var/lib/etcd → /var/lib/etcd-restore
# wait 1–2 min (kubectl WILL error meanwhile — normal)
kubectl get deployment precious            # IT'S BACK ✅
```
Lesson: restore = new dir + repoint manifest + patience. The scary no-kubectl window is part of the process.

---

## 7.4 kubeconfig — how kubectl knows where to point

`~/.kube/config` = 3 lists + glue:

| Section | Holds |
|---|---|
| `clusters` | API server URLS + CA |
| `users` | client certs/tokens |
| `contexts` | a (cluster + user + default-namespace) combo |
| `current-context` | which combo is active |

```bash
kubectl config get-contexts            # list (⭐ * = current)
kubectl config use-context prod        # switch — FIRST action of every exam question
kubectl config set-context --current --namespace=dev    # change default ns
kubectl --kubeconfig=/root/other.cfg get pods            # one-off other file
```

---

### 🏋️ Do this now (Drill 6)

**Drill 6 — kubeconfig context switching.**
```bash
kubectl config get-contexts
kubectl config set-context --current --namespace=kube-system
kubectl get pods                          # system pods — without -n!
kubectl config set-context --current --namespace=default
```
Lesson: `use-context` / `set-context --current` = first-line muscle memory for the multi-cluster exam.

---

## 🏋️ DRILLS (killercoda 2-node scenario)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — cordon vs drain (feel the difference).**
```bash
kubectl create deployment maint --image=nginx --replicas=4
kubectl get pods -o wide                  # spread across nodes
kubectl cordon node01
kubectl get nodes                         # node01: Ready,SchedulingDisabled
kubectl get pods -o wide                  # ⭐ pods on node01 STILL THERE — cordon ≠ evict
kubectl drain node01 --ignore-daemonsets
kubectl get pods -o wide                  # NOW they've respawned elsewhere
kubectl uncordon node01
kubectl get pods -o wide                  # ⭐ pods do NOT return — uncordon ≠ rebalance
```
Lesson: cordon blocks, drain evicts, uncordon merely reopens. Three different verbs.

**Drill 2 — drain refusal messages.**
```bash
kubectl run loner --image=nginx           # bare pod, no controller
kubectl drain controlplane --ignore-daemonsets
# expect ERROR: "cannot delete Pods declaring no controller ... loner"
kubectl drain controlplane --ignore-daemonsets --force
kubectl get pod loner                     # GONE — forever. Nothing recreates it.
kubectl uncordon controlplane
```
Lesson: `--force` on bare pods = data loss by design. Deployment pods survive drain; bare pods don't.

**Drill 3 — etcd backup with real TLS flags.**
```bash
cat /etc/kubernetes/manifests/etcd.yaml | grep -- --cert    # find the paths — don't guess
ETCDCTL_API=3 etcdctl snapshot save /opt/backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
ETCDCTL_API=3 etcdctl snapshot status /opt/backup.db        # size + keys = valid
```
Lesson: the manifest TELLS you the cert paths. Reading it beats memorizing it.

**Drill 4 — full disaster + restore (the money drill — repeat until 5 min).**
```bash
kubectl create deployment precious --image=nginx --replicas=2   # (before backup)
# take snapshot (drill 3), THEN cause the "disaster":
kubectl delete deployment precious
# restore (etcdutl = modern; etcdctl form also works with a deprecation warning):
etcdutl snapshot restore /opt/backup.db --data-dir=/var/lib/etcd-restore
vi /etc/kubernetes/manifests/etcd.yaml     # hostPath /var/lib/etcd → /var/lib/etcd-restore
# wait 1–2 min (kubectl WILL error meanwhile — normal)
kubectl get deployment precious            # IT'S BACK ✅
```
Lesson: restore = new dir + repoint manifest + patience. The scary no-kubectl window is part of the process.

**Drill 5 — upgrade choreography (dry, on paper).**
Write the full command sequence for upgrading a 2-node cluster to 1.35.x from memory — control plane block, then worker block. Check against 7.2.
Lesson: exam gives you docs for exact syntax; the ORDER must come from your head.

**Drill 6 — kubeconfig context switching.**
```bash
kubectl config get-contexts
kubectl config set-context --current --namespace=kube-system
kubectl get pods                          # system pods — without -n!
kubectl config set-context --current --namespace=default
```
Lesson: `use-context` / `set-context --current` = first-line muscle memory for the multi-cluster exam.

**NEXT → 08-troubleshooting.md**