# Module 2: Workloads — Pods, Deployments, Jobs

## ⚡ TL;DR of this whole module

One question: **"in what PATTERN should my containers run?"** Six answers:

| You want... | Use | Example |
|---|---|---|
| one container, quick test | **Pod** | poke at nginx |
| N copies, self-healing, updatable | **Deployment** ⭐ | your web app (95% of real life) |
| one copy on EVERY node | **DaemonSet** | log collector per node |
| fixed names + own disks | **StatefulSet** | databases |
| run ONCE until success | **Job** | DB migration |
| run on a SCHEDULE | **CronJob** | nightly backup |

Read one section → do the matching drill → next.

---

## 2.1 Pods — the atom

**Pod** = a small box around 1+ containers. Containers in one pod share:
- 🌐 **one IP** — they reach each other via `localhost`
- 📁 **shared folders** (optional volumes)
- ⚰️ **one fate** — same node, live and die together

❓ Why pods, not raw containers? Some containers work as a team (app + log-shipper). The pod = their shared house.
✅ But ~90% of pods = ONE container. Keep it simple.

**Pod YAML, annotated:**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: web
  labels:
    app: web                 # sticky note — Services/Deployments FIND pods by this
spec:
  containers:
  - name: nginx              # container's name (used in logs/exec -c)
    image: nginx:1.25        # typo here = ImagePullBackOff
    ports:
    - containerPort: 80
    env:
    - name: MODE
      value: "production"
    resources:
      requests:              # read by the SCHEDULER
        cpu: "100m"          # 100m = 0.1 CPU core
        memory: "128Mi"
      limits:                # enforced by the KUBELET
        cpu: "500m"
        memory: "256Mi"
```

### requests vs limits — 2 fields, 2 different machines

| | requests | limits |
|---|---|---|
| What it is | 🏨 hotel reservation ("set this aside for me") | 🚧 ceiling ("never more than this") |
| Who reads it | the SCHEDULER (at placement) | the KUBELET (while running) |
| Break it → | doesn't fit any node → **`Pending`** forever | CPU: throttled (slowed). Memory: **KILLED** = `OOMKilled` |

⭐ **Exam shortcut:**
- `Pending` + "Insufficient cpu/memory" = requests too big → lower requests
- `OOMKilled` = memory limit too low → raise `limits.memory`

### Pods are (mostly) unchangeable

- Editing a live pod → API refuses most fields (only `image` can change).
- Need to change anything else? Delete + recreate. One command does both:

```bash
kubectl replace --force -f pod.yaml     # ⭐ exam time-saver
```

Why so rigid? Pods = **cattle, not pets**. "Changing" = kill + replace. Deployments (2.3) automate that.

### Init containers — "do setup BEFORE the app starts"

Problem: app crashes if the DB isn't up yet. Fix: an **init container** runs FIRST:

```yaml
spec:
  initContainers:            # run FIRST, one at a time, each must succeed
  - name: wait-for-db
    image: busybox
    command: ["sh", "-c", "until nslookup db-service; do sleep 2; done"]
  containers:                # start ONLY after all inits succeeded; run forever, in parallel
  - name: app
    image: mycompany/app
```

🧠 Picture: **init = setup crew (does job, leaves). Main = the band (plays all night).**

⚠️ Pod stuck at **`Init:0/1`** = init container can't finish. Check it:
```bash
kubectl logs mypod -c wait-for-db     # -c = which container
```

---

### 🏋️ Do these now (Drills 4, 8)

**Drill 4 — Init containers, live.**
```bash
kubectl run initpod --image=nginx --dry-run=client -o yaml > init.yaml
# edit — add as SIBLING of containers::
#  initContainers:
#  - name: wait
#    image: busybox
#    command: ["sh", "-c", "sleep 10"]
kubectl apply -f init.yaml
kubectl get pods -w      # Init:0/1 (10s) → PodInitializing → Running
```
Lesson: main container waits for ALL inits. Stuck `Init:0/1` → `logs initpod -c wait`.

**Drill 8 — requests/limits via generate→edit→apply.**
```bash
kubectl run limited --image=nginx --dry-run=client -o yaml > limited.yaml
# edit — under the container add:
#    resources:
#      requests: {cpu: 100m, memory: 64Mi}
#      limits:   {cpu: 200m, memory: 128Mi}
kubectl apply -f limited.yaml
kubectl describe pod limited | grep -A6 Limits
```
Lesson: no imperative flag for resources — this edit move is how you do it in the exam.

---

## 2.2 Probes — health checks

Kubernetes only sees "process running?" — but an app can be running AND broken. **Probes** = regular health checks. What matters = **what happens on failure:**

| Probe | Question | On failure → |
|---|---|---|
| **livenessProbe** | "beyond saving?" | container **RESTARTED** 🔨 |
| **readinessProbe** | "ready for traffic NOW?" | pod **removed from Service** (no restart) 🚦 |
| **startupProbe** | "still booting?" | holds the other 2 off until first success ⏳ |

⚠️ **The classic disaster:** liveness probe checks the DATABASE. DB blips 30s → liveness fails on ALL pods → Kubernetes restarts your whole fleet. For nothing.

✅ **Rule:**
- liveness = check ONLY yourself ("does my /healthz answer?")
- readiness = check "can I serve right now, dependencies included?"

```yaml
containers:
- name: app
  image: nginx
  livenessProbe:
    httpGet:                 # style 1: HTTP — success = 2xx/3xx
      path: /healthz
      port: 80
    initialDelaySeconds: 5   # grace period before first check
    periodSeconds: 10        # check every 10s
    failureThreshold: 3      # 3 fails in a row → act
  readinessProbe:
    tcpSocket:               # style 2: TCP — success = port accepts connection
      port: 80
  # style 3: exec — success = command exits 0
