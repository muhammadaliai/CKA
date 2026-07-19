# Module 8: Troubleshooting (30% of exam — the BIGGEST domain)

## ⚡ TL;DR of this whole module

Everything breaks in one of 5 LAYERS. Identify the layer → run its playbook:

| Layer | Symptom | First tool |
|---|---|---|
| **App/Pod** | CrashLoopBackOff, ImagePullBackOff, Pending | `describe pod` → Events, `logs` |
| **Service/Network** | "can't reach my app" | `kubectl get endpoints` |
| **Node** | `NotReady` | `describe node` → Conditions, then `systemctl status kubelet` on it |
| **Control plane** | kubectl broken / cluster-wide weirdness | `crictl ps -a` + manifests in `/etc/kubernetes/manifests/` |
| **kubelet** | node dead but containers fine | `journalctl -u kubelet` |

🔗 Diagnosis = M1's 5-step relay in reverse: ask **"which step of the relay broke?"**
Read one playbook → do the matching sabotage drill → next.

---

## 8.0 The universal debugging commands

```bash
kubectl describe <thing>              # Events at the bottom = the diagnosis. ALWAYS first.
kubectl logs pod-name                 # what the app printed
kubectl logs pod-name --previous      # ⭐ the CRASHED container's logs (CrashLoop!)
kubectl logs pod-name -c container    # multi-container pods
kubectl get events --sort-by=.metadata.creationTimestamp   # cluster-wide event feed
kubectl get pods -A -o wide           # everything, with nodes
```

---

## 8.1 Playbook: broken PODS

### The status → cause → fix table ⭐ (memorize this cold)

| Status | Cause | Fix |
|---|---|---|
| `ImagePullBackOff` | image name/tag typo, private registry | fix `image:`, check with `describe` |
| `CrashLoopBackOff` | app starts then dies | `logs --previous` → fix app config/command |
| `Pending` | no node fits | `describe` → which filter failed (M3) |
| `CreateContainerConfigError` | missing ConfigMap/Secret it references | create it / fix the name |
| `Init:0/1` stuck | init container never finishes | `logs pod -c <init-name>` |
| `OOMKilled` (in describe) | memory limit too low | raise `limits.memory` |
| `ContainerCreating` stuck | volume won't attach / CNI missing | `describe` → Events |

### The 3 Pending flavors (from M3 — recognize by the event line)

| Event says | Meaning | Fix |
|---|---|---|
| `Insufficient cpu/memory` | requests too big for every node | lower requests |
| `didn't match Pod's node affinity/selector` | nodeSelector points nowhere | fix selector or label a node |
| `untolerated taint` | all candidate nodes are tainted | add toleration or remove taint |

### CrashLoopBackOff — the exact sequence

```bash
kubectl logs crashpod --previous      # ① why did the LAST attempt die?
kubectl describe pod crashpod         # ② Exit Code + Events
#   Exit Code 1   = app error (bad config/args)
#   Exit Code 137 = killed → OOMKilled (memory limit)
kubectl get pod crashpod -o yaml | grep -A5 command    # ③ typo'd command/args?
```

---

### 🏋️ Do these now (Drills 1–2)

**Drill 1 — CrashLoopBackOff, full diagnosis.**
```bash
kubectl run crash --image=busybox -- sh -c "echo starting; sleep 2; exit 1"
kubectl get pods -w                        # Running → Error → CrashLoopBackOff
kubectl logs crash --previous              # expect: "starting" — the dying words
kubectl describe pod crash | grep -A3 "Last State"    # Exit Code: 1
kubectl delete pod crash
```
Lesson: `logs --previous` + exit code = the whole CrashLoop workflow. Code 1 = app's fault, 137 = OOM kill.

**Drill 2 — CreateContainerConfigError.**
```bash
kubectl run cfgpod --image=nginx --dry-run=client -o yaml > cp.yaml
# edit: give the container   envFrom: [{configMapRef: {name: ghost-cm}}]   (doesn't exist)
kubectl apply -f cp.yaml
kubectl get pods                           # CreateContainerConfigError
kubectl describe pod cfgpod | tail -3      # 'configmap "ghost-cm" not found'
kubectl create configmap ghost-cm --from-literal=A=B
kubectl get pods                           # self-heals to Running — no pod restart needed
```
Lesson: this status = a referenced ConfigMap/Secret is missing. Create it and the pod fixes itself.

