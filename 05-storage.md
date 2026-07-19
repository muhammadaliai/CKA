# Module 5: Storage (10% of exam — easy points!)

## ⚡ TL;DR of this whole module

Core problem: **container filesystem = throwaway.** Restart the container → files gone. Fine for a web server, catastrophic for a database.

Fix = **volumes**, a ladder — each rung survives longer:

| Volume type | Data survives... | Dies when... | Use for |
|---|---|---|---|
| container fs | nothing | container restarts | nothing important |
| **emptyDir** | container restarts | POD deleted | scratch space, sharing files between containers |
| **hostPath** | the pod | you lose that NODE | node files (logs); dev/demo only |
| **PersistentVolume** ⭐ | pods AND nodes | you delete the storage | real data: databases, uploads |

The exam mostly tests the last row (PV/PVC). Read one section → drill → next.

---

## 5.1 emptyDir & hostPath — volumes in pods

⭐ **Every volume use = TWO parts** (this shape repeats forever):
1. `volumes:` (POD level) — declare it: what it is, where data really lives
2. `volumeMounts:` (CONTAINER level) — mount it: where it appears inside

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: vol-pod
spec:
  containers:
  - name: app
    image: nginx
    volumeMounts:
    - name: cache                # must match a name under volumes: below
      mountPath: /cache          # where it appears INSIDE this container
    - name: host-logs
      mountPath: /var/log/host
  volumes:
  - name: cache
    emptyDir: {}                 # scratch dir; born with the pod, dies with the pod
  - name: host-logs
    hostPath:                    # a real directory on the NODE
      path: /var/log
      type: Directory            # fail if /var/log doesn't exist (safety check)
```

**emptyDir — the underrated one:**
- survives CONTAINER restarts (crash doesn't wipe it)
- ⭐ all containers in the pod can mount the SAME emptyDir → HOW sidecars share files (app writes logs, sidecar reads them)
- 🔗 M2: pod containers share network via localhost; they share FILES via emptyDir

**hostPath — why it's a dev toy:**
- data lives on ONE specific node
- pod reschedules to another node → mounts THAT node's dir → data "vanished" (orphaned on the old node)
- exam clusters use it heavily (single-node, flaw invisible) — but know why prod doesn't

---

### 🏋️ Do this now (Drill 7)

**Drill 7 — emptyDir: two containers, one shared folder.**
```bash
cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: sharepod
spec:
  volumes:
  - name: shared
    emptyDir: {}
  containers:
  - name: writer
    image: busybox
    command: ["sh", "-c", "while true; do date >> /out/log.txt; sleep 2; done"]
    volumeMounts: [{name: shared, mountPath: /out}]
  - name: reader
    image: nginx
    volumeMounts: [{name: shared, mountPath: /in}]
EOF
kubectl exec sharepod -c reader -- cat /in/log.txt    # expect: growing timestamps
```
Lesson: emptyDir's real job = file-sharing between a pod's containers (sidecar pattern, M2). Note `-c reader` — multi-container pods need the container named.

---

## 5.2 PV & PVC — why TWO objects for one disk? ⭐

❓ Should a developer's pod YAML contain NFS server IPs? ❌ Every storage change would break every app.
✅ Split into two objects, two languages:

| Object | Language | Who makes it | 🧠 Picture |
|---|---|---|---|
| **PersistentVolume (PV)** | infrastructure: "5Gi backed by NFS 10.1.2.3" | cluster admin | warehouse stock |
| **PersistentVolumeClaim (PVC)** | application: "I need 500Mi read-write" | developer | order form |

Kubernetes = warehouse clerk: it **binds** each claim to a compatible volume.

⭐ Pod only names the PVC → storage moves from hostPath (dev) to NFS (prod) → **pod YAML unchanged**. That decoupling IS the feature.

```
Pod → (names) → PVC → (binds to) → PV → (points at) → actual disk
```

### PV — the admin's side

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv-data
spec:
  capacity:
    storage: 1Gi                           # how much this volume offers
  accessModes:
  - ReadWriteOnce                          # what mount modes it supports (below)
  persistentVolumeReclaimPolicy: Retain    # what happens to data when claim deleted
  storageClassName: manual                 # matching "tag" — must equal the PVC's
  hostPath:                                # WHAT actually backs it
    path: /mnt/data
```

