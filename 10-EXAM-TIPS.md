# 🏆 Exam Tips, Tricks & Time Management

## Before the Exam
- **PSI Secure Browser** — install & test it a day early. ID ready, clean desk, webcam room scan.
- The exam runs in a **remote desktop** (XFCE Linux + terminal + ONE Firefox tab allowed for kubernetes.io/docs, helm.sh/docs, and related official docs).
- Copy/paste in exam terminal: `Ctrl+Shift+C` / `Ctrl+Shift+V` (or right-click). Practice this!
- If you bought the exam, use your 2 free **killer.sh** sessions — the simulator is HARDER than the real exam. Score 60%+ there = you'll pass the real one.

## First 60 Seconds of the Exam — Setup

The exam terminal already has `alias k=kubectl` and autocomplete. Add:
```bash
export do="--dry-run=client -o yaml"     # usage: k run p1 --image=nginx $do > p.yaml
export now="--force --grace-period=0"    # usage: k delete pod p1 $now
```
Vim tips (default editor):
```bash
# if YAML pasting is misbehaving:
echo "set paste" >> ~/.vimrc
# fix tabbing:
echo -e "set tabstop=2\nset shiftwidth=2\nset expandtab" >> ~/.vimrc
```

## Time Management (2h, 15–20 questions)

1. **~6 min per question average.** If stuck >8 min → FLAG it (exam UI has flags), move on, return later.
2. Do EASY questions first pass, hard ones second pass. Points are points.
3. High-weight questions (7–13%) deserve more time; a 4% question does not deserve 15 minutes.
4. **ALWAYS run the context switch command** shown at the top of each question (`kubectl config use-context ...`). Wrong cluster = 0 points even with a perfect answer.
5. If a question says "ssh node01" — do the work there, then **exit back** to the main terminal before the next question.
6. Don't clean up test resources unless asked — no penalty for extra objects, but deleting the wrong thing can cost you.

## Speed Tricks (muscle memory — practice until automatic)

```bash
# generate & edit instead of writing YAML from scratch:
k run p1 --image=nginx $do > p.yaml
k create deploy d1 --image=nginx --replicas=3 $do > d.yaml
k expose deploy d1 --port=80 $do > s.yaml
k create job j1 --image=busybox $do -- sh -c "echo hi" > j.yaml
k create cronjob c1 --image=busybox --schedule="*/1 * * * *" $do -- sh -c "echo hi" > cj.yaml
k create role r1 --verb=get,list --resource=pods $do
k create ingress i1 --rule="host/path*=svc:80" $do

# quick in-place edits:
k edit deploy d1                       # live edit
k set image deploy/d1 nginx=nginx:1.26
k scale deploy d1 --replicas=5
k label pod p1 tier=web
k annotate pod p1 note=hello

# fast facts:
k explain pod.spec.containers.livenessProbe   # field docs without leaving terminal
k api-resources | grep -i <thing>             # find apiVersion + short name
k get po -A --no-headers | wc -l              # count things
```

## Docs Navigation (allowed & essential)

Bookmark-worthy searches on kubernetes.io/docs (type in the search box):
| Need | Search term |
|---|---|
| Pod/volume YAML | "volumes" or "persistent volumes" |
| NetworkPolicy | "network policies" (copy the full example) |
| Affinity | "assign pods nodes affinity" |
| etcd backup | "operating etcd clusters" (has the etcdctl commands) |
| Cluster upgrade | "upgrading kubeadm clusters" |
| RBAC | "rbac" |
| Ingress | "ingress" |
| Gateway API | "gateway api" |
| CSR/users | "certificate signing requests" |
| DaemonSet | "daemonset" |

**Skill: Ctrl+F on the docs page → copy YAML block → paste → adapt names.** Practice this workflow — it's faster than memorizing.

## Verification Habit (free points insurance)

After EVERY task, verify:
```bash
k get <thing> -o wide          # exists? right node/ns?
k describe <thing> | tail      # events clean?
k get pod <p> -o jsonpath='{.spec.containers[0].image}'   # exact field asked?
```
The grader checks the END STATE of the cluster. A typo'd namespace = 0. Verify!

## Common Traps — fully explained (learn from others' pain)