```

🔗 M4 link: a Service only sends traffic to READY pods. "Service has no endpoints" can = all pods failing readiness.

---

## 2.3 Deployments ⭐ (the star of the module)

### The 3 layers: Deployment → ReplicaSet → Pods

Why 3 layers? Build it up:

1. **Pod** alone = mortal. Dies → gone.
2. **ReplicaSet (RS)** = dumb counter: "keep N copies alive." Pod dies → makes another. But it CANNOT update to a new version. Only counts.
3. **Deployment** = manager of ReplicaSets. On image change:
   - makes a NEW RS with the new recipe
   - steps the counters: new 1↑ old 2↓ → new 2↑ old 1↓ → new 3↑ old 0
   - **that counter-stepping = a "rolling update"**

⭐ **The punchline:** the old RS is NOT deleted — just scaled to 0. It's a frozen snapshot of the old version.
→ `kubectl rollout undo` = scale old RS back up. **Rollback is free.**
→ See it: `kubectl get rs` after an update — old RS shows `0 0 0`.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  replicas: 3
  selector:                  # how the Deployment FINDS its pods
    matchLabels:
      app: web               # ⚠️ MUST match template labels below
  template:                  # ← a full Pod description, embedded
    metadata:
      labels:
        app: web             # ← the matching half
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
```

⚠️ **selector ≠ template labels → API refuses to create.** Cryptic selector error? Compare those two blocks first.

Never hand-type this. Generate:
```bash
kubectl create deployment web --image=nginx:1.25 --replicas=3 --dry-run=client -o yaml > d.yaml
```

### Update & rollback commands (exam bread-and-butter)

```bash
kubectl set image deployment/web nginx=nginx:1.26   # container-name=new-image → rolling update
kubectl rollout status deployment/web               # watch until done
kubectl rollout history deployment/web              # list versions
kubectl rollout undo deployment/web                 # back one version
kubectl rollout undo deployment/web --to-revision=2 # back to specific version
kubectl rollout restart deployment/web              # new pods, SAME version
```

❓ Why "restart"? Pods read ConfigMaps/Secrets AT STARTUP (M6). Changed the config? Running pods don't notice. `rollout restart` = fresh pods that read the NEW config. ⭐ Standard second half of every "update the config" task.

### Rollout tuning: 2 dials

```yaml
strategy:
  type: RollingUpdate        # default. Alternative: Recreate
  rollingUpdate:
    maxSurge: 25%            # how many EXTRA pods allowed during update
    maxUnavailable: 25%      # how many pods may be DOWN during update
```

- `maxSurge: 0` = never exceed replica count (tight clusters)
- `maxUnavailable: 0` = never dip below full strength (critical apps; needs surge > 0)
- `type: Recreate` = kill ALL old, then start new. Brief outage. Use when old+new must NEVER overlap.

### Scaling

```bash
kubectl scale deployment web --replicas=5                             # manual
kubectl autoscale deployment web --min=2 --max=10 --cpu-percent=80    # automatic (HPA)
kubectl get hpa
```
**HPA** = watches CPU (needs metrics-server), adjusts `replicas` between min/max. Scales by ADDING PODS (horizontal). M15 Drill 5 practices this.

---

### 🏋️ Do these now (Drills 1–3, 7)

**Drill 1 — Deployment lifecycle, commands only.**
```bash
kubectl create deployment app1 --image=nginx:1.25 --replicas=3
kubectl scale deployment app1 --replicas=5
kubectl set image deployment/app1 nginx=nginx:1.26     # "nginx" = CONTAINER name
kubectl rollout status deployment/app1
```
Lesson: these 4 commands = most exam workload tasks. Zero YAML.