---

## 8.2 Playbook: broken SERVICES ("can't reach my app")

Fixed order — each step halves the search space (full logic in M4):

```bash
# ① does anyone stand behind the service?
kubectl get endpoints websvc
#    (v1.33+ prints an Endpoints-deprecation warning — ignore it, still works.
#     Modern form: kubectl get endpointslices -l kubernetes.io/service-name=websvc)
#    "NotFound" → the SERVICE itself doesn't exist — wrong name/namespace
#    EMPTY → selector ≠ pod labels, or pods not Ready:
kubectl describe svc websvc | grep Selector
kubectl get pods --show-labels
# ② ports right? targetPort must = the app's REAL listening port
kubectl describe svc websvc
# ③ pod itself alive? bypass the service:
kubectl run tmp --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 <pod-ip>:80
# ④ DNS? names vs IPs:
kubectl run tmp --image=busybox:1.28 -it --rm -- nslookup websvc
#    broken → check CoreDNS:
kubectl get pods -n kube-system -l k8s-app=kube-dns
# ⑤ NetworkPolicy silently blocking? (denies = timeouts, no errors)
kubectl get netpol -A
```

---

### 🏋️ Do this now (Drill 7)

**Drill 7 — Service chain sabotage (recap of M4).**
```bash
kubectl create deployment sfix --image=nginx --replicas=2
kubectl expose deployment sfix --port=80
kubectl edit svc sfix                      # sabotage: selector → app: wrong
kubectl get endpoints sfix                 # <none> ← found in ONE command
kubectl edit svc sfix                      # repair the selector
kubectl get endpoints sfix                 # two IPs return
```
Lesson: `get endpoints` = the single fastest service diagnostic. Empty = label/selector or readiness. Always step ①.

---

## 8.3 Playbook: node `NotReady`

Meaning: the node's **kubelet stopped reporting** (M1: kubelet = the one who reports).

```bash
kubectl describe node node01 | grep -A8 Conditions   # ① what stopped? "Kubelet stopped posting node status"
ssh node01                                           # ② go to the patient
systemctl status kubelet                             # ③ dead? → start it
sudo systemctl start kubelet && sudo systemctl enable kubelet
# ④ starts then dies / stays broken? READ THE LOG:
sudo journalctl -u kubelet -f --no-pager | tail -30
```

### Decode the kubelet log (⭐ the 3 classic exam breaks)

| Log says | Broken thing | Fix |
|---|---|---|
| `failed to load Kubelet config file` | wrong path in the service drop-in | check `/etc/systemd/system/kubelet.service.d/10-kubeadm.conf` → correct path is `/var/lib/kubelet/config.yaml` → `systemctl daemon-reload && systemctl restart kubelet` |
| `unable to load client CA file` / cert errors | wrong cert path in kubelet config | fix path (`/etc/kubernetes/pki/ca.crt`), restart |
| `cni plugin not initialized` | CNI missing/broken | check `/etc/cni/net.d/`; reinstall the CNI |

⚠️ Also: node NotReady + pods stuck `ContainerCreating` on it = usually CNI (M4).
Container runtime check while you're there: `systemctl status containerd`.

---

### 🏋️ Do these now (Drills 3–4)

**Drill 3 — Kill the kubelet → NotReady → revive.**
```bash
ssh node01
sudo systemctl stop kubelet
exit
kubectl get nodes -w                       # node01 → NotReady after ~30-60s
kubectl describe node node01 | grep -A5 Conditions   # "Kubelet stopped posting..."
ssh node01
sudo systemctl start kubelet
exit
kubectl get nodes                          # Ready again
```
Lesson: NotReady = "kubelet silent." The fix lives ON the node (systemctl), not in kubectl. This exact task appears in most CKA exams.

**Drill 4 — Sabotage the kubelet config path.**
```bash
ssh node01
sudo vi /etc/systemd/system/kubelet.service.d/10-kubeadm.conf
#   change --config=/var/lib/kubelet/config.yaml → config-WRONG.yaml
sudo systemctl daemon-reload && sudo systemctl restart kubelet
sudo journalctl -u kubelet --no-pager | tail -5     # "failed to load Kubelet config file"
#   fix the path back, daemon-reload, restart
exit
kubectl get nodes                          # Ready
```
Lesson: kubelet won't start → journalctl names the missing file. The log always tells you; you just have to read it.

