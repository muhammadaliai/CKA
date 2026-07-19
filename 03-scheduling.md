# Module 3: Scheduling — Controlling WHERE Pods Run

## ⚡ TL;DR of this whole module

The scheduler picks nodes for pods. By default: any node with free space. This module = the 4 tools to control that choice:

| Tool | The sentence it expresses | Direction |
|---|---|---|
| **nodeSelector / nodeAffinity** | "This POD wants THAT kind of node" | pod pulls itself toward nodes 🧲 |
| **taints + tolerations** | "This NODE pushes pods away, unless they have a pass" | node pushes pods away 🚫 |
| **podAffinity / podAntiAffinity** | "Put me NEAR / FAR FROM other PODS" | pod looks at other pods 👀 |
| **nodeName** | "Skip scheduling. Run HERE." | you override everything ⚡ |

Each section below = one row. Read one → drill → next.

---

## 3.0 How the scheduler works (30 seconds)

For every new pod, the scheduler:
1. **Filters** — throws out nodes the pod CANNOT run on (no space, taint, selector mismatch)
2. **Scores** — ranks the survivors
3. **Writes ONE field** — puts the winner into `spec.nodeName`. That's ALL it does.

Two facts you'll use constantly:
- ❌ NO node survives filtering → pod = **`Pending` forever**. Not an error, not a crash — it waits. `describe pod` → Events says which filter failed.
- ⚡ You fill `nodeName` yourself → scheduler never sees the pod. No filters, no checks.

---

## 3.1 nodeSelector — "only nodes with this label" 🧲

Scenario: app needs SSD. Only node01 has one.

**Step 1 — label the node** (a sticky note, your vocabulary):
```bash
kubectl label node node01 disktype=ssd
kubectl get nodes --show-labels
kubectl label node node01 disktype-      # remove (trailing minus)
```

**Step 2 — pod demands the label:**
```yaml
spec:
  nodeSelector:              # "I refuse any node without..."
    disktype: ssd            # "...this exact label"
  containers:
  - name: nginx
    image: nginx
```

Result: filter step throws away all nodes without `disktype=ssd` → pod lands on node01.

⚠️ **Typo the label / no node has it?** → `Pending` forever. Exam trap. `describe pod` says:
```
0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector.
```
Fix: label a node, or fix the selector.

**Limits:** nodeSelector = exact match only. Can't say "ssd OR nvme", "NOT hdd", "prefer ssd". For that → nodeAffinity (3.4).

---

### 🏋️ Do this now (Drill 2)

**Drill 2 — nodeSelector: attraction that can strand you.**
```bash
kubectl label node node01 tier=gold
kubectl run gold-pod --image=nginx --dry-run=client -o yaml > gp.yaml
# edit: add under spec:    nodeSelector: {tier: gold}
kubectl apply -f gp.yaml
kubectl get pod gold-pod -o wide          # NODE = node01 ✅
# the failure case:
sed 's/gold/silver/g' gp.yaml | kubectl apply -f -
kubectl get pod silver-pod                # Pending — FOREVER
kubectl describe pod silver-pod | tail -3
# "0/2 nodes are available: 2 node(s) didn't match Pod's node affinity/selector"
```
Lesson: no matching label anywhere = `Pending` + that exact message. #1 Pending cause on the exam.

---

## 3.2 nodeName — skip the scheduler ⚡

```yaml
spec:
  nodeName: node01           # pre-assigned. Scheduler never touches this pod.
  containers:
  - name: nginx
    image: nginx
```

- The scheduler's ONLY job = filling `nodeName`. You did it → scheduler unemployed → kubelet just runs it.
- ⭐ **Exam use:** the scheduler is BROKEN (M8), pods pile up `Pending`. "Make this pod run anyway" → add `nodeName`. Works even with a dead scheduler.
- ⚠️ **Foot-gun:** ALL checks skipped — taints ignored, resources ignored. Use only on purpose.

---

### 🏋️ Do this now (Drill 5)