**Drill 2 — SEE the hidden ReplicaSet layer.**
```bash
kubectl get rs
# expect: NEW RS (nginx:1.26) with 5 pods + OLD RS scaled to 0
```
Lesson: rolling update = new RS + counter shifting. Old RS at 0 = the undo history.

**Drill 3 — Rollback.**
```bash
kubectl rollout undo deployment/app1
kubectl get rs                            # old RS has the pods again
kubectl describe deployment app1 | grep -i image    # expect nginx:1.25 — VERIFY!
```
Lesson: undo = scale the previous RS back up. Always verify with the image check.

**Drill 7 — Break & fix an image.**
```bash
kubectl create deployment broken --image=nginx:nosuchtag
kubectl get pods                          # ImagePullBackOff
kubectl describe pod -l app=broken | tail -5     # Events: "not found"
kubectl set image deployment/broken nginx=nginx:1.26
```
Lesson: diagnose in Events, fix with `set image`. Never delete the deployment.

---

## 2.4 DaemonSet — "one on EVERY node"

Use case: per-MACHINE software (log collector, monitoring agent) — must run on each node.

- **No `replicas` field.** The node list IS the count.
- Node joins → pod appears. Node leaves → pod gone. Automatic.

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: log-agent
spec:
  selector:
    matchLabels:
      app: log-agent
  template:
    metadata:
      labels:
        app: log-agent
    spec:
      containers:
      - name: agent
        image: fluentd
```

⭐ **Fast creation (no shortcut command exists):**
1. Generate a Deployment YAML
2. Change `kind: Deployment` → `kind: DaemonSet`
3. Delete the `replicas:` line. Done.

🔗 M7 link: `kubectl drain` needs `--ignore-daemonsets`. Why: DaemonSet pods can't move to another node — that's their whole contract. Drain just skips them.

---

## 2.5 StatefulSet — pods with identity (concept only)

- Deployments: random pod names, interchangeable, no owned storage.
- Databases hate that. They need: **fixed names** (`db-0`, `db-1`), **ordered startup** (0 first), **own disk per pod**.
- StatefulSet = exactly that.
- CKA level: recognize it + `kubectl scale sts db --replicas=5`. Deep questions are rare.

---

## 2.6 Jobs & CronJobs — containers that SHOULD stop

Everything above runs FOREVER. But migrations/reports/backups run once and exit.
A Deployment would treat the exit as a crash → endless restart loop. ❌
**Job** = "run until success, retry on failure, then STOP." ✅

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: calc
spec:
  completions: 3             # need 3 successful runs total (default 1)
  parallelism: 2             # up to 2 pods at once (default 1)
  backoffLimit: 4            # give up after 4 failures
  template:
    spec:
      restartPolicy: Never   # ⚠️ REQUIRED — see trap below
      containers:
      - name: calc
        image: busybox
        command: ["sh", "-c", "echo done"]
```

### ⚠️ THE TRAP: restartPolicy

- Pod default = `Always` ("container stopped? restart it — even on success").
- In a Job, success = DONE. `Always` contradicts that → **API rejects it**.
- Valid values:
  - `OnFailure` — kubelet restarts the container in the SAME pod
  - `Never` — failed pods stay dead (logs readable!), Job makes FRESH pods

### CronJob = a Job factory on a timer

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: backup
spec:
  schedule: "*/5 * * * *"    # minute hour day-of-month month weekday
  jobTemplate:               # a full Job spec, nested
    spec:
      template:
        spec:
          restartPolicy: OnFailure
          containers:
          - name: backup
            image: busybox
            command: ["sh", "-c", "echo backup"]