Note: PVs = **cluster-scoped** (no namespace). PVCs = namespaced, like pods.

### PVC — the developer's side

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc-data
spec:
  accessModes:
  - ReadWriteOnce               # "I need read-write (on one node)"
  resources:
    requests:
      storage: 500Mi            # "at least this much"
  storageClassName: manual      # must MATCH the PV's tag
```

### Binding — the 3 matchmaking rules

ALL must hold:

1. **Capacity:** PV ≥ PVC request. (500Mi claim CAN bind a 1Gi PV — it gets the WHOLE PV; PVs don't split. 2Gi claim can NEVER bind a 1Gi PV.)
2. **Access modes:** PV must OFFER what the PVC asks.
3. **storageClassName:** EXACT match. ⚠️ **Empty ≠ wildcard.** Unset = its own specific value ("classless"). PVC says `manual`, PV says nothing → NO match, forever.

No match → PVC = **`Pending`**. Silently. Forever. No error.
❓ Why no error? A matching PV might appear any second — `Pending` = patience, not failure.
✅ The reason is always in:
```bash
kubectl describe pvc pvc-data      # → Events: "no persistent volumes available..."
```

### Access modes — about NODES, not pods ⚠️ (everyone gets this wrong)

| Mode | Abbrev | Really means |
|---|---|---|
| ReadWriteOnce | RWO | read-write on **one NODE** — multiple pods on that SAME node can share it! |
| ReadOnlyMany | ROX | read-only on many nodes |
| ReadWriteMany | RWX | read-write on many nodes |
| ReadWriteOncePod | RWOP | strict: literally one pod |

Why nodes? Physics: a disk attaches to one MACHINE at a time = RWO. Only network filesystems (NFS) serve many machines = RWX.
⭐ Classic surprise: "scaled to 3, two pods stuck" = RWO volume mounted on node A; replicas on nodes B/C can't attach.

### Reclaim policy — what happens to the DATA when the claim dies

- `Delete` — storage destroyed with the claim (typical for dynamic cloud disks)
- `Retain` — PV + data survive… but:

### ⚠️ The `Released` limbo (exam favorite)

- Delete a PVC on a `Retain` PV → PV status = `Released`.
- A Released PV **can NEVER bind again** — even to an identical new PVC.
- ❓ Why? It still holds the old tenant's data. Auto-rebinding = handing a stranger someone else's database.
- ✅ Fix — a human must clear the stale claim reference:
```bash
kubectl edit pv pv-data     # delete the entire spec.claimRef: block → status → Available
```
"Why won't my new PVC bind to that existing PV?" → check for `Released` FIRST.

---

### 🏋️ Do these now (Drills 1, 3, 4, 5)

**Drill 1 — PV↔PVC matchmaking, live.**
```bash
# no imperative command for PV/PVC — paste this (or copy from docs → "persistent volumes"):
cat <<EOF > pv1.yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv1
spec:
  capacity:
    storage: 1Gi
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  hostPath:
    path: /mnt/data
EOF
cat <<EOF > pvc1.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc1
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  resources:
    requests:
      storage: 500Mi
