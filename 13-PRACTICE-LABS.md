# 🏋️ Practice Labs — Exam-Style Drills

These labs are written **exactly like real CKA exam questions**. Each one has:
- **📋 The Task** — worded like the exam words it
- **🧠 Think first** — what the question is *really* testing
- **✅ Solution** — every command, with WHY
- **🔍 Verify** — how to PROVE you got it right (the exam grades the end state, not your typing!)
- **🎯 Outcome** — what you should see if correct

> **How to use:** open a [killercoda playground](https://killercoda.com/playgrounds/scenario/kubernetes), read ONLY the task, try it yourself for 5–7 min, then check the solution. Doing beats reading — every time.

Set this alias first in every practice session (allowed in the exam too):
```bash
alias k=kubectl
export do="--dry-run=client -o yaml"   # usage: k run x --image=nginx $do > pod.yaml
```

---

## 📖 THE DOCS WORKFLOW — never write YAML from scratch

In the exam you get one browser tab open to **kubernetes.io/docs**. The winning strategy:

**Decision rule for every question:**
1. Is there an imperative command? (`k create deploy/role/cm/secret`, `k run`, `k expose`) → **use it, skip docs entirely.**
2. Need YAML? Generate the skeleton with `$do` → edit. (pods, deployments, services)
3. Resource has NO imperative command (PV, PVC, NetworkPolicy, initContainers, tolerations…) → **search docs → copy the example → edit names/values → apply.** Never type it from memory.

**How to search fast:** in the docs search box, type the resource name + a keyword from the task. The FIRST result is almost always right. Then `Ctrl+F` on the page for `kind:` to jump straight to the copyable YAML block.

**Memorize these search terms (they land on pages with perfect copy-paste examples):**

| You need | Search on kubernetes.io | Copy the example titled/near |
|---|---|---|
| PV + PVC | `persistent volumes` | "Configure a Pod to Use a PersistentVolume" — has PV, PVC **and** pod-mount all on ONE page |
| NetworkPolicy | `network policies` | the big `NetworkPolicy` example (trim what you don't need) |
| initContainer | `init containers` | first `initContainers:` pod example |
| Taints/tolerations | `taint and toleration` | `tolerations:` snippet |
| ConfigMap/Secret in pod | `configure pod configmap` / `distribute credentials` | `envFrom` / `valueFrom` / volume examples |
| Probes | `liveness readiness` | `livenessProbe:` httpGet example |
| DaemonSet | `daemonset` | full manifest (delete the tolerations you don't need) |
| Ingress | `ingress` | "minimal ingress resource" |
| etcd backup | `operating etcd` | the `etcdctl snapshot save` command block |
| Upgrade steps | `upgrading kubeadm clusters` | copy commands in order, top to bottom |

**The edit ritual after every paste (10 seconds, saves the question):**
1. Change `metadata.name` to what the task demands (graded on exact name!)
2. Add/verify `namespace:`
3. Fix labels/selectors to match the task
4. Fix values: image, ports, sizes, paths
5. `k apply -f` → verify

> Labs below marked **📖 Docs shortcut** tell you the exact search + what to copy. Practice the *search → copy → edit* motion until it takes under 60 seconds — that's the skill, not memorizing YAML.

---

## LAB 1 — Create a Pod (the bread and butter) 🍞

**📋 Task:** Create a pod named `web-pod` in namespace `frontend` using image `nginx:1.27`. The container must be named `web-container`. The namespace does not exist yet.

**🧠 Think first:** Two traps here: (1) the namespace must be created FIRST, (2) the container name must be custom — `k run` names the container after the pod, so you need to edit the YAML or use a trick.

**✅ Solution:**
```bash
k create ns frontend

# Generate YAML, don't create yet
k run web-pod --image=nginx:1.27 -n frontend $do > pod.yaml

# Edit: change spec.containers[0].name from web-pod → web-container
vi pod.yaml

k apply -f pod.yaml
```
**WHY generate YAML instead of editing after?** A pod's container name is **immutable** — you can't change it on a running pod. Fix it before creation or you'll have to delete and recreate.

**🔍 Verify:**
```bash
k get pod web-pod -n frontend                                   # Running
k get pod web-pod -n frontend -o jsonpath='{.spec.containers[0].name}'   # web-container
```

**🎯 Outcome:** Pod `Running 1/1`, container name prints `web-container`. If it shows `web-pod` you missed the edit — delete and redo.

---

## LAB 2 — Deployment: create, scale, update, roll back 🔄

**📋 Task:** Create a deployment `api` in namespace `default` with image `nginx:1.26` and 3 replicas. Then update the image to `nginx:1.27` and record the change. Finally, scale to 5 replicas.

**🧠 Think first:** Pure imperative-command speed test. Zero YAML needed. This exact pattern appears in almost every CKA sitting.

**✅ Solution:**
```bash
k create deploy api --image=nginx:1.26 --replicas=3
k set image deploy/api nginx=nginx:1.27       # container name = image name without tag → "nginx"
k scale deploy api --replicas=5
```
**WHY `nginx=` in set image?** The syntax is `container-name=new-image`. `k create deploy` names the container after the image (minus registry/tag). If unsure: `k get deploy api -o jsonpath='{.spec.template.spec.containers[*].name}'`.

**🔍 Verify:**
```bash
k rollout status deploy/api            # "successfully rolled out"
k get deploy api                       # READY 5/5
k describe deploy api | grep Image     # nginx:1.27
k rollout history deploy/api           # revision 2 exists
```

**🎯 Outcome:** 5/5 pods ready on nginx:1.27, 2 revisions in history. Bonus: `k rollout undo deploy/api` returns you to 1.26 — try it, then roll forward again.

---

## LAB 3 — Expose an app with a Service 🌐

**📋 Task:** Deployment `api` (from Lab 2) must be reachable inside the cluster at port 8080, forwarding to container port 80. Create a ClusterIP service named `api-svc`. Then create a second service `api-np` of type NodePort exposing the same deployment on node port `30080`.

**🧠 Think first:** `port` = the service's port. `targetPort` = the container's port. NodePort adds a third: the port opened on every node (30000–32767). Confusing these three is the #1 networking mistake.

**✅ Solution:**
```bash
k expose deploy api --name=api-svc --port=8080 --target-port=80

# NodePort: expose can't set a SPECIFIC nodePort — generate + edit
k expose deploy api --name=api-np --port=8080 --target-port=80 --type=NodePort $do > svc.yaml
vi svc.yaml     # add "nodePort: 30080" under ports[0]
k apply -f svc.yaml
```

**🔍 Verify:**
```bash
k get ep api-svc         # MUST show pod IPs — empty endpoints = selector mismatch!
# Test from inside the cluster:
k run test --image=busybox:1.36 --rm -it --restart=Never -- wget -qO- api-svc:8080
k get svc api-np         # PORT(S) column shows 8080:30080/TCP
```

**🎯 Outcome:** The wget returns the nginx welcome HTML. **The `k get ep` check is your superpower** — if endpoints are empty, the service selector doesn't match the pod labels. Compare `k get svc api-svc -o yaml | grep -A2 selector` vs `k get pods --show-labels`.

---

## LAB 4 — Troubleshoot a broken pod 🔥 (highest-weight domain!)

**📋 Task:** A pod in namespace `prod` is not running. Find it, determine the cause, fix it. *(Setup: `k create ns prod; k run broken --image=nginx:1.99-fake -n prod` — do this yourself, then "forget" you did.)*

**🧠 Think first:** Troubleshooting is 30% of the exam. Burn this sequence into muscle memory: **get → describe → Events → logs**.

**✅ Solution:**
```bash
k get pods -n prod                       # STATUS: ImagePullBackOff / ErrImagePull
k describe pod broken -n prod            # Events: "pull access denied / not found" → bad image tag
# Fix the image in place:
k set image pod/broken broken=nginx:1.27 -n prod
```
**WHY does describe beat logs here?** `ImagePullBackOff` means the container never started — there ARE no logs. Logs only exist once a container has run. Match the symptom to the tool:

| Status | Meaning | Tool |
|---|---|---|
| `ImagePullBackOff` | bad image name/tag/registry | `describe` → Events |
| `CrashLoopBackOff` | container starts then dies | `logs` (add `--previous`!) |
| `Pending` | can't be scheduled | `describe` → Events (taints? resources?) |
| `CreateContainerConfigError` | missing ConfigMap/Secret | `describe` → Events |

**🔍 Verify:**
```bash
k get pod broken -n prod     # Running 1/1
```

**🎯 Outcome:** Pod goes `Running` within ~30s of the fix (backoff timer may delay it — patience or `k delete pod` + recreate). You just practiced the single most valuable exam skill.

---

## LAB 5 — Fix a crashing pod with logs 🪵

**📋 Task:** *(Setup: `k run crasher --image=busybox:1.36 -- sh -c "echo FATAL: config file /etc/app.conf missing; exit 1"`)*. Pod `crasher` is in CrashLoopBackOff. Find the error message it prints, save the exact message to `/tmp/error.txt`, then fix the pod so it stays running by making it sleep for 1 hour instead.

**🧠 Think first:** Exam LOVES "save output to a file" — they grade the file. And a pod's `command` is immutable → fix = delete + recreate.

**✅ Solution:**
```bash
k logs crasher > /tmp/error.txt              # container ran & printed before dying → logs exist
cat /tmp/error.txt                           # FATAL: config file /etc/app.conf missing

k delete pod crasher --grace-period=0 --force
k run crasher --image=busybox:1.36 -- sleep 3600
```
**WHY `--previous` matters:** if the container is mid-restart, plain `logs` may hit a container with no output yet. `k logs crasher --previous` shows the LAST dead container's logs. Try both.

**🔍 Verify:**
```bash
cat /tmp/error.txt        # contains the FATAL line
k get pod crasher         # Running, RESTARTS not increasing
```

**🎯 Outcome:** File has the exact error text; pod stable at 0 restarts. Note the speed trick: `--grace-period=0 --force` skips the 30s termination wait.

---

## LAB 6 — Node maintenance: drain & uncordon 🚧

**📋 Task:** Node `node01` requires maintenance. Safely evict all workloads from it so nothing is scheduled there, perform "maintenance" (nothing), then make it schedulable again.

**🧠 Think first:** Near-guaranteed exam question. Two flags you will ALWAYS need: `--ignore-daemonsets` (DaemonSet pods can't be evicted — they'd instantly return) and often `--delete-emptydir-data`.

**✅ Solution:**
```bash
k drain node01 --ignore-daemonsets --delete-emptydir-data
# drain = cordon (mark unschedulable) + evict pods gracefully

k get pods -o wide | grep node01     # only DaemonSet pods remain

k uncordon node01
```
**WHY not just `cordon`?** Cordon only blocks NEW pods; existing ones keep running. Drain evicts them. Exam wording: "no workloads running" → drain; "no new pods scheduled" → cordon.

**🔍 Verify:**
```bash
k get nodes    # during: node01 Ready,SchedulingDisabled → after uncordon: Ready
```

**🎯 Outcome:** Deployment pods moved to other nodes automatically (the Deployment controller recreated them elsewhere). Naked pods would be GONE — that's why production uses Deployments.

---

## LAB 7 — Scheduling: nodeSelector & taints 🧲

**📋 Task:** (a) Label `node01` with `disk=ssd` and create pod `fast` (image `nginx:1.27`) that runs ONLY on nodes with that label. (b) Taint `node01` with `env=prod:NoSchedule` and create pod `tolerant` that can still schedule there.

**🧠 Think first:** Labels+nodeSelector = pod CHOOSES node. Taints = node REJECTS pods (unless tolerated). Opposite directions — exams test whether you know which is which.

**📖 Docs shortcut:** search `taint and toleration` → copy the `tolerations:` block from the first example → paste under `spec:` → edit key/value/effect to match the task. Don't type it — indentation mistakes here are brutal.

**✅ Solution:**
```bash
# (a)
k label node node01 disk=ssd
k run fast --image=nginx:1.27 $do > fast.yaml
# add under spec:
#   nodeSelector:
#     disk: ssd
k apply -f fast.yaml

# (b)
k taint node node01 env=prod:NoSchedule
k run tolerant --image=nginx:1.27 $do > tol.yaml
# add under spec:
#   tolerations:
#   - key: env
#     operator: Equal
#     value: prod
#     effect: NoSchedule
k apply -f tol.yaml
```

**🔍 Verify:**
```bash
k get pod fast tolerant -o wide     # both on node01
# Negative test — pod WITHOUT toleration must avoid node01:
k run plain --image=nginx:1.27
k get pod plain -o wide             # on a different node (or Pending if node01 was the only worker)
```

**🎯 Outcome:** `fast` and `tolerant` land on node01; `plain` doesn't. Cleanup: `k taint node node01 env=prod:NoSchedule-` (trailing `-` removes the taint — classic exam gotcha).

---

## LAB 8 — ConfigMaps & Secrets into pods 🔐

**📋 Task:** Create ConfigMap `app-config` with `APP_MODE=production` and Secret `db-secret` with `DB_PASS=s3cret!`. Create pod `configured` (image `busybox:1.36`, command `sleep 3600`) that gets APP_MODE as an env var and mounts the secret at `/etc/creds`.

**📖 Docs shortcut:** the CM/Secret themselves are imperative (fast, no docs). For the pod wiring, search `configure pod configmap` → copy the `valueFrom.configMapKeyRef` block; search `distribute credentials securely` → copy the secret `volumes` + `volumeMounts` blocks. Edit names, done.

**✅ Solution:**
```bash
k create cm app-config --from-literal=APP_MODE=production
k create secret generic db-secret --from-literal=DB_PASS='s3cret!'

k run configured --image=busybox:1.36 $do -- sleep 3600 > pod.yaml
```
Edit `pod.yaml`:
```yaml
spec:
  containers:
  - name: configured
    image: busybox:1.36
    command: ["sleep","3600"]
    env:
    - name: APP_MODE
      valueFrom:
        configMapKeyRef:
          name: app-config
          key: APP_MODE
    volumeMounts:
    - name: creds
      mountPath: /etc/creds
      readOnly: true
  volumes:
  - name: creds
    secret:
      secretName: db-secret
```
```bash
k apply -f pod.yaml
```
**WHY quote the secret value?** `!` triggers bash history expansion — single quotes prevent silent corruption.

**🔍 Verify:**
```bash
k exec configured -- sh -c 'echo $APP_MODE'    # production
k exec configured -- cat /etc/creds/DB_PASS    # s3cret!
```

**🎯 Outcome:** Both values readable from inside the container. Remember: each secret KEY becomes a FILE named after the key.

---

## LAB 9 — PV, PVC, and mounting storage 💾

**📋 Task:** Create a PersistentVolume `pv-data` (1Gi, hostPath `/mnt/data`, accessMode ReadWriteOnce, storageClassName `manual`). Create PVC `pvc-data` requesting 500Mi from that class. Create pod `store` (nginx:1.27) mounting the claim at `/usr/share/nginx/html`.

**🧠 Think first:** Binding rules: storageClassName must MATCH, accessModes must MATCH, PV capacity ≥ PVC request. Any mismatch → PVC stuck `Pending` forever.

**📖 Docs shortcut:** search `persistent volumes` → open **"Configure a Pod to Use a PersistentVolume for Storage"** — this ONE page has copyable PV, PVC **and** the pod volumeMount. Copy all three, edit names/sizes/paths/storageClassName. This page alone is worth an entire exam question — know it cold.

**✅ Solution:** (no imperative command for PV/PVC — always copy from the docs page above)
```yaml
apiVersion: v1
kind: PersistentVolume
metadata: { name: pv-data }
spec:
  capacity: { storage: 1Gi }
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  hostPath: { path: /mnt/data }
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: pvc-data }
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  resources: { requests: { storage: 500Mi } }
```
```bash
k apply -f pv.yaml
k run store --image=nginx:1.27 $do > store.yaml
# add volumeMounts (mountPath: /usr/share/nginx/html, name: data)
# add volumes: - name: data / persistentVolumeClaim: { claimName: pvc-data }
k apply -f store.yaml
```

**🔍 Verify:**
```bash
k get pv,pvc          # both STATUS: Bound  ← the money check
k describe pod store | grep -A3 Mounts
k exec store -- sh -c 'echo hello > /usr/share/nginx/html/index.html'
k exec store -- cat /usr/share/nginx/html/index.html   # hello
```

**🎯 Outcome:** PV+PVC `Bound`, file writable through the mount. If PVC is `Pending`: `k describe pvc pvc-data` → Events tell you exactly which rule mismatched.

---

## LAB 10 — NetworkPolicy: lock down a pod 🛡️

**📋 Task:** In namespace `secure` run pods `db` (image nginx:1.27, label `app=db`) and `web` (label `app=web`). Create a NetworkPolicy `db-policy` so ONLY pods labeled `app=web` can reach `db` on TCP 80. All other ingress to `db` must be denied.

**🧠 Think first:** NetworkPolicies are whitelist-based: once ANY policy selects a pod, everything not explicitly allowed is denied. `podSelector` = who is protected. `ingress.from` = who may enter.

**📖 Docs shortcut:** search `network policies` → copy the big example → **delete** what you don't need (the `ipBlock`, `namespaceSelector`, and `egress` sections) → edit the selectors and port. Trimming a copied example is 3× faster and safer than composing one.

**✅ Solution:**
```bash
k create ns secure
k run db --image=nginx:1.27 -l app=db -n secure
k run web --image=nginx:1.27 -l app=web -n secure
```
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-policy
  namespace: secure
spec:
  podSelector:
    matchLabels: { app: db }
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels: { app: web }
    ports:
    - { protocol: TCP, port: 80 }
```

**🔍 Verify:**
```bash
DB_IP=$(k get pod db -n secure -o jsonpath='{.status.podIP}')
# allowed:
k exec web -n secure -- wget -qO- --timeout=3 $DB_IP     # returns HTML ✅
# denied:
k run intruder --image=busybox:1.36 -n secure --rm -it --restart=Never -- wget -qO- --timeout=3 $DB_IP   # times out ❌
```

**🎯 Outcome:** web succeeds, intruder times out. **Always do the negative test** — a policy that "exists" but doesn't block is a wrong answer that LOOKS right.

---

## LAB 11 — RBAC: ServiceAccount + Role + RoleBinding 👮

**📋 Task:** In namespace `dev` create ServiceAccount `app-sa`, a Role `pod-reader` that can `get`, `list`, `watch` pods, and bind them with RoleBinding `read-pods`. Prove the SA can list pods but cannot delete them.

**✅ Solution:** (all imperative — fastest RBAC method on earth)
```bash
k create ns dev
k create sa app-sa -n dev
k create role pod-reader --verb=get,list,watch --resource=pods -n dev
k create rolebinding read-pods --role=pod-reader --serviceaccount=dev:app-sa -n dev
```
**WHY `dev:app-sa`?** The `--serviceaccount` flag format is `namespace:name`. Forgetting the namespace prefix is the classic silent failure.

**🔍 Verify:**
```bash
k auth can-i list pods   -n dev --as=system:serviceaccount:dev:app-sa    # yes
k auth can-i delete pods -n dev --as=system:serviceaccount:dev:app-sa    # no
k auth can-i list pods --as=system:serviceaccount:dev:app-sa -n default  # no (Role is namespaced!)
```

**🎯 Outcome:** yes / no / no. `k auth can-i --as=` is the official grading method — if it says yes, you scored the points.

---

## LAB 12 — etcd backup & restore 💽 (memorize this cold)

**📋 Task:** Take a snapshot of etcd to `/opt/etcd-backup.db`. (On a kubeadm cluster / killercoda controlplane.)

**📖 Docs shortcut:** search `operating etcd clusters` → `Ctrl+F` "snapshot save" → copy the command → swap in the cert paths from `/etc/kubernetes/manifests/etcd.yaml`. Memorizing is faster, but the docs are your safety net.

**✅ Solution:**
```bash
# All three cert paths come from the etcd static pod manifest if you forget:
cat /etc/kubernetes/manifests/etcd.yaml | grep -E "cert|key|ca"

ETCDCTL_API=3 etcdctl snapshot save /opt/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
```
Restore (know the shape; full restore rarely graded end-to-end):
```bash
etcdutl snapshot restore /opt/etcd-backup.db --data-dir=/var/lib/etcd-restore
# (etcdutl = modern tool; ETCDCTL_API=3 etcdctl snapshot restore ... also works, prints a deprecation warning)
# then edit /etc/kubernetes/manifests/etcd.yaml → change hostPath volume to /var/lib/etcd-restore
```

**🔍 Verify:**
```bash
ETCDCTL_API=3 etcdctl snapshot status /opt/etcd-backup.db --write-out=table
ls -lh /opt/etcd-backup.db     # non-zero size
```

**🎯 Outcome:** Table prints hash/revision/keys/size. The 3 certs + endpoint are pure memorization — this is FREE marks if you drilled it, zero if you didn't.

---

## LAB 13 — Cluster upgrade with kubeadm ⬆️

**📋 Task:** Upgrade the control plane from its current version to the next minor version (e.g. 1.34 → 1.35), then upgrade kubelet on the node.

**📖 Docs shortcut:** search `upgrading kubeadm clusters` — this page IS the answer. Copy each command block top-to-bottom, changing only the version number. Do NOT do this from memory in the exam; the page exists precisely so you don't have to.

**✅ Solution (control plane):**
```bash
k drain controlplane --ignore-daemonsets

apt update && apt-cache madison kubeadm | head        # find target version
apt-get install -y kubeadm=1.35.0-*                   # 1) upgrade kubeadm FIRST
kubeadm upgrade plan                                  # 2) preview
kubeadm upgrade apply v1.35.0                         # 3) upgrade control plane

apt-get install -y kubelet=1.35.0-* kubectl=1.35.0-*  # 4) then kubelet+kubectl
systemctl daemon-reload && systemctl restart kubelet  # 5) restart kubelet

k uncordon controlplane
```
**WHY this exact order?** kubeadm must be new before it can upgrade the cluster; kubelet is upgraded after the control plane (kubelet may never be newer than the API server). Order = the grade.

**🔍 Verify:**
```bash
k get nodes     # VERSION column shows v1.35.0, node Ready
```

**🎯 Outcome:** Node reports the new version and returns to `Ready`. On worker nodes it's the same except `kubeadm upgrade node` instead of `apply`.

---

## LAB 14 — Fix a dead node (kubelet down) 🩺

**📋 Task:** *(Setup on killercoda: ssh to node01 and run `systemctl stop kubelet`.)* Node `node01` is NotReady. Diagnose and fix.

**✅ Solution:**
```bash
k get nodes                      # node01 NotReady
ssh node01
systemctl status kubelet         # inactive (dead)
systemctl start kubelet
systemctl enable kubelet         # survive reboots — exams check this
```
If start FAILS, dig deeper:
```bash
journalctl -u kubelet --no-pager | tail -20    # read actual error
# common: wrong path in /var/lib/kubelet/config.yaml or bad /etc/kubernetes/kubelet.conf
```

**🔍 Verify:**
```bash
exit               # back to controlplane — ALWAYS exit the ssh session!
k get nodes        # node01 Ready (within ~30s)
```

**🎯 Outcome:** Node flips to `Ready`. 90% of NotReady questions are just "kubelet stopped." The other 10% are readable in `journalctl` — the answer is always written in the logs.

---

## LAB 15 — Multi-container pod with initContainer + sidecar 🧩

**📋 Task:** Create pod `combo`: an initContainer `setup` (busybox:1.36) writes `ready` to `/work/status.txt`, then main container `app` (busybox:1.36) runs `sh -c "cat /work/status.txt && sleep 3600"`. Share the file via an emptyDir.

**📖 Docs shortcut:** search `init containers` → copy the first pod example with `initContainers:` → rename containers, swap the commands, add the `emptyDir` volume + two `volumeMounts`. Faster workflow: generate the base with `k run combo --image=busybox:1.36 $do -- sh -c "..." > combo.yaml`, then paste just the `initContainers:` block from the docs into it.

**✅ Solution:**
```yaml
apiVersion: v1
kind: Pod
metadata: { name: combo }
spec:
  initContainers:
  - name: setup
    image: busybox:1.36
    command: ["sh","-c","echo ready > /work/status.txt"]
    volumeMounts: [{ name: work, mountPath: /work }]
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh","-c","cat /work/status.txt && sleep 3600"]
    volumeMounts: [{ name: work, mountPath: /work }]
  volumes:
  - name: work
    emptyDir: {}
```
**WHY emptyDir?** It lives as long as the POD (not the container), so data written by the initContainer survives into the main container. That's the whole pattern.

**🔍 Verify:**
```bash
k get pod combo          # Init:0/1 → PodInitializing → Running
k logs combo             # ready       ← proof the file crossed containers
k logs combo -c setup    # (empty — it echoed to a file, not stdout)
```

**🎯 Outcome:** `k logs combo` prints `ready`. Remember `-c <name>` to target a specific container — required whenever a pod has more than one.

---

## 🏁 Scoring yourself

| Labs solved without peeking | Verdict |
|---|---|
| 13–15 | 💪 Exam-ready. Book it. |
| 9–12  | Almost — redo the ones you missed tomorrow. |
| ≤8    | Re-read the matching modules, then rerun ALL labs. |

**The exam mindset in one line:** *read the task → check what namespace/context → do it imperatively if possible → else search docs, copy, edit → VERIFY the end state → next question.* Verification is not optional; it's how you know you banked the points.

**And the docs mindset:** you're not tested on memorizing YAML — you're tested on producing a working end state fast. Imperative commands first; docs copy-paste for everything else. Practice the search terms in the table above during EVERY lab so that in the exam your fingers already know the way.

Next stop: **09-MOCK-EXAM.md — the Mock Exam** (2h, timed, no peeking).