**Drill 5 — nodeName bypasses the scheduler.**
```bash
kubectl run direct --image=nginx --dry-run=client -o yaml > d.yaml
# edit: add under spec:    nodeName: node01
kubectl apply -f d.yaml
kubectl describe pod direct | grep -A5 Events
# expect NO "Scheduled" event — pulled/created/started only
```
Lesson: `nodeName` set = scheduler never sees the pod. Emergency workaround when the scheduler is dead.

---

## 3.3 Taints & Tolerations — the node pushes back 🚫

Scenario (opposite of 3.1): keep RANDOM pods OFF a special node (GPU node, control plane). nodeSelector can't do it — you can't force every team to add "not-the-gpu-node." The NODE itself must reject pods.

🧠 **Mental model — club with a bouncer:**
- **Taint** (on node) = bouncer: "nobody in without a pass"
- **Toleration** (on pod) = the pass
- ⚠️ **A pass ≠ wanting to enter.** Toleration only PERMITS — never attracts. The pod may land elsewhere. **Taints push. They never pull.**

**Taint commands:**
```bash
kubectl taint node node01 gpu=true:NoSchedule       # add:  key=value:Effect
kubectl taint node node01 gpu=true:NoSchedule-      # REMOVE: same + trailing minus
kubectl describe node node01 | grep -i taint        # view
```

**The 3 effects (levels of harshness):**

| Effect | Bouncer behavior | Use |
|---|---|---|
| `NoSchedule` | no NEW pods without a pass; existing stay | normal reservation |
| `PreferNoSchedule` | try to keep out; if nowhere else, fine | soft hint |
| `NoExecute` | new blocked + existing without a pass **THROWN OUT** | evacuate/quarantine |

Note: `NoExecute` is what Kubernetes itself uses when a node dies (evicts pods after ~5 min).

**Toleration = key fitting the lock (every field mirrors the taint):**
```yaml
spec:
  tolerations:
  - key: "gpu"
    operator: "Equal"        # key AND value must match
    value: "true"
    effect: "NoSchedule"
```
Alternative: `operator: "Exists"` = tolerate ANY value of this key (omit `value:`).

### 3.3.1 ⭐ #1 exam pattern: "run on tainted node Y, and ONLY there"

Needs **BOTH** tools:
- Toleration alone ❌ — permission, but nothing pulls the pod there. May land anywhere.
- nodeSelector alone ❌ — pulls it there, but the bouncer blocks → `Pending`.
- Both together ✅ — selector says "go THERE", toleration says "you're allowed in."

```yaml
spec:
  nodeSelector:              # the magnet
    gpu: "true"              # (needs: kubectl label node node01 gpu=true)
  tolerations:               # the pass
  - key: "gpu"
    operator: "Equal"
    value: "true"
    effect: "NoSchedule"
```
You typically BOTH label AND taint the special node. Two independent systems.

### 3.3.2 The taint you already live with

```bash
kubectl describe node controlplane | grep -i taint
# Taints: node-role.kubernetes.io/control-plane:NoSchedule
```
- THIS is why your apps only land on workers.
- System pods that must run there (CNI, kube-proxy DaemonSets) carry a toleration for it.
- Single-node playground? Remove it (trailing-minus) so pods can schedule at all.

---

### 🏋️ Do these now (Drills 1, 3)

**Drill 1 — Read the taint that shapes every cluster.**
```bash
kubectl describe node controlplane | grep -i taint
# expect: node-role.kubernetes.io/control-plane:NoSchedule
```
Lesson: THIS is why pods land on workers. "Run a pod on the control plane" = tolerate exactly this.

**Drill 3 — Taints repel; tolerations only unlock.**
```bash
kubectl taint node node01 app=blue:NoSchedule
kubectl run plain --image=nginx
kubectl get pod plain -o wide             # may be Pending — BOTH nodes repel it now
# make a pod with the toleration — generate, edit, apply:
kubectl run tolerant --image=nginx --dry-run=client -o yaml > tolerant.yaml
# open tolerant.yaml, add this block under spec: (sibling of containers:):
#  tolerations:
#  - key: app
#    operator: Equal
#    value: blue
#    effect: NoSchedule
kubectl apply -f tolerant.yaml
kubectl get pod tolerant -o wide          # CAN land on node01 — not guaranteed!
kubectl taint node node01 app=blue:NoSchedule-     # trailing "-" = remove
```
Lesson: toleration = permission, not preference. FORCE placement = toleration + nodeSelector. Burn the untaint syntax into memory.

