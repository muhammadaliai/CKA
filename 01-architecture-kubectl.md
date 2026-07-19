# Module 1: Architecture & kubectl

## ⚡ TL;DR of this whole module
- Kubernetes = a robot that keeps your containers running, forever.
- It has 6 parts. Each part has ONE job.
- You control everything with ONE tool: `kubectl`.

Read one section → do the matching drill → next section. Never read more than one section in a row.

---

## 1.0 Why Kubernetes exists

- A **container** = an app packed in a box with everything it needs.
- 1 container on 1 computer = easy.
- 100s of containers on dozens of computers = chaos:
  - Container crashes at 3am → who restarts it?
  - Traffic doubles → who starts more copies?
  - A computer dies → who moves its containers?

**Kubernetes = the robot manager that does all of that automatically.**

⭐ **The one sentence to remember:**
> You say WHAT you want. Kubernetes makes reality match. Forever.

---

## 1.1 The thermostat idea (the ONE core concept)

🌡️ **Kubernetes = a thermostat.**
- You don't say "heat for 10 minutes."
- You say "keep it at 22°C" → the thermostat handles it forever.

In Kubernetes:
1. You write a wish: *"3 copies of nginx must exist."* → called **desired state**.
2. Robot loops (**controllers**) compare wish vs reality, non-stop.
3. Reality wrong? → they fix it.

**Why care:** a pod dies at 3am → reality = 2, wish = 3 → loop starts a new one. Nobody woke up. **Self-healing is free.**

```
wish ≠ reality?  →  fix it  →  repeat forever
```

Every "magic" thing in later modules is this loop in a costume.

---

## 1.2 The 6 parts (each = ONE job)

Vocabulary first:
- **Cluster** = a group of computers acting as one Kubernetes.
- **Node** = one computer in it.
- **Control plane** = the brain node (makes decisions, runs no apps).
- **Worker nodes** = run your apps.

### Brain (control plane) — 4 programs

| Program | ONE job | If it dies → |
|---|---|---|
| **kube-apiserver** | 🚪 RECEPTIONIST — the only door in. Everything goes through it | `kubectl` dies (`connection refused :6443`) |
| **etcd** | 🗄️ FILING CABINET — the ONLY database. Everything is stored here | cluster has amnesia |
| **kube-scheduler** | 🪑 SEAT ASSIGNER — picks which node each new pod runs on. Writes ONE field (`nodeName`), done | new pods stuck `Pending` |
| **kube-controller-manager** | 🌡️ THERMOSTAT ENGINE — runs all the fix-it loops from 1.1 | deployments stop self-healing |

### Every node — 3 programs

| Program | ONE job |
|---|---|
| **kubelet** | 👷 FOREMAN — runs pods assigned to ITS node, reports status. ⚠️ NOT a pod — a Linux service (systemd) |
| **kube-proxy** | 🔧 PLUMBER — network rules so Service IPs work (M4) |
| **containerd** | ⚙️ ENGINE — actually starts/stops containers |

### ⚠️ Memorize this one rule
> **Parts NEVER talk to each other. They ALL talk only to the apiserver.**

Consequences:
- etcd = single source of truth → M7 obsesses over backing it up.
- apiserver down → EVERYTHING freezes at once.

### The 5-step relay (what happens when you create a pod)

`kubectl run web --image=nginx` →

1. **kubectl** → sends request to **apiserver**
2. **apiserver** → saves pod in **etcd** (pod exists on paper, `Pending`, no node yet)
3. **scheduler** → picks a node, writes `nodeName: node02`
4. **kubelet** on node02 → tells containerd: "run nginx"
5. **kubelet** → reports "Running" → apiserver → etcd

⭐ **All of Module 8 (troubleshooting) = asking "which step broke?"**

### Static pods (know this early)

❓ Puzzle: the apiserver runs AS a pod. But pods are made through the apiserver. Who makes the apiserver?

✅ Answer: the kubelet can ALSO run pods from plain files on disk:
```
/etc/kubernetes/manifests/
```
- Pods from this folder = **static pods**. No apiserver needed.
- The whole control plane starts this way.
- **Edit a file there → kubelet auto-restarts that component.**
- Powers: upgrades (M7), etcd restore (M7), fixing a dead apiserver (M8).

---

### 🏋️ Do these now (Drills 1–2, killercoda.com/playgrounds → Kubernetes)