Each gotcha below has: **the scenario** (how it happens), **the symptom** (what you'll see), **the fix + prevention habit**, and — most importantly — **💡 why Kubernetes behaves this way**. If you understand the mechanism, you don't need to memorize the trap: you'll simply see it coming. Read these slowly; each one is a small lesson, not a bullet point.

### 1. The missing `-n <namespace>` — the silent zero
**Scenario:** Task says "create pod X in namespace `project-a`". You create it perfectly… in `default`, because you forgot `-n project-a`.
**Symptom:** NONE. Everything looks fine. `k get pods` even shows it (you're in default!). The grader checks `project-a` → finds nothing → **0 points, and you'll never know why.**
**Overcome:** Habit: the FIRST thing you extract from every question is the namespace. Say it out loud, type `-n <ns>` into your command *before* the rest. Verify with `k get pod X -n project-a` — force yourself to type the namespace in the verify too. Optional safety net: `k config set-context --current --namespace=project-a` at the start of the question (then reset after).
**💡 Why it works this way:** Think of namespaces as separate folders inside the cluster — same cluster, walled-off drawers. Every single kubectl command operates on exactly ONE namespace, and if you don't name one, kubectl silently uses whatever your current context says (almost always `default`). Kubernetes cannot warn you, because from its point of view nothing is wrong — you asked for a pod in default, you got a pod in default. Only the *grader*, opening the `project-a` drawer, sees it's empty. This is why the trap is "silent": the mistake and the feedback happen in two different drawers.

### 2. Wrong context — a perfect answer on the wrong cluster
**Scenario:** Each question starts with `kubectl config use-context k8s-c2`. You skip it because "I'm probably already there" — you're not; the previous question switched you.
**Symptom:** None during the question. 0 points at grading.
**Overcome:** Non-negotiable ritual: **copy-paste the context line before reading the rest of the question.** Every single time, even if you "know" you're on it. Verify: `k config current-context`. This is the single most repeated advice from people who failed once.
**💡 Why it works this way:** Your kubeconfig file (`~/.kube/config`) can hold connections to MANY clusters. A "context" is just a saved bookmark: *this cluster + this user + this default namespace*. The exam wires several independent clusters into one kubeconfig, and `use-context` moves the bookmark. kubectl has no idea questions exist — it just faithfully sends every command to wherever the bookmark currently points. So a "perfect answer on the wrong cluster" isn't an error to Kubernetes at all; it's only an error against the exam's expectations. The bookmark never resets itself between questions — that's why the ritual must be yours.

### 3. Editing immutable pod fields — the `kubectl edit` trap
**Scenario:** Task: change a pod's image/command/container name. You run `k edit pod p1`, make the change, save — and get `Forbidden: pod updates may not change fields other than image...`.
**Symptom:** Editor shows the error and says the failed edit was saved to `/tmp/kubectl-edit-XXXX.yaml`.
**Overcome:** Don't panic and don't retype anything! That temp file already contains your edit. Just:
```bash
k replace -f /tmp/kubectl-edit-XXXX.yaml --force
```
`--force` deletes the pod and recreates it with your change. (Alternative from scratch: `k get pod p1 -o yaml > p.yaml` → edit → `k replace -f p.yaml --force`.) Know which pod fields ARE mutable: `image` only. Everything else = delete+recreate.
**💡 Why it works this way:** A running pod is a real Linux process on a real node — you can't reach into a live process and change what command it was started with, and the scheduler already made its placement decision based on the original spec. So Kubernetes treats pods as *disposable*: change = replace. This is also exactly WHY Deployments exist — they do the delete-and-recreate dance for you (that's what a "rollout" is). So when the exam gives you a naked pod to modify, it's really testing whether you know pods are throwaway objects. The `/tmp/kubectl-edit-XXXX.yaml` rescue works because kubectl never throws your edit away — it saves your rejected version to disk precisely so you can replace with it.

### 4. Deployment selector ≠ template labels — instant rejection
**Scenario:** You hand-write or heavily edit a Deployment. `spec.selector.matchLabels` says `app: web` but `spec.template.metadata.labels` says `app: frontend`.
**Symptom:** `The Deployment "x" is invalid: spec.template.metadata.labels: Invalid value ... selector does not match template labels` — it won't even create.
**Overcome:** These two label blocks must be IDENTICAL. When editing, change both or neither. Prevention: always generate deployments with `k create deploy $do` — the generator guarantees they match. Also note: a Deployment's selector is **immutable** after creation — if you must change it, delete and recreate.
**💡 Why it works this way:** A Deployment doesn't "own" its pods through some hidden link — it finds them by *searching for labels*. The `selector` is its search query ("which pods are mine?"), and `template.labels` are the name tags it sticks on every pod it creates. Now imagine they don't match: the Deployment creates a pod tagged `app: frontend`, then searches for `app: web`, finds zero pods, concludes "I need more replicas!", creates another… forever. Kubernetes refuses the manifest upfront specifically to prevent that runaway loop. Once you see the selector as a search query, the rule "both blocks identical" stops being a rule to memorize and becomes obvious.

### 5. NetworkPolicy: one dash vs two — AND vs OR
**Scenario:** Task: "allow traffic from pods labeled app=web IN namespace ns1." You write two separate `-` items → now it allows app=web pods from ANYWHERE **plus** ALL pods from ns1. Too permissive = wrong answer.
```yaml
# AND (one rule, selectors merged — pod must match BOTH):
- from:
  - namespaceSelector: { matchLabels: { kubernetes.io/metadata.name: ns1 } }
    podSelector: { matchLabels: { app: web } }        # ← NO dash: same list item

# OR (two rules — matching EITHER gets in):
- from:
  - namespaceSelector: { matchLabels: { kubernetes.io/metadata.name: ns1 } }
  - podSelector: { matchLabels: { app: web } }        # ← dash: separate item
```
**Overcome:** Read the task's wording: "pods with label X **in** namespace Y" = AND = no second dash. "pods with label X **or** anything in namespace Y" = OR = dash. After applying, run the positive AND negative connectivity tests (Lab 10) — that catches it every time.
**💡 Why it works this way:** This isn't NetworkPolicy magic — it's plain YAML grammar. A `-` starts a NEW item in a list. Keys written *inside the same item* (no new dash) all describe one thing together, so both conditions must be true — AND. Separate items are alternatives the policy checks one by one — OR. English analogy: a guest list that says "Alice from accounting" (one entry, both facts about the same person) vs "Alice; anyone from accounting" (two entries, either gets in). The exam loves this because the two YAMLs differ by ONE character yet mean opposite security postures — and only the negative connectivity test reveals which one you actually wrote.

### 6. `kubectl drain` refuses to run
**Scenario:** `k drain node01` errors: `cannot delete DaemonSet-managed Pods` and/or `cannot delete Pods with local storage`.
**Symptom:** Drain aborts; nothing was evicted. People panic and think the node is broken.
**Overcome:** This is NORMAL — DaemonSet pods can't be evicted (their controller would recreate them on the same node instantly), so drain wants explicit permission to skip them:
```bash
k drain node01 --ignore-daemonsets --delete-emptydir-data
```
If it STILL complains about a naked pod (no controller), add `--force` (that pod is gone forever — fine in the exam if the task says to drain).
**💡 Why it works this way:** `drain` is two actions: cordon the node (no NEW pods), then politely *evict* every pod so its controller can recreate it elsewhere. The refusals are drain being honest with you about the exceptions: **DaemonSet pods** are pinned to this node by design — evict one and its controller instantly puts it back on the SAME node, so eviction is pointless; the flag says "I know, skip them." **emptyDir pods** carry data that lives only as long as the pod — eviction destroys it; the flag says "I accept the data loss." **Naked pods** have no controller — nobody will recreate them anywhere; `--force` says "I accept they're gone for good." So drain isn't broken when it refuses — it's asking for informed consent, and the flags are you giving it.

### 7. Static pod on the wrong node
**Scenario:** Task: "create a static pod on node01." You create the YAML in `/etc/kubernetes/manifests/` — of the **controlplane**, because you forgot to ssh.
**Symptom:** Pod appears but with suffix `-controlplane` instead of `-node01`. Grader wants it on node01 → 0.
**Overcome:** Static pods are managed by the **kubelet of the node where the file lives**. Ritual: `ssh node01` FIRST, then write the file, then `exit`. Verify from the main terminal: `k get pods -o wide` — the pod's name suffix and NODE column must show node01. Bonus: pod not appearing at all? Check the manifests path in that node's kubelet config (`staticPodPath` in `/var/lib/kubelet/config.yaml`).
**💡 Why it works this way:** Normal pods are born in the API server and then assigned to a node. Static pods are the complete opposite: they **never go through the API at all**. Each node's kubelet watches its own local `/etc/kubernetes/manifests/` folder and runs whatever YAML appears there — no scheduler, no API, purely local. The pod you later see in `kubectl get pods` is just a read-only "mirror" the kubelet reports upward so you're aware it exists (that's also where the `-nodename` suffix comes from). Understand this and the trap explains itself: the FILE'S LOCATION *is* the scheduling decision. Put the file on the controlplane, and the controlplane's kubelet — the only one who can see it — runs it. This mechanism is also why the control plane itself (apiserver, etcd…) runs as static pods: they must start even when there's no API server yet to talk to.

### 8. Changed kubelet config, nothing happened
**Scenario:** You fix `/var/lib/kubelet/config.yaml` or a systemd unit but the node stays broken.
**Symptom:** Same error persists; you start doubting your (correct) fix.
**Overcome:** kubelet only reads config at startup. ALWAYS follow any kubelet/systemd file change with:
```bash
systemctl daemon-reload && systemctl restart kubelet
systemctl status kubelet        # confirm active (running)
```
`daemon-reload` re-reads unit files; `restart` re-reads kubelet config. Do both — it costs 5 seconds and removes all doubt.
**💡 Why it works this way:** A running program reads its config file ONCE, at startup, into memory — after that, the file on disk and the copy in memory are two separate things. Editing the file changes the disk; the running kubelet keeps happily using its stale in-memory copy. Same story one level up: systemd caches all the `.service` unit files in memory too. So there are two caches to bust: `daemon-reload` makes systemd re-read unit files, `restart kubelet` kills the process so it relaunches and re-reads its own config. This isn't Kubernetes-specific — it's how virtually every Linux service works, which is why the "edit → reload → restart → status" sequence will serve you far beyond this exam.

### 9. etcdctl "connection refused / context deadline exceeded"
**Scenario:** You run `etcdctl snapshot save` without the cert flags.
**Symptom:** `Error: context deadline exceeded` or TLS handshake errors. Looks like etcd is broken — it isn't; you're just knocking without a key.
**Overcome:** etcd requires mutual TLS. All three flags + endpoint, every time:
```bash
--endpoints=https://127.0.0.1:2379 \
--cacert=/etc/kubernetes/pki/etcd/ca.crt \
--cert=/etc/kubernetes/pki/etcd/server.crt \
--key=/etc/kubernetes/pki/etcd/server.key
```
Forgot the paths? They're written in `/etc/kubernetes/manifests/etcd.yaml` (grep for `cert`). That file is your cheat sheet on every kubeadm cluster.
**💡 Why it works this way:** etcd stores the ENTIRE cluster — every secret, every credential, everything. So it doesn't just encrypt its connections, it demands **mutual TLS**: the client must prove its identity with a certificate before etcd will even say hello. Your three flags are exactly that handshake: `--cacert` = "how I verify the server is the real etcd", `--cert`/`--key` = "my own ID card proving I'm allowed in." Miss them and etcd doesn't reply "permission denied" — it simply never completes the handshake, and your client waits in silence until the deadline. That's why the error is a confusing *timeout* rather than an honest auth error, and why people wrongly conclude etcd is down. The paths live in etcd.yaml because that's the same manifest the real etcd process starts from — its flags ARE the correct answers.

### 10. PVC stuck Pending forever
**Scenario:** You create a PV and a PVC; the PVC never binds.
**Symptom:** `k get pvc` shows `Pending` for minutes. No error anywhere obvious.
**Overcome:** Binding needs THREE matches — check them in this order:
1. `storageClassName` identical on both (⚠️ empty string and `manual` are DIFFERENT classes — an unset PVC class won't bind to a `manual` PV);
2. `accessModes` compatible (PVC's mode must be offered by the PV);
3. PV capacity ≥ PVC request.
Debug: `k describe pvc <name>` → Events state exactly what's missing. Fastest fix in the exam: make the PVC's class/modes literally identical to the PV's.
**💡 Why it works this way:** Binding is matchmaking: the PVC is a dating profile ("I need ≥500Mi, ReadWriteOnce, class `manual`") and a controller continuously scans all PVs for a compatible match. `storageClassName` is a *hard filter* — and here's the subtlety that catches everyone: an empty/unset class doesn't mean "any class", it means "the class literally named empty-string". Two different classes never match, period. And why no error message? Because Pending is a legitimate, normal state — in clouds with dynamic provisioning, a matching PV may be created seconds later, so the controller patiently waits forever rather than giving up. It can't know your PV is never coming. The Events in `describe pvc` are the controller thinking out loud — that's where the real reason always is.

### 11. `ssh node01` and never coming back
**Scenario:** You ssh to a node for a task, fix it, then start the NEXT question still inside node01 — where `kubectl` doesn't work or hits the wrong cluster.
**Symptom:** `The connection to the server localhost:8080 was refused` on your next kubectl command.
**Overcome:** That error = "you're not on the controlplane/student terminal." Type `exit` (maybe twice). Make it a reflex: **finish node task → exit → verify prompt hostname** before touching the next question.
**💡 Why it works this way:** kubectl finds the cluster by reading `~/.kube/config`. That file exists in your home directory on the student/controlplane machine — but when you ssh into a worker node you get a *different* home directory with no kubeconfig at all. With nothing telling it where the API server is, kubectl falls back to its ancient built-in default: `localhost:8080` — and nothing listens there on a modern cluster. So the scary "connection refused" message really just means *"there is no kubeconfig here"*, which decodes to *"you're on the wrong machine."* Once you know that translation, this error becomes your friend: the instant you see `localhost:8080`, your fingers should type `exit` before your brain even finishes reading it.

### 12. Editing the live object when the task says "edit the file"
**Scenario:** Task: "fix the broken manifest at /root/app.yaml and apply it." You instead `k edit` the live resource. Cluster state is right, but the grader ALSO checks the file → partial or zero credit.
**Overcome:** Do exactly what's written: edit the file at the given path, then `k apply -f /root/app.yaml`. When a path is mentioned, the path is part of the answer.
**💡 Why it works this way:** The exam is graded by scripts, and each script checks specific artifacts: sometimes only the cluster's end state, sometimes the *contents of a file at an exact path*, sometimes both. The question's wording is literally a description of what the script will look at — "save the output to /opt/x.txt" means a script will `cat /opt/x.txt`; "fix the manifest at /root/app.yaml" means a script will inspect that file AND the cluster. Achieving the right cluster state through a different route (like `k edit`) leaves the file untouched, so half the checks fail. Rule of thumb: **every noun in the task — names, namespaces, paths, ports — is a grading criterion.** Do what's written, exactly where it's written.

## Final-Night Checklist (memorize cold)

- [ ] `k run/create deploy/expose/create role/rolebinding` one-liners
- [ ] `--dry-run=client -o yaml` reflex
- [ ] etcd backup command (3 certs + endpoint)
- [ ] etcd restore (--data-dir + edit etcd.yaml hostPath)
- [ ] drain / cordon / uncordon
- [ ] Upgrade sequence: kubeadm → upgrade apply|node → drain → kubelet → uncordon
- [ ] Node NotReady → ssh → systemctl status/start kubelet → journalctl -u kubelet
- [ ] Empty endpoints = selector mismatch
- [ ] Pod statuses table (Pending / ImagePullBackOff / CrashLoopBackOff / CreateContainerConfigError)
- [ ] `k auth can-i ... --as=...` for RBAC verification
- [ ] Static pods live in /etc/kubernetes/manifests/
- [ ] taints: `k taint node n1 k=v:NoSchedule` and remove with trailing `-`

## Mindset
- 66% to pass. You do NOT need perfection. Bank the easy 60% first, then fight for the rest.
- The docs are open. You're not being tested on memory — you're tested on **doing**.
- Flag, skip, return. Never let one question eat 20 minutes.
- You have a FREE RETAKE. Pressure off. Go get it. 🚀