---

## 3.4 Node Affinity — nodeSelector with a real query language

nodeSelector can only say `label == value`. nodeAffinity adds:
- operators: `In`, `NotIn`, `Exists`, `DoesNotExist`, `Gt`, `Lt`
- a **soft "preferred" mode** nodeSelector completely lacks

```yaml
spec:
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:    # ① HARD rule
        nodeSelectorTerms:
        - matchExpressions:
          - key: disktype
            operator: In               # ssd OR nvme
            values: ["ssd", "nvme"]
      preferredDuringSchedulingIgnoredDuringExecution:   # ② SOFT wish
      - weight: 1                      # 1–100 = strength in scoring
        preference:
          matchExpressions:
          - key: zone
            operator: In
            values: ["us-east-1a"]
```

**The scary field names, decoded:**
- `requiredDuringScheduling` = MUST at birth. No match → `Pending` forever.
- `preferredDuringScheduling` = WISH at birth. No match → schedules anyway on best other node.
- `IgnoredDuringExecution` = once RUNNING, stop checking. Label removed later → pod NOT evicted.

So the two long names = **hard-at-birth** and **soft-at-birth**. Both indifferent after birth.

**Which to use:**
- `nodeSelector` → 90% of tasks. "Must have label X." Fastest.
- `required...` → task says "X **or** Y" / "NOT Z"
- `preferred...` → task says "**prefer**", "if possible", "ideally"

⭐ Don't memorize the YAML. Exam: docs → search "assign pods nodes affinity" → copy → edit. Just be able to READ it.

---

## 3.5 Pod Affinity / Anti-Affinity — placement relative to OTHER PODS

Two needs node labels can't express:

- 🤝 **Affinity — "keep us TOGETHER":** web pod calls cache pod constantly → same node = faster. But you don't KNOW which node cache landed on. Rule needed: "put me where the `app=cache` pod is."
- 💥 **Anti-affinity — "keep us APART":** 3 web replicas for HA... the scheduler may put ALL THREE on one node. That node dies → whole app down. Rule needed: "never two `app=web` pods on the same node." ⭐ THE real-world use.

```yaml
# inside the web Deployment's pod template:
spec:
  affinity:
    podAntiAffinity:                                   # "keep me AWAY from..."
      requiredDuringSchedulingIgnoredDuringExecution:  # hard (same words as 3.4)
      - labelSelector:
          matchLabels:
            app: web                                   # "...pods labeled app=web"
        topologyKey: kubernetes.io/hostname            # "...in the same ⟨hostname⟩"
```

Read as a sentence: *"Don't put me on a node that already hosts an `app=web` pod."* → one per node → real HA.

**`topologyKey` = what "same place" means** (names a node label):
- `kubernetes.io/hostname` → same place = same NODE → spread across nodes
- `topology.kubernetes.io/zone` → same place = same ZONE → survive a datacenter outage

One word changed = different blast-radius protection.

**podAffinity = same YAML, opposite meaning** ("DO put me where those pods are"):
```yaml
  affinity:
    podAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels:
            app: cache
        topologyKey: kubernetes.io/hostname
```

⚠️ **The gotcha:** hard anti-affinity + more replicas than nodes = extras `Pending` forever. 3 nodes, 5 replicas, "one per node" → replicas 4 & 5 have no legal home. Real deployments often use `preferred...` instead: "spread if you can, double-up if you must."

---

### 🏋️ Do this now (Drill 6)

**Drill 6 — The anti-affinity trap: more replicas than nodes.**
```bash
kubectl create deployment spread --image=nginx --replicas=3 --dry-run=client -o yaml > s.yaml
# edit — add under template.spec:
#  affinity:
#    podAntiAffinity:
#      requiredDuringSchedulingIgnoredDuringExecution:
#      - labelSelector:
#          matchLabels: {app: spread}
#        topologyKey: kubernetes.io/hostname
kubectl apply -f s.yaml
kubectl get pods -o wide     # 2 Running (one per node), 1 Pending forever
```
Lesson: `required` = guarantee at the cost of Pending. `preferred` = best-effort, never blocks.