---

## 8.4 Playbook: broken CONTROL PLANE

Symptom sets:
- **apiserver down** → `kubectl` itself fails: `connection refused :6443`
- **scheduler down** → new pods pile up `Pending` (nobody assigns nodes)
- **controller-manager down** → deployments stop self-healing/scaling (loops are off)

⭐ Key insight: kubectl may be USELESS here — but control-plane components = **static pods** (M3) run by the kubelet from files. Debug beneath Kubernetes:

```bash
# ① what's actually running on the node? (works without apiserver!)
crictl ps -a                                  # look for Exited apiserver/etcd
crictl logs <container-id>                    # WHY it crashed

# ② the manifests — where the bug usually lives:
ls /etc/kubernetes/manifests/
vi /etc/kubernetes/manifests/kube-apiserver.yaml
#   hunt: typo'd flag, wrong image tag, wrong cert path, wrong etcd address

# ③ save the file → kubelet auto-restarts the pod. Wait ~1 min. Retry kubectl.

# ④ nothing restarts at all? The restarter itself is dead:
systemctl status kubelet
```

**Common apiserver manifest bugs:** misspelled flag (crash instantly → see crictl logs), wrong `--etcd-servers=` address, cert path typo (`.cert` vs `.crt`), image tag typo.

⚠️ After editing a static-pod manifest, the pod takes ~30–60s to come back. `kubectl` erroring during that window = normal (same as the etcd restore wait in M7).

---

### 🏋️ Do these now (Drills 5–6)

**Drill 5 — Break the apiserver, fix it blind (⭐ the boss drill).**
```bash
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml
#   change the first container arg: kube-apiserver → kube-apiserver-BROKEN
kubectl get pods                           # connection refused ← kubectl is DEAD
crictl ps -a | grep apiserver              # Exited
crictl logs <container-id>                 # exec error — the typo revealed
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml    # fix it back
# wait ~1 min
kubectl get pods                           # alive again ✅
```
Lesson: no kubectl needed to fix the thing kubectl depends on — crictl + the manifest file. THE control-plane recovery pattern.

**Drill 6 — Kill the scheduler → manual scheduling keeps working.**
```bash
sudo mv /etc/kubernetes/manifests/kube-scheduler.yaml /tmp/
kubectl run stuck --image=nginx
kubectl get pods                           # stuck = Pending, nodeName never set
# workaround (M3): create a pod with spec.nodeName: node01 → runs WITHOUT scheduler
sudo mv /tmp/kube-scheduler.yaml /etc/kubernetes/manifests/
kubectl get pods                           # "stuck" finally gets scheduled
```
Lesson: scheduler down = Pending pile-up, and `nodeName` = the bypass. Moving a manifest OUT of the folder = clean way to stop a static pod.

---

## 8.5 The layer-finder (start EVERY unknown problem here)

```
kubectl working at all?
├─ NO  → control plane layer → 8.4 (crictl + manifests)
└─ YES → kubectl get nodes — all Ready?
    ├─ NO  → node layer → 8.3 (systemctl + journalctl on the node)
    └─ YES → kubectl get pods — pod healthy?
        ├─ NO  → pod layer → 8.1 (describe + logs)
        └─ YES → reachability problem → service layer → 8.2 (endpoints first)
```

---

## 8.6 Logs & monitoring odds-and-ends

```bash
kubectl top nodes                    # CPU/mem per node   (needs metrics-server)
kubectl top pods -A --sort-by=memory
kubectl logs deploy/web              # logs via the deployment (a pod is picked)
kubectl logs -l app=web --prefix     # logs from ALL matching pods
kubectl exec -it web -- sh           # look around inside
kubectl cp web:/var/log/app.log ./app.log     # copy a file out
```
`top` failing with "Metrics API not available" = metrics-server not installed — expected in bare clusters.

---

## 🏋️ DRILLS — sabotage edition (killercoda playground)

> These drills BREAK things on purpose. Fixing what you broke = how the skill forms. Never skip the Lesson.

**Drill 1 — CrashLoopBackOff, full diagnosis.**
```bash
kubectl run crash --image=busybox -- sh -c "echo starting; sleep 2; exit 1"
kubectl get pods -w                        # Running → Error → CrashLoopBackOff
kubectl logs crash --previous              # expect: "starting" — the dying words
kubectl describe pod crash | grep -A3 "Last State"    # Exit Code: 1
kubectl delete pod crash
```
Lesson: `logs --previous` + exit code = the whole CrashLoop workflow. Code 1 = app's fault, 137 = OOM kill.