**Drill 1 — Find all 6 parts running.**
```bash
kubectl get pods -n kube-system
# expect: kube-apiserver-..., etcd-..., kube-scheduler-..., kube-controller-manager-..., coredns, kube-proxy
ls /etc/kubernetes/manifests/
# expect: 4 files matching the 4 control-plane pods
```
Lesson: pods named `<thing>-<nodename>` = static pods. Pod ↔ file, one-to-one. Lifeline in M7/M8.

**Drill 2 — Watch the 5-step relay.**
```bash
kubectl run web --image=nginx
kubectl get pod web -o yaml | grep nodeName          # written by the SCHEDULER
kubectl get pod web -o yaml | grep -A5 "^status:"    # written by the KUBELET
```
Lesson: spec = you, nodeName = scheduler, status = kubelet. Three authors, one object.

---

## 1.3 YAML — every object has the SAME 4 fields

```yaml
apiVersion: v1          # which API version defines this kind
kind: Pod               # WHAT it is
metadata:               # WHO it is (name, namespace, labels)
  name: web
  labels:
    app: web
spec:                   # ⭐ YOUR WISH — you write this
  containers:
  - name: web
    image: nginx
# status:               # REALITY — Kubernetes writes this, never you
```

⭐ **spec = your wish. status = reality. The loops make them match.** (That's 1.1 again.)

Don't memorize apiVersions — ask Kubernetes:
```bash
kubectl api-resources        # every kind + its group + short name (po, svc, deploy)
kubectl explain pod.spec     # ⭐ built-in dictionary for ANY field. Works in the exam.
```

---

### 🏋️ Do this now (Drill 4)

**Drill 4 — kubectl explain = offline docs.**
```bash
kubectl explain pod.spec.containers.resources
kubectl explain deployment.spec.strategy
```
Lesson: forgot a field name? `explain` beats the docs site. Build the reflex NOW.

---

## 1.4 kubectl — the only tool you need

### Grammar: `kubectl <verb> <thing> <name>`

```bash
kubectl get pods                 # LIST (-o wide = more info, -A = all namespaces)
kubectl get pod web -o yaml      # FULL object (spec + status)
kubectl describe pod web         # human view + EVENTS (debugging gold — M8)
kubectl delete pod web           # DELETE
kubectl edit pod web             # EDIT live object in editor
kubectl logs web                 # what the container printed
kubectl exec -it web -- sh       # shell INSIDE the container
```

### ⭐ THE exam workflow: make kubectl WRITE your YAML

Never hand-type YAML. Generate it:

```bash
kubectl run web --image=nginx --dry-run=client -o yaml > pod.yaml
kubectl create deployment app --image=nginx --replicas=3 --dry-run=client -o yaml > deploy.yaml
```

- `--dry-run=client` = don't create, just pretend
- `-o yaml` = print the YAML
- `>` = save to file

Then: **edit the file → `kubectl apply -f file.yaml`**. 
This generate → edit → apply loop = 80% of every exam task.

### Namespaces = folders

- A **namespace** = a folder inside the cluster (dev, prod, team-a...).
- Pods/deployments/services live IN a folder. Nodes/PVs don't (cluster-wide).

```bash
kubectl get pods -n kube-system      # look in a specific folder
kubectl get pods -A                  # ALL folders
kubectl create namespace dev
kubectl config set-context --current --namespace=dev   # ⭐ change your default folder
```

- **kube-system** = the folder with the cluster's OWN pods (apiserver, etcd, CoreDNS...).
- "My pod disappeared!" → 50% chance you're just looking in the wrong folder.

### Labels = sticky notes. Selectors = searches.

- **Label** = `key=value` sticky note on an object.
- **Selector** = "give me everything with sticky note X."

⭐ **Objects find each other by LABELS, not names:**
- Service → finds pods by labels (M4)
- Deployment → owns pods by labels (M2)
- NetworkPolicy → picks pods by labels (M4)

```bash
kubectl get pods -l app=web          # filter by label
kubectl get pods --show-labels       # show all sticky notes
kubectl label pod web tier=frontend  # add
kubectl label pod web tier-          # remove (trailing minus)
```

⚠️ **#1 bug in this whole course: selector doesn't match labels.** Returns in M2, M4, M8.

---

### 🏋️ Do these now (Drills 3, 5–7)

**Drill 3 — Generate → edit → apply. Time yourself.**
```bash
kubectl run web2 --image=nginx --dry-run=client -o yaml > pod.yaml
vi pod.yaml    # add under metadata.labels:   tier: frontend
kubectl apply -f pod.yaml
kubectl get pods -l tier=frontend    # expect: web2
```
Target: under 60 seconds. Lesson: this loop = 80% of the exam.

**Drill 5 — Namespaces are walls.**
```bash
kubectl create namespace dev
kubectl run nsdemo --image=nginx -n dev
kubectl get pods                     # nsdemo NOT shown (wrong folder!)
kubectl config set-context --current --namespace=dev
kubectl get pods                     # now it appears
kubectl config set-context --current --namespace=default   # switch back!
```
Lesson: `get pods` shows ONE folder only. "Pod disappeared" = usually wrong namespace.

**Drill 6 — Labels & selectors.**
```bash
kubectl run p1 --image=nginx --labels=tier=web
kubectl run p2 --image=nginx --labels=tier=db
kubectl get pods -l tier=db          # expect: p2 only
kubectl label pod p1 tier-           # remove label
kubectl get pods --show-labels
```
Lesson: `-l` filtering = exactly what Services and Deployments do internally, forever.

**Drill 7 — First broken pod (M8 preview).**
```bash
kubectl run bad --image=nonexistent-image-xyz
kubectl get pods                     # ErrImagePull → ImagePullBackOff
kubectl describe pod bad             # read Events at the bottom = the diagnosis
kubectl delete pod bad
```
Lesson: `describe` → Events = ALWAYS the first debugging move.

---

## 1.5 Exam facts

- Terminal only. ~15–20 tasks. 2 hours. 66% to pass.
- Multiple clusters → **first action of EVERY question:** `kubectl config use-context <given>`
- kubernetes.io/docs is allowed — but `kubectl explain` is faster.
- Set up once:
```bash
alias k=kubectl
export do="--dry-run=client -o yaml"     # k run web --image=nginx $do > p.yaml
```

---

## 🏋️ DRILLS (killercoda.com/playgrounds → Kubernetes, free)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson line.

**Drill 1 — Find all 6 parts running.**
```bash
kubectl get pods -n kube-system
# expect: kube-apiserver-..., etcd-..., kube-scheduler-..., kube-controller-manager-..., coredns, kube-proxy
ls /etc/kubernetes/manifests/
# expect: 4 files matching the 4 control-plane pods
```
Lesson: pods named `<thing>-<nodename>` = static pods. Pod ↔ file, one-to-one. Lifeline in M7/M8.

**Drill 2 — Watch the 5-step relay.**
```bash
kubectl run web --image=nginx
kubectl get pod web -o yaml | grep nodeName          # written by the SCHEDULER
kubectl get pod web -o yaml | grep -A5 "^status:"    # written by the KUBELET
```
Lesson: spec = you, nodeName = scheduler, status = kubelet. Three authors, one object.

**Drill 3 — Generate → edit → apply. Time yourself.**
```bash
kubectl run web2 --image=nginx --dry-run=client -o yaml > pod.yaml
vi pod.yaml    # add under metadata.labels:   tier: frontend
kubectl apply -f pod.yaml
kubectl get pods -l tier=frontend    # expect: web2
```
Target: under 60 seconds. Lesson: this loop = 80% of the exam.

**Drill 4 — kubectl explain = offline docs.**
```bash
kubectl explain pod.spec.containers.resources
kubectl explain deployment.spec.strategy
```
Lesson: forgot a field name? `explain` beats the docs site. Build the reflex NOW.

**Drill 5 — Namespaces are walls.**
```bash
kubectl create namespace dev
kubectl run nsdemo --image=nginx -n dev
kubectl get pods                     # nsdemo NOT shown (wrong folder!)
kubectl config set-context --current --namespace=dev
kubectl get pods                     # now it appears
kubectl config set-context --current --namespace=default   # switch back!
```
Lesson: `get pods` shows ONE folder only. "Pod disappeared" = usually wrong namespace.

**Drill 6 — Labels & selectors.**
```bash
kubectl run p1 --image=nginx --labels=tier=web
kubectl run p2 --image=nginx --labels=tier=db
kubectl get pods -l tier=db          # expect: p2 only
kubectl label pod p1 tier-           # remove label
kubectl get pods --show-labels
```
Lesson: `-l` filtering = exactly what Services and Deployments do internally, forever.

**Drill 7 — First broken pod (M8 preview).**
```bash
kubectl run bad --image=nonexistent-image-xyz
kubectl get pods                     # ErrImagePull → ImagePullBackOff
kubectl describe pod bad             # read Events at the bottom = the diagnosis
kubectl delete pod bad
```
Lesson: `describe` → Events = ALWAYS the first debugging move.

**NEXT → 02-workloads.md**