---

## 3.6 Static Pods — pods with no apiserver

❓ Chicken-and-egg: pods are made via the apiserver, but the apiserver IS a pod. Who makes it?
✅ The kubelet watches a local folder. Any YAML dropped there runs DIRECTLY — no apiserver, no scheduler:

```
/etc/kubernetes/manifests/
```

Look inside on a control-plane node: `etcd.yaml`, `kube-apiserver.yaml`, `kube-scheduler.yaml`, `kube-controller-manager.yaml`. **The whole control plane boots this way.**

**The rules (all follow from "kubelet + local file"):**
- Create → **drop a file in the folder** (kubelet notices in seconds)
- Delete → **delete the file**. `kubectl delete pod` does NOT work — kubelet recreates it instantly
- Modify → **edit the file** → kubelet auto-restarts the pod (⭐ how you fix a broken apiserver in M8)
- You still SEE them in `kubectl get pods` — a read-only "mirror." Recognize by **node-name suffix**: `etcd-controlplane`, `static-web-node01`

**Exam task — "create static pod static-web on node01":**
```bash
ssh node01                                    # the folder is per-node
kubectl run static-web --image=nginx --dry-run=client -o yaml \
  > /etc/kubernetes/manifests/static-web.yaml
exit
kubectl get pods                              # → static-web-node01 ✅
```

Folder moved? Check `staticPodPath:` in `/var/lib/kubelet/config.yaml` — the authoritative location.

---

### 🏋️ Do this now (Drill 4)

**Drill 4 — Static pods: file exists ↔ pod exists.**
```bash
kubectl run static-web --image=nginx --dry-run=client -o yaml > /etc/kubernetes/manifests/static-web.yaml
kubectl get pods                          # static-web-controlplane (suffix = static!)
kubectl delete pod static-web-controlplane
kubectl get pods                          # it's BACK
rm /etc/kubernetes/manifests/static-web.yaml
kubectl get pods                          # gone for real
```
Lesson: manage static pods via the FILE, never kubectl. Exactly how you fix a dead apiserver in M8.

---

## 3.7 Everything combined: scheduler is DOWN

Classic scenario: pods stuck `Pending`, scheduler pod crashing in kube-system.
1. **Workaround NOW:** set `nodeName: node01` in the pod, recreate (3.2). You did the scheduler's job by hand.
2. **Real fix:** scheduler = static pod → `/etc/kubernetes/manifests/kube-scheduler.yaml` → find the typo → save → kubelet restarts it (3.6).

## 3.8 Pending + "Insufficient cpu"

- The filter step subtracts existing pods' **requests** (not real usage!) from node capacity.
- Your pod requests more than any node has spare → `Pending`, `Insufficient cpu/memory`.
- Fixes: lower requests / delete something / add nodes.
- Check a node's reservations: `kubectl describe node node01` → "Allocated resources".

### 🏋️ Do this now (Drill 7)

**Drill 7 — Insufficient resources, read from the event.**
```bash
kubectl run hungry --image=nginx --dry-run=client -o yaml > h.yaml
# edit: add resources: {requests: {cpu: "100"}}   ← 100 CORES
kubectl apply -f h.yaml
kubectl describe pod hungry | tail -3
# "0/2 nodes are available: 2 Insufficient cpu"
# fix: cpu: "100m", then: kubectl replace --force -f h.yaml
```
Lesson: the Pending event names the exact failed filter (`Insufficient cpu` / `didn't match selector` / `untolerated taint`). One line = instant diagnosis.

---

## 3.9 PriorityClass (concept only)

```yaml
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: high-priority
value: 1000000            # bigger = more important
globalDefault: false
```
- Pod uses it via `spec.priorityClassName: high-priority`.
- No room for a high-priority pod → scheduler may EVICT lower-priority pods (preemption).
- Know the concept; deep questions are rare.

---

## 🏋️ DRILLS (killercoda 2-node scenario)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — Read the taint that shapes every cluster.**
```bash
kubectl describe node controlplane | grep -i taint
# expect: node-role.kubernetes.io/control-plane:NoSchedule
```
Lesson: THIS is why pods land on workers. "Run a pod on the control plane" = tolerate exactly this.