```

Cron cheat: `*/5 * * * *` = every 5 min. `0 3 * * *` = 03:00 daily. `0 0 * * 0` = Sunday midnight.

The triple nesting is nasty — so generate it:
```bash
kubectl create job calc --image=busybox -- sh -c "echo done"
kubectl create cronjob backup --image=busybox --schedule="*/5 * * * *" -- sh -c "echo backup"
# add --dry-run=client -o yaml > f.yaml for the YAML
```

---

### 🏋️ Do these now (Drills 5, 6, 9)

**Drill 5 — Completed ≠ broken.**
```bash
kubectl create job hello --image=busybox -- echo "hello CKA"
kubectl get pods                          # hello-xxxxx  0/1  Completed ✅
kubectl logs $(kubectl get pods -l job-name=hello -o name)
```
Lesson: Job pods SHOULD end `Completed`. Don't "fix" them.

**Drill 6 — CronJob → Job → Pod chain.**
```bash
kubectl create cronjob tick --image=busybox --schedule="*/1 * * * *" -- date
# wait ~2 min
kubectl get jobs                          # one per minute
kubectl get pods                          # their Completed pods
kubectl delete cronjob tick
```
Lesson: debugging a CronJob = walk the chain down to the pod's logs.

**Drill 9 — Trigger the Job restartPolicy error on purpose.**
```bash
kubectl create job badjob --image=busybox --dry-run=client -o yaml -- echo hi > bad.yaml
# edit: restartPolicy: Never → Always
kubectl apply -f bad.yaml
# expect ERROR: "supported values: OnFailure, Never"
```
Lesson: see the error once now = instantly recognize it under exam pressure.

---

## 2.7 Pod statuses — recognize on sight

| Status | Meaning | First move |
|---|---|---|
| `Pending` | no node accepted it | `describe pod` → Events |
| `ImagePullBackOff` | image name/tag wrong | check `image:` spelling |
| `CrashLoopBackOff` | starts → dies → repeats | `kubectl logs pod --previous` |
| `Init:0/1` | stuck in init container | `logs pod -c <init-name>` |
| `OOMKilled` | over memory limit | raise `limits.memory` |
| `ContainerCreating` (stuck) | volume/network won't attach | `describe pod` → Events |
| `Completed` | Job finished OK | ✅ normal — NOT an error! |
| `Terminating` (stuck) | node dead / cleanup wedged | `delete --force --grace-period=0` |

---

## 🏋️ DRILLS (killercoda playground)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — Deployment lifecycle, commands only.**
```bash
kubectl create deployment app1 --image=nginx:1.25 --replicas=3
kubectl scale deployment app1 --replicas=5
kubectl set image deployment/app1 nginx=nginx:1.26     # "nginx" = CONTAINER name
kubectl rollout status deployment/app1
```
Lesson: these 4 commands = most exam workload tasks. Zero YAML.

**Drill 2 — SEE the hidden ReplicaSet layer.**
```bash
kubectl get rs
# expect: NEW RS (nginx:1.26) with 5 pods + OLD RS scaled to 0
```
Lesson: rolling update = new RS + counter shifting. Old RS at 0 = the undo history.

**Drill 3 — Rollback.**
```bash
kubectl rollout undo deployment/app1
kubectl get rs                            # old RS has the pods again
kubectl describe deployment app1 | grep -i image    # expect nginx:1.25 — VERIFY!
```
Lesson: undo = scale the previous RS back up. Always verify with the image check.

**Drill 4 — Init containers, live.**
```bash
kubectl run initpod --image=nginx --dry-run=client -o yaml > init.yaml
# edit — add as SIBLING of containers::
#  initContainers:
#  - name: wait
#    image: busybox
#    command: ["sh", "-c", "sleep 10"]
kubectl apply -f init.yaml
kubectl get pods -w      # Init:0/1 (10s) → PodInitializing → Running
```
Lesson: main container waits for ALL inits. Stuck `Init:0/1` → `logs initpod -c wait`.

**Drill 5 — Completed ≠ broken.**
```bash
kubectl create job hello --image=busybox -- echo "hello CKA"
kubectl get pods                          # hello-xxxxx  0/1  Completed ✅
kubectl logs $(kubectl get pods -l job-name=hello -o name)
```
Lesson: Job pods SHOULD end `Completed`. Don't "fix" them.

**Drill 6 — CronJob → Job → Pod chain.**
```bash
kubectl create cronjob tick --image=busybox --schedule="*/1 * * * *" -- date
# wait ~2 min
kubectl get jobs                          # one per minute
kubectl get pods                          # their Completed pods
kubectl delete cronjob tick
```
Lesson: debugging a CronJob = walk the chain down to the pod's logs.

**Drill 7 — Break & fix an image.**
```bash
kubectl create deployment broken --image=nginx:nosuchtag
kubectl get pods                          # ImagePullBackOff
kubectl describe pod -l app=broken | tail -5     # Events: "not found"
kubectl set image deployment/broken nginx=nginx:1.26
```
Lesson: diagnose in Events, fix with `set image`. Never delete the deployment.

**Drill 8 — requests/limits via generate→edit→apply.**
```bash
kubectl run limited --image=nginx --dry-run=client -o yaml > limited.yaml
# edit — under the container add:
#    resources:
#      requests: {cpu: 100m, memory: 64Mi}
#      limits:   {cpu: 200m, memory: 128Mi}
kubectl apply -f limited.yaml
kubectl describe pod limited | grep -A6 Limits
```
Lesson: no imperative flag for resources — this edit move is how you do it in the exam.

**Drill 9 — Trigger the Job restartPolicy error on purpose.**
```bash
kubectl create job badjob --image=busybox --dry-run=client -o yaml -- echo hi > bad.yaml
# edit: restartPolicy: Never → Always
kubectl apply -f bad.yaml
# expect ERROR: "supported values: OnFailure, Never"
```
Lesson: see the error once now = instantly recognize it under exam pressure.

**NEXT → 03-scheduling.md**