EOF
kubectl apply -f pv1.yaml -f pvc1.yaml
kubectl get pv,pvc          # expect BOTH Bound; pv1's CLAIM column = default/pvc1
```
Lesson: binding needed all 3 matches — class, mode, size. PVC got the WHOLE 1Gi despite asking 500Mi — PVs don't split.

**Drill 3 — Sabotage: access-mode mismatch.**
```bash
# reuse drill 1's files: clone a fresh PV (RWO) + a PVC demanding ReadWriteMany:
sed -e 's/pv1/pv2/' -e 's|/mnt/data|/mnt/data2|' pv1.yaml | kubectl apply -f -
sed -e 's/pvc1/pvc2/' -e 's/ReadWriteOnce/ReadWriteMany/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc2         # expect: Pending
kubectl describe pvc pvc2 | tail -3       # events: no PV matches
# fix: demand ReadWriteOnce instead:
kubectl delete pvc pvc2
sed 's/pvc1/pvc2/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc2         # Bound (to pv2)
```
Lesson: PVC Pending = one of the 3 rules failed. `describe pvc` Events name which.

**Drill 4 — Sabotage: the empty-storageClassName trap.**
```bash
# clone a PV with NO storageClassName line + a PVC still asking storageClassName: manual:
sed -e 's/pv1/pv3/' -e 's|/mnt/data|/mnt/data3|' pv1.yaml | grep -v storageClassName | kubectl apply -f -
sed 's/pvc1/pvc3/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc3         # Pending forever — pv3 is "classless", NOT a wildcard
```
Lesson: unset ≠ wildcard. "Obviously should match" but don't → compare storageClassName lines FIRST. Sneakiest mismatch — both objects look fine alone.

**Drill 5 — Released ≠ Available (Retain limbo).**
```bash
kubectl delete pvc pvc1
kubectl get pv               # pv1 STATUS = Released (NOT Available!)
kubectl apply -f pvc1.yaml   # recreate identical PVC
kubectl get pvc              # Pending — will NOT bind the Released PV
kubectl edit pv pv1          # delete the claimRef: block, save
kubectl get pv,pvc           # both Bound again
```
Lesson: Retain stamps the old claim's identity (claimRef) on the PV so no new claim reads old data. Clearing claimRef = admin saying "checked, reusable." Exam favorite.

---

## 5.3 Using the PVC in a pod

Same two-part shape; volume type = `persistentVolumeClaim`:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: db
spec:
  containers:
  - name: db
    image: mysql
    volumeMounts:
    - name: data
      mountPath: /var/lib/mysql        # where MySQL keeps its data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: pvc-data              # ← by NAME. Pod knows the claim, never the PV.
```

- Full chain: pod dies → new pod mounts same claim → same PV → same data. **That's persistence.**
- ⚠️ Pod referencing a missing/unbound PVC → stuck `ContainerCreating`/`Pending`. `describe pod` Events say so.

---

### 🏋️ Do this now (Drill 2)

**Drill 2 — Prove data outlives the pod (the whole point).**
```bash
kubectl run user --image=nginx --dry-run=client -o yaml > user.yaml
# edit — add BOTH halves:
#  volumes:
#  - name: data
#    persistentVolumeClaim: {claimName: pvc1}
#  ...volumeMounts:
#  - name: data
#    mountPath: /data
kubectl apply -f user.yaml
kubectl exec user -- sh -c "echo hello > /data/f.txt"
kubectl delete pod user
kubectl apply -f user.yaml                 # brand-new pod
kubectl exec user -- cat /data/f.txt       # expect: hello ← survived death
```
Lesson: pod died, file lived. Forgetting one half of volumes/volumeMounts = the classic YAML error.

---

## 5.4 StorageClass — PVs on demand