**Drill 2 — CreateContainerConfigError.**
```bash
kubectl run cfgpod --image=nginx --dry-run=client -o yaml > cp.yaml
# edit: give the container   envFrom: [{configMapRef: {name: ghost-cm}}]   (doesn't exist)
kubectl apply -f cp.yaml
kubectl get pods                           # CreateContainerConfigError
kubectl describe pod cfgpod | tail -3      # 'configmap "ghost-cm" not found'
kubectl create configmap ghost-cm --from-literal=A=B
kubectl get pods                           # self-heals to Running — no pod restart needed
```
Lesson: this status = a referenced ConfigMap/Secret is missing. Create it and the pod fixes itself.

**Drill 3 — Kill the kubelet → NotReady → revive.**
```bash
ssh node01
sudo systemctl stop kubelet
exit
kubectl get nodes -w                       # node01 → NotReady after ~30-60s
kubectl describe node node01 | grep -A5 Conditions   # "Kubelet stopped posting..."
ssh node01
sudo systemctl start kubelet
exit
kubectl get nodes                          # Ready again
```
Lesson: NotReady = "kubelet silent." The fix lives ON the node (systemctl), not in kubectl. This exact task appears in most CKA exams.

**Drill 4 — Sabotage the kubelet config path.**
```bash
ssh node01
sudo vi /etc/systemd/system/kubelet.service.d/10-kubeadm.conf
#   change --config=/var/lib/kubelet/config.yaml → config-WRONG.yaml
sudo systemctl daemon-reload && sudo systemctl restart kubelet
sudo journalctl -u kubelet --no-pager | tail -5     # "failed to load Kubelet config file"
#   fix the path back, daemon-reload, restart
exit
kubectl get nodes                          # Ready
```
Lesson: kubelet won't start → journalctl names the missing file. The log always tells you; you just have to read it.

**Drill 5 — Break the apiserver, fix it blind (⭐ the boss drill).**
```bash
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml
#   change the first container arg: kube-apiserver → kube-apiserver-BROKEN
kubectl get pods                           # connection refused ← kubectl is DEAD
crictl ps -a | grep apiserver              # Exited
crictl logs <container-id>                 # exec error — the typo revealed
sudo vi /etc/kubernetes/manifests/kube-apiserver.yaml    # fix it back
# wait ~1 min
kubectl get pods                           # alive again ✅
```
Lesson: no kubectl needed to fix the thing kubectl depends on — crictl + the manifest file. THE control-plane recovery pattern.

**Drill 6 — Kill the scheduler → manual scheduling keeps working.**
```bash
sudo mv /etc/kubernetes/manifests/kube-scheduler.yaml /tmp/
kubectl run stuck --image=nginx
kubectl get pods                           # stuck = Pending, nodeName never set
# workaround (M3): create a pod with spec.nodeName: node01 → runs WITHOUT scheduler
sudo mv /tmp/kube-scheduler.yaml /etc/kubernetes/manifests/
kubectl get pods                           # "stuck" finally gets scheduled
```
Lesson: scheduler down = Pending pile-up, and `nodeName` = the bypass. Moving a manifest OUT of the folder = clean way to stop a static pod.

**Drill 7 — Service chain sabotage (recap of M4).**
```bash
kubectl create deployment sfix --image=nginx --replicas=2
kubectl expose deployment sfix --port=80
kubectl edit svc sfix                      # sabotage: selector → app: wrong
kubectl get endpoints sfix                 # <none> ← found in ONE command
kubectl edit svc sfix                      # repair the selector
kubectl get endpoints sfix                 # two IPs return
```
Lesson: `get endpoints` = the single fastest service diagnostic. Empty = label/selector or readiness. Always step ①.

---

## 🎓 You've finished the core course

Next stops in this folder:
- **09-MOCK-EXAM.md** — timed, do it cold
- **11-CHEATSHEET.md** — final-week review sheet
- **13-PRACTICE-LABS.md** + **15-REPO-DRILLS.md** — more reps
- Then: killer.sh (2 free sessions with exam purchase) — harder than the real thing

**NEXT → 09-MOCK-EXAM.md**