**Drill 2 — nodeSelector: attraction that can strand you.**
```bash
kubectl label node node01 tier=gold
kubectl run gold-pod --image=nginx --dry-run=client -o yaml > gp.yaml
# edit: add under spec:    nodeSelector: {tier: gold}
kubectl apply -f gp.yaml
kubectl get pod gold-pod -o wide          # NODE = node01 ✅
# the failure case:
sed 's/gold/silver/g' gp.yaml | kubectl apply -f -
kubectl get pod silver-pod                # Pending — FOREVER
kubectl describe pod silver-pod | tail -3
# "0/2 nodes are available: 2 node(s) didn't match Pod's node affinity/selector"
```
Lesson: no matching label anywhere = `Pending` + that exact message. #1 Pending cause on the exam.

**Drill 3 — Taints repel; tolerations only unlock.**
```bash
kubectl taint node node01 app=blue:NoSchedule
kubectl run plain --image=nginx
kubectl get pod plain -o wide             # may be Pending — BOTH nodes repel it now
# make a pod with the toleration — generate, edit, apply:
kubectl run tolerant --image=nginx --dry-run=client -o yaml > tolerant.yaml
# open tolerant.yaml, add this block under spec: (sibling of containers:):
#  tolerations:
#  - key: app
#    operator: Equal
#    value: blue
#    effect: NoSchedule
kubectl apply -f tolerant.yaml
kubectl get pod tolerant -o wide          # CAN land on node01 — not guaranteed!
kubectl taint node node01 app=blue:NoSchedule-     # trailing "-" = remove
```
Lesson: toleration = permission, not preference. FORCE placement = toleration + nodeSelector. Burn the untaint syntax into memory.

**Drill 4 — Static pods: file exists ↔ pod exists.**
```bash
kubectl run static-web --image=nginx --dry-run=client -o yaml > /etc/kubernetes/manifests/static-web.yaml
kubectl get pods                          # static-web-controlplane (suffix = static!)
kubectl delete pod static-web-controlplane
kubectl get pods                          # it's BACK
rm /etc/kubernetes/manifests/static-web.yaml
kubectl get pods                          # gone for real
```
Lesson: manage static pods via the FILE, never kubectl. Exactly how you fix a dead apiserver in M8.

**Drill 5 — nodeName bypasses the scheduler.**
```bash
kubectl run direct --image=nginx --dry-run=client -o yaml > d.yaml
# edit: add under spec:    nodeName: node01
kubectl apply -f d.yaml
kubectl describe pod direct | grep -A5 Events
# expect NO "Scheduled" event — pulled/created/started only
```
Lesson: `nodeName` set = scheduler never sees the pod. Emergency workaround when the scheduler is dead.

**Drill 6 — The anti-affinity trap: more replicas than nodes.**
```bash
kubectl create deployment spread --image=nginx --replicas=3 --dry-run=client -o yaml > s.yaml
# edit — add under template.spec:
#  affinity:
#    podAntiAffinity:
#      requiredDuringSchedulingIgnoredDuringExecution:
#      - labelSelector:
#          matchLabels: {app: spread}
#        topologyKey: kubernetes.io/hostname
kubectl apply -f s.yaml
kubectl get pods -o wide     # 2 Running (one per node), 1 Pending forever
```
Lesson: `required` = guarantee at the cost of Pending. `preferred` = best-effort, never blocks.

**Drill 7 — Insufficient resources, read from the event.**
```bash
kubectl run hungry --image=nginx --dry-run=client -o yaml > h.yaml
# edit: add resources: {requests: {cpu: "100"}}   ← 100 CORES
kubectl apply -f h.yaml
kubectl describe pod hungry | tail -3
# "0/2 nodes are available: 2 Insufficient cpu"
# fix: cpu: "100m", then: kubectl replace --force -f h.yaml
```
Lesson: the Pending event names the exact failed filter (`Insufficient cpu` / `didn't match selector` / `untolerated taint`). One line = instant diagnosis.

**NEXT → 04-networking.md**