Problem: admin can't pre-stock PVs for every future need. 
**StorageClass = a factory:** "a claim references me → I CREATE a matching PV on the fly."

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: fast
provisioner: rancher.io/local-path       # WHO makes the disk
volumeBindingMode: WaitForFirstConsumer   # WHEN to make it (see below) — or Immediate
reclaimPolicy: Delete                     # dynamic PVs usually die with their claim
allowVolumeExpansion: true                # allow growing the PVC later
```

PVC with `storageClassName: fast` → no pre-existing PV needed — one is manufactured, exactly the right size.

### ⚠️ `WaitForFirstConsumer` — "stuck Pending" that is CORRECT behavior (exam trick)

- PV is NOT created when the PVC is created — only when the first POD using it is scheduled.
- ❓ Why wait? Disks live in zones/nodes. Provision before knowing the pod's node → disk the pod can't reach.
- Sequence: PVC created → `Pending` (**normal!**) → pod created → scheduler picks node → disk made THERE → binds → pod starts.
- ⭐ Exam: Pending PVC + class is WaitForFirstConsumer → the "fix" = create the pod.

### Default StorageClass

- Class annotated `storageclass.kubernetes.io/is-default-class: "true"` → used by any PVC that specifies NO class. `kubectl get sc` shows `(default)`.
- ⚠️ Subtle: PVC with NO storageClassName field → gets the default class. PVC with `storageClassName: ""` (explicit empty) → wants a classless manual PV. Two different meanings of "nothing."

---

### 🏋️ Do this now (Drill 6)

**Drill 6 — Dynamic provisioning & WaitForFirstConsumer.**
```bash
kubectl get sc               # note the default class + VOLUMEBINDINGMODE
kubectl create -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: dyn}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 100Mi}}
EOF
kubectl get pvc dyn          # WaitForFirstConsumer → Pending. NOT an error!
kubectl run dynuser --image=nginx --dry-run=client -o yaml > du.yaml
# mount claim "dyn" at /data (as in drill 2), apply
kubectl get pvc dyn          # NOW Bound — PV created on demand
kubectl get pv               # see the auto-provisioned PV
```
Lesson: the PVC deliberately waits for a POD (so the volume is made on the pod's node). Pending + no consumer pod = working as designed. Don't "fix" it.

---

## 5.5 Commands & the PVC-Pending checklist

```bash
kubectl get pv                      # statuses: Available / Bound / Released
kubectl get pvc                     # statuses: Pending / Bound
kubectl describe pvc pvc-data       # Events = WHY Pending. Always start here.
kubectl get sc                      # list classes; spot the (default)
# NO imperative create for PV/PVC — always YAML.
# Skeletons: kubernetes.io/docs → search "persistent volumes" → copy.
```

**PVC stuck Pending — check in this ORDER:**
1. `describe pvc` → "no persistent volumes available"? → compare size, accessModes, and (usual culprit) `storageClassName` on both sides. Empty ≠ "manual".
2. Class uses `WaitForFirstConsumer`? → not a bug. Create the consuming pod.
3. Suitable PV shows `Released`? → stale claimRef. `kubectl edit pv` → remove `spec.claimRef` → binds.

---

## 🏋️ DRILLS (killercoda playground)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — PV↔PVC matchmaking, live.**
```bash
# no imperative command for PV/PVC — paste this (or copy from docs → "persistent volumes"):
cat <<EOF > pv1.yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: pv1
spec:
  capacity:
    storage: 1Gi
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  hostPath:
    path: /mnt/data
EOF
cat <<EOF > pvc1.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pvc1
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  resources:
    requests:
      storage: 500Mi
EOF
kubectl apply -f pv1.yaml -f pvc1.yaml
kubectl get pv,pvc          # expect BOTH Bound; pv1's CLAIM column = default/pvc1
```
Lesson: binding needed all 3 matches — class, mode, size. PVC got the WHOLE 1Gi despite asking 500Mi — PVs don't split.

**Drill 2 — Prove data outlives the pod (the whole point).**
```bash
kubectl run user --image=nginx --dry-run=client -o yaml > user.yaml
# edit — add BOTH halves:
#  volumes:
#  - name: data
#    persistentVolumeClaim: {claimName: pvc1}
#  ...volumeMounts:
#  - name: data
#    mountPath: /data
kubectl apply -f user.yaml
kubectl exec user -- sh -c "echo hello > /data/f.txt"
kubectl delete pod user
kubectl apply -f user.yaml                 # brand-new pod
kubectl exec user -- cat /data/f.txt       # expect: hello ← survived death
```
Lesson: pod died, file lived. Forgetting one half of volumes/volumeMounts = the classic YAML error.

**Drill 3 — Sabotage: access-mode mismatch.**
```bash
# reuse drill 1's files: clone a fresh PV (RWO) + a PVC demanding ReadWriteMany:
sed -e 's/pv1/pv2/' -e 's|/mnt/data|/mnt/data2|' pv1.yaml | kubectl apply -f -
sed -e 's/pvc1/pvc2/' -e 's/ReadWriteOnce/ReadWriteMany/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc2         # expect: Pending
kubectl describe pvc pvc2 | tail -3       # events: no PV matches
# fix: demand ReadWriteOnce instead:
kubectl delete pvc pvc2
sed 's/pvc1/pvc2/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc2         # Bound (to pv2)
```
Lesson: PVC Pending = one of the 3 rules failed. `describe pvc` Events name which.

**Drill 4 — Sabotage: the empty-storageClassName trap.**
```bash
# clone a PV with NO storageClassName line + a PVC still asking storageClassName: manual:
sed -e 's/pv1/pv3/' -e 's|/mnt/data|/mnt/data3|' pv1.yaml | grep -v storageClassName | kubectl apply -f -
sed 's/pvc1/pvc3/' pvc1.yaml | kubectl apply -f -
kubectl get pvc pvc3         # Pending forever — pv3 is "classless", NOT a wildcard
```
Lesson: unset ≠ wildcard. "Obviously should match" but don't → compare storageClassName lines FIRST. Sneakiest mismatch — both objects look fine alone.

**Drill 5 — Released ≠ Available (Retain limbo).**
```bash
kubectl delete pvc pvc1
kubectl get pv               # pv1 STATUS = Released (NOT Available!)
kubectl apply -f pvc1.yaml   # recreate identical PVC
kubectl get pvc              # Pending — will NOT bind the Released PV
kubectl edit pv pv1          # delete the claimRef: block, save
kubectl get pv,pvc           # both Bound again
```
Lesson: Retain stamps the old claim's identity (claimRef) on the PV so no new claim reads old data. Clearing claimRef = admin saying "checked, reusable." Exam favorite.

**Drill 6 — Dynamic provisioning & WaitForFirstConsumer.**
```bash
kubectl get sc               # note the default class + VOLUMEBINDINGMODE
kubectl create -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: dyn}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 100Mi}}
EOF
kubectl get pvc dyn          # WaitForFirstConsumer → Pending. NOT an error!
kubectl run dynuser --image=nginx --dry-run=client -o yaml > du.yaml
# mount claim "dyn" at /data (as in drill 2), apply
kubectl get pvc dyn          # NOW Bound — PV created on demand
kubectl get pv               # see the auto-provisioned PV
```
Lesson: the PVC deliberately waits for a POD (so the volume is made on the pod's node). Pending + no consumer pod = working as designed. Don't "fix" it.

**Drill 7 — emptyDir: two containers, one shared folder.**
```bash
cat <<EOF | kubectl apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: sharepod
spec:
  volumes:
  - name: shared
    emptyDir: {}
  containers:
  - name: writer
    image: busybox
    command: ["sh", "-c", "while true; do date >> /out/log.txt; sleep 2; done"]
    volumeMounts: [{name: shared, mountPath: /out}]
  - name: reader
    image: nginx
    volumeMounts: [{name: shared, mountPath: /in}]
EOF
kubectl exec sharepod -c reader -- cat /in/log.txt    # expect: growing timestamps
```
Lesson: emptyDir's real job = file-sharing between a pod's containers (sidecar pattern, M2). Note `-c reader` — multi-container pods need the container named.

**NEXT → 06-security-config.md**