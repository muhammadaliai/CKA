# Module 14: The 19 Real-Style Questions (markdjones82/CKA-PREP-2025-v2)

> The repo is cloned at `external-repos/CKA-PREP-2025-v2/` — each `Question-N-*/` folder has `LabSetUp.bash` (builds the scenario), `Questions.bash` (the task), `SolutionNotes.bash` (answer key) and `validate.bash` (grader). Run the LabSetUp on a killercoda/playground cluster, solve cold, then validate.
>
> This module walks EVERY question: where the course already prepped you (module refs), the solving approach, and — for the handful of topics the repo tests that go beyond the core modules — a full teach-through.

---

## Coverage map at a glance

| # | Topic | Course coverage | Status |
|---|---|---|---|
| 1 | PVC reuse of retained PV | M5 (§5.2, Drill 5 claimRef!) | ✅ covered |
| 2 | Helm template ArgoCD, no CRDs | 11-CHEATSHEET Helm section | ⚠️ taught fully below |
| 3 | Sidecar container (native) | M2 + 12-DEEP-DIVE §sidecar | ✅ covered |
| 4 | Resource sizing across replicas | M2 requests/limits | ⚠️ formula taught below |
| 5 | HPA + stabilization window | 12-DEEP-DIVE §3 | ⚠️ behavior field below |
| 6 | CRDs: list + `kubectl explain` | 12-DEEP-DIVE §4 | ⚠️ explain trick below |
| 7 | PriorityClass + patch | M3 §3.9 | ⚠️ value trick below |
| 8 | Install a CNI from manifest | M4 CNI concept | ⚠️ install steps below |
| 9 | cri-dockerd + sysctl | not covered | 🆕 taught fully below |
| 10 | Taints & tolerations | M3 Drill 3 — identical | ✅ covered |
| 11 | Ingress → Gateway API migration | M4 §4.4 + 12-DEEP-DIVE §8 | ⚠️ TLS listener below |
| 12 | Ingress + NodePort + /etc/hosts | M4 Drill 6 | ✅ covered |
| 13 | Pick least-permissive NetworkPolicy | M4 §NetPol | ⚠️ reading skill below |
| 14 | StorageClass default patch | M5 §SC | ⚠️ annotation below |
| 15 | apiserver → wrong etcd port | M8 Drill 1 — same mechanic | ✅ covered |
| 16 | NodePort with named ports | M4 §Services | ✅ covered |
| 17 | TLS ConfigMap + rollout restart | M6 Drill 4 — same trap! | ✅ covered |
| 18 | `kubectl patch` only | not covered as a tool | 🆕 taught fully below |
| 19 | Resource requests = node÷replicas | same as Q4 | ⚠️ formula below |

The ✅ rows: solve them with what you know; they're listed briefly for mapping. The ⚠️/🆕 rows get full treatment.

---

## Q1 — MariaDB + retained PV (✅ M5)

**Task:** deployment was deleted; ONE retained PV exists; create PVC `mariadb` (RWO, 250Mi) in ns `mariadb`, wire `~/mariadb-deploy.yaml` to it, apply.

**The trap you've already drilled (M5 Drill 5):** a previously-used PV is `Released`, and a Released PV will NOT bind a new PVC — its `claimRef` still points at the dead claim.

```bash
kubectl get pv                                    # status Released? → clear the claimRef:
kubectl patch pv <pv-name> -p '{"spec":{"claimRef":null}}'
# PVC: request ≤ PV size, accessModes matching, storageClassName matching the PV
# (if PV has storageClassName: "", the PVC needs storageClassName: "" explicitly — M5 Drill 4)
kubectl apply -f pvc.yaml && kubectl get pvc -n mariadb    # Bound
vi ~/mariadb-deploy.yaml     # volumes: persistentVolumeClaim: claimName: mariadb
kubectl apply -f ~/mariadb-deploy.yaml && kubectl get pods -n mariadb
```

---

## Q2 — Helm: template ArgoCD WITHOUT CRDs (🆕 full teach)

**Task:** add repo `argocd` → ns `argocd` → render chart `argo-cd` version 7.7.3 with CRDs disabled → save to `/root/argo-helm.yaml`.

**What Helm is, in one paragraph:** a package manager for Kubernetes. A **chart** = a bundle of YAML templates + a `values.yaml` of knobs. `helm install` renders the templates with your values and applies them; `helm template` renders them to stdout WITHOUT applying — which is exactly what this task wants (generate the manifest as a file).

```bash
helm repo add argocd https://argoproj.github.io/argo-helm     # name  URL
helm repo update
kubectl create namespace argocd
helm template argocd argocd/argo-cd --version 7.7.3 \
  --set crds.install=false --namespace argocd > /root/argo-helm.yaml
```

**The CRD twist (the actual point of the question):** you'd expect `--skip-crds` to skip CRDs — but that flag only skips charts' special `crds/` directory. The argo-cd chart ships CRDs as *ordinary templates* gated by a chart VALUE. So the reliable method is: find the value, set it false.

```bash
helm show values argocd/argo-cd --version 7.7.3 | grep -i crd -B2 -A4
# → crds:
#     install: true        ← this is the knob
# hence: --set crds.install=false
```

**Helm commands worth memorizing (the exam's Helm question is always one of these):**

```bash
helm repo add <name> <url>  /  helm repo update  /  helm repo list
helm search repo <name> --versions          # list all chart versions
helm show values <repo>/<chart> --version X # inspect the knobs
helm install <release> <repo>/<chart> -n ns --set key=val
helm template <release> <repo>/<chart> ...  # render only, no cluster contact
helm list -A                                 # what's installed
helm upgrade <release> <repo>/<chart> --version Y
helm uninstall <release> -n ns
```

Lesson: `template` vs `install` (render vs apply) and "grep the values for the knob" are the two Helm skills this question — and the real exam — test.

---

## Q3 — Sidecar container (✅ M2 / 12-DEEP-DIVE)

**Task:** add sidecar `sidecar` (busybox:stable) to the wordpress deployment running `/bin/sh -c "tail -f /var/log/wordpress.log"`.

The modern answer is the **native sidecar**: an INIT container with `restartPolicy: Always` (K8s ≥1.28) — starts before the app, runs forever alongside it:

```yaml
spec:
  template:
    spec:
      initContainers:
      - name: sidecar
        image: busybox:stable
        restartPolicy: Always            # ← this line turns init into sidecar
        command: ["/bin/sh","-c","tail -F /var/log/wordpress.log"]
        volumeMounts:
        - name: logs
          mountPath: /var/log
```

Both containers must mount the SAME volume (emptyDir) or the sidecar tails a file that doesn't exist (M5 Drill 7). Repo's pro tip: use `tail -F` (capital) — it survives log rotation; `-f` can silently stop.

---

## Q4 & Q19 — Resource requests sized from the NODE (⚠️ the formula)

**Task pattern (appears twice in the repo — it's a real exam favorite):** a deployment with 3 replicas; set each pod's requests so the 3 pods *evenly divide the node's resources*, leaving overhead for system pods.

**The formula: `(allocatable − system overhead) ÷ replicas`, round DOWN.**

```bash
# 1. what does the node have?
kubectl describe node <node> | grep -A6 Allocatable
#   cpu: 3            → 3000m
#   memory: ...Ki     → convert (÷1024 ≈ Mi)

# 2. what do system pods already request? (kube-proxy, coredns, CNI…)
kubectl describe node <node> | grep -A10 'Allocated resources'
#   e.g. ~600m CPU, ~250Mi already spoken for

# 3. divide the remainder:
#   CPU: (3000m − 600m) / 3 = 800m per pod
#   Mem: (available − overhead) / 3, round down
# ⚠ requests must be ≤ existing limits — if the math exceeds a limit, go just under it.

# 4. apply — fastest tool:
kubectl -n <ns> set resources deployment/<name> --containers=<cname> \
  --requests=cpu=800m,memory=300Mi
kubectl rollout status deployment <name> -n <ns>
```

Q4's extra wrinkle: scale to 0 first, make init containers' resources IDENTICAL to main containers', scale back to 3 (`kubectl scale deployment w --replicas=0` … `--replicas=3`).

Lesson: only REQUESTS drive scheduling (M2/M3) — that's why the question is about requests. `describe node` is where both numbers (allocatable, current allocation) live. Round down; leave headroom.

---

## Q5 — HPA with a downscale stabilization window (⚠️ the behavior field)

**Task:** HPA `apache-server` in ns `autoscale`, target deployment `apache-deployment`, 50% CPU, min 1 / max 4, **downscale stabilization = 30s**.

The imperative command gets you 80%: `kubectl autoscale deployment apache-deployment --name=apache-server -n autoscale --min=1 --max=4 --cpu-percent=50`. But the stabilization window has NO flag — it needs YAML (`behavior:` is the part you must know exists so you can find it in the docs under "Horizontal Pod Autoscaling"):

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: apache-server, namespace: autoscale}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: apache-deployment}
  minReplicas: 1
  maxReplicas: 4
  metrics:
  - type: Resource
    resource: {name: cpu, target: {type: Utilization, averageUtilization: 50}}
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30     # "wait 30s of sustained low usage before shrinking"
```

Lesson: **stabilization window = anti-flapping delay** — the HPA won't scale DOWN until the metric has stayed low for the whole window (default 300s). `behavior.scaleDown.stabilizationWindowSeconds` is the path; edit the HPA after `kubectl autoscale` created the skeleton, or write full YAML.

---

## Q6 — CRDs: list + `kubectl explain` on a custom resource (⚠️ the trick)

**Task:** (1) save the list of all cert-manager CRDs to `/root/resources.yaml`; (2) extract the docs for the Certificate CR's `spec.subject` field to `/root/subject.yaml`.

```bash
kubectl get crd | grep cert-manager > /root/resources.yaml
kubectl explain certificate.spec.subject > /root/subject.yaml
```

Lesson (the insight, not just the commands): once a CRD is installed, its resources are **first-class citizens** — `kubectl get`, `kubectl describe`, and crucially **`kubectl explain` all work on them exactly as on built-ins**, because the CRD carries an OpenAPI schema the API server serves back. `kubectl explain <kind>.<path.to.field>` is the built-in documentation browser; it works offline and is often faster than the website. Try `kubectl explain pod.spec.containers.resources` right now.

---

## Q7 — PriorityClass "one less than the highest" (⚠️ the value trick)

**Task:** create PriorityClass `high-priority` valued exactly ONE LESS than the highest existing *user-defined* class; patch deployment `busybox-logger` (ns `priority`) to use it.

```bash
kubectl get priorityclass
# IGNORE system-node-critical (2000001000) and system-cluster-critical (2000000000)
# — those are built-in, not "user-defined". Find the highest OTHER value, e.g. 1000.
kubectl create priorityclass high-priority --value=999 --description="high priority"
kubectl patch deployment busybox-logger -n priority \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"high-priority"}}}}'
kubectl get pods -n priority    # pods restarted with the new class
```

Lesson: two traps in one — (1) reading comprehension: "user-defined" excludes the two `system-*` classes; (2) `priorityClassName` lives in the POD template, so patching it triggers a rollout. This is also your first taste of `kubectl patch` (fully taught in Q18).

---

## Q8 — Install a CNI from manifest (⚠️ the decision + steps)

**Task:** install Flannel v0.26.1 OR Calico v3.28.2 from the given manifest URLs; requirement: pod-to-pod communication AND **NetworkPolicy enforcement**.

**The decision IS the question:** Flannel does NOT enforce NetworkPolicies; Calico does. The requirement list is a filter with one survivor → **Calico**.

```bash
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/tigera-operator.yaml
# then watch nodes flip Ready and coredns start running:
kubectl get pods -n tigera-operator
kubectl get nodes -w
```

Lesson: M4 told you "the CNI implements NetworkPolicy — no CNI support = policies silently ignored." This question weaponizes that fact as a multiple-choice filter. Memorize: **Flannel = no netpol; Calico/Cilium/Weave = netpol.** Also recall M8: a node without CNI sits NotReady with pods stuck ContainerCreating — that's how you verify the install worked.

---

## Q9 — cri-dockerd + sysctl params (🆕 full teach)

**Task:** install `~/cri-dockerd.deb` with dpkg; enable+start the service; set four kernel sysctl parameters.

**Why this task exists:** Kubernetes removed built-in Docker support (dockershim) in 1.24; kubelet speaks only CRI. `cri-dockerd` is the shim that lets Docker act as a CRI runtime. The exam's real subject here is *Linux service + kernel-param administration* — skills you also need for fresh `kubeadm init` setups.

```bash
sudo dpkg -i ~/cri-dockerd.deb                    # install a local .deb → dpkg -i (not apt)
sudo systemctl enable --now cri-docker.service    # enable --now = enable AND start, one command
systemctl status cri-docker.service               # verify: active (running), enabled

# kernel params — write a file under /etc/sysctl.d/ so they PERSIST across reboots:
sudo tee /etc/sysctl.d/kube.conf >/dev/null <<'EOF'
net.bridge.bridge-nf-call-iptables=1
net.ipv6.conf.all.forwarding=1
net.ipv4.ip_forward=1
net.netfilter.nf_conntrack_max=131072
EOF
sudo sysctl --system                              # load ALL sysctl config files NOW
sysctl net.ipv4.ip_forward                        # spot-check: = 1
```

Lesson: three reusable mechanics — `dpkg -i` for local packages, `systemctl enable --now` (the exam checks BOTH enabled and running — same trap as kubelet in M8 Drill 3), and `/etc/sysctl.d/*.conf` + `sysctl --system` for persistent kernel params (a bare `sysctl -w` would vanish on reboot and can cost the points). `ip_forward=1` and `bridge-nf-call-iptables=1` are THE two params every kubeadm node needs — recognize them.

---

## Q10 — Taints & tolerations (✅ M3 Drill 3, near-identical)

```bash
kubectl taint node node01 PERMISSION=granted:NoSchedule
# pod: add BOTH the toleration (unlocks) and nodeSelector/nodeName (attracts) — M3's
# "toleration ≠ attraction" lesson is literally the point of this question:
spec:
  tolerations:
  - key: PERMISSION
    operator: Equal
    value: granted
    effect: NoSchedule
  nodeName: node01        # or nodeSelector on a node01 label
```

---

## Q11 — Migrate Ingress → Gateway API, keeping TLS (⚠️ the TLS listener)

**Task:** given an existing Ingress `web` with HTTPS, create Gateway `web-gateway` + HTTPRoute `web-route` for hostname `gateway.web.k8s.local`, preserving TLS. GatewayClass `nginx-class` exists.

Step 1 — read the source of truth: `kubectl get ingress web -o yaml` → note the `tls.secretName`, host, paths, backend service+port. The migration is a transliteration:

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: web-gateway}
spec:
  gatewayClassName: nginx-class
  listeners:
  - name: https
    protocol: HTTPS                      # TLS lives on the GATEWAY (admin's object),
    port: 443
    hostname: gateway.web.k8s.local
    tls:
      certificateRefs:
      - name: <secretName from the Ingress>   # ← same secret, new home
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: web-route}
spec:
  parentRefs: [{name: web-gateway}]      # route attaches to the gateway
  hostnames: ["gateway.web.k8s.local"]
  rules:
  - matches: [{path: {type: PathPrefix, value: /}}]   # copy paths from the Ingress rules
    backendRefs: [{name: <svc>, port: <port>}]        # copy backend from the Ingress
```

Lesson: the mapping table to memorize — Ingress `tls:` → Gateway `listeners[].tls.certificateRefs`; Ingress `rules:` → HTTPRoute `rules:`; Ingress class → `gatewayClassName`. TLS moves to the *Gateway* because in the role-split design (M4 §4.4) certificates are infrastructure, not app routing.

---

## Q12 — Ingress + NodePort + curl check (✅ M4 Drill 6)

```bash
kubectl expose deployment <name> -n echo-sound --name=echo-service --port=8080 --type=NodePort
kubectl create ingress echo -n echo-sound --rule="example.org/echo=echo-service:8080"
echo "<NodeIP> example.org" | sudo tee -a /etc/hosts     # make the hostname resolve
curl example.org/echo         # via ingress controller
curl <NodeIP>:<nodePort>/echo # via the NodePort directly
```

Only new wrinkle vs M4: the `/etc/hosts` step — exam checkers curl a HOSTNAME, and nothing resolves `example.org` unless you map it to the node IP yourself.

---

## Q13 — Choose the least-permissive NetworkPolicy (⚠️ the reading skill)

**Task:** several policy YAMLs in `./network-policies`; deploy the ONE that allows frontend→backend *least permissively*.

**How to grade a policy, mechanically — ask three questions of each file:**
1. WHO does it select (`spec.podSelector` + its namespace)? Should be the backend pods, not everything (`podSelector: {}` = every pod = too broad).
2. FROM whom does it allow (`from:` — podSelector AND namespaceSelector combined)? Least-permissive = specifically the frontend pods in the frontend namespace — both selectors in ONE from-entry (remember M4: two selectors in one entry = AND; separate entries = OR — the OR version is more permissive!).
3. WHICH port (`ports:`)? Naming the exact port beats allowing all.

The winner selects backend pods, allows only frontend-ns+frontend-pods (single AND entry), on only the needed port. Deploy it; verify with a wget from a frontend pod and a DENIED wget from a random pod (M4 Drill 5's both-directions habit).

---

## Q14 — StorageClass: create + make it THE default (⚠️ the annotation)

**Task:** SC `local-storage` (provisioner `rancher.io/local-path`, `WaitForFirstConsumer`), NOT default at creation; then patch it default; ensure it's the ONLY default.

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata: {name: local-storage}
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer      # M5 Drill 6 explains this mode
```
```bash
kubectl apply -f sc.yaml
# "default" is just an ANNOTATION — patch it on:
kubectl patch storageclass local-storage \
  -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
# ONLY default → find any other default and patch it OFF:
kubectl get sc            # look for "(default)" markers — there must be exactly one
kubectl patch storageclass <other-sc> \
  -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
```

Lesson: "default StorageClass" isn't a field — it's the annotation `storageclass.kubernetes.io/is-default-class: "true"`. Two defaults = undefined behavior, so the task's "only default" clause is a real requirement: always sweep `kubectl get sc` for stray `(default)` labels.

---

## Q15 — apiserver pointing at etcd's PEER port (✅ M8 Drill 1 mechanic)

**Task:** post-migration, apiserver won't start; it's pointing at etcd port **2380**.

The one fact to add to M8's playbook: **etcd has TWO ports — 2379 for CLIENTS (the apiserver is a client), 2380 for PEER-to-peer replication between etcd members.** Pointing `--etcd-servers` at 2380 = talking to the wrong door.

```bash
crictl ps -a | grep api && crictl logs <id>       # M8 Drill 1 toolbox — kubectl is dead
grep etcd-servers /etc/kubernetes/manifests/kube-apiserver.yaml
#   --etcd-servers=https://...:2380     ← the bug
vi /etc/kubernetes/manifests/kube-apiserver.yaml  # → :2379
watch crictl ps                                   # apiserver returns
```

---

## Q16 — NodePort with a NAMED port (✅ M4)

**Task:** deployment exposes port 80 named `http`; Service `nodeport-service`, TCP 80, **nodePort 30080**.

```yaml
# deployment container:
ports: [{containerPort: 80, name: http, protocol: TCP}]
---
apiVersion: v1
kind: Service
metadata: {name: nodeport-service}
spec:
  type: NodePort
  selector: {app: <deployment's pod label>}
  ports:
  - port: 80
    targetPort: http        # ← can reference the port NAME, not just the number
    nodePort: 30080         # pinning it (else random 30000–32767) — needs YAML, no flag
    protocol: TCP
```

Two details beyond M4's drills: `targetPort` may be a port *name* (robust if the container port ever changes), and a specific `nodePort` can only be set in YAML — `kubectl expose` has no flag for it (generate, edit, apply).

---

## Q17 — TLS version via ConfigMap (✅ M6 Drill 4's trap, applied)

**Task:** nginx ConfigMap allows TLSv1.2+1.3 → restrict to 1.3 only; map the service IP to `ckaquestion.k8s.local` in /etc/hosts; prove 1.2 fails and 1.3 works.

```bash
kubectl edit configmap nginx-config -n nginx-static    # ssl_protocols TLSv1.3;  (remove TLSv1.2)
kubectl get svc -n nginx-static                        # note ClusterIP
echo "<svc-ip> ckaquestion.k8s.local" | sudo tee -a /etc/hosts
curl -vk --tls-max 1.2 https://ckaquestion.k8s.local   # still WORKS?! why?
kubectl rollout restart deployment nginx-static -n nginx-static    # ← M6 Drill 4!
curl -vk --tls-max 1.2 https://ckaquestion.k8s.local   # now: handshake failure ✓
curl -vk --tlsv1.3  https://ckaquestion.k8s.local      # works ✓
```

This is EXACTLY the ConfigMap-snapshot trap from M6 Drill 4 wearing a TLS costume: editing the CM changes nothing for running pods until you restart them. If you remembered the drill, the "why is 1.2 still working" moment doesn't cost you five panicked minutes.

---

## Q18 — `kubectl patch`, the tool itself (🆕 full teach)

**Task:** update ONLY the nginx container's limits (cpu 500m, mem 512Mi) in deployment `resource-app` (ns `patch-ns`) using ONLY `kubectl patch` — not edit, not apply.

**Why patch exists:** `edit` is interactive (unscriptable), `apply` needs the full file. `patch` surgically changes named fields from the command line. It has three types; the one worth mastering is the default, **strategic merge**:

```bash
kubectl patch deployment resource-app -n patch-ns --type='strategic' \
  -p '{"spec":{"template":{"spec":{"containers":[{"name":"nginx","resources":{"limits":{"cpu":"500m","memory":"512Mi"}}}]}}}}'
```

**The magic of strategic merge — how it handles LISTS:** `containers` is a list. A dumb merge would REPLACE the whole list with your one-element version (destroying other containers). Strategic merge knows Kubernetes schemas: for `containers` the merge key is `name` — so `{"name":"nginx", ...}` means "find the container NAMED nginx and merge these fields into it." Requests survive; other containers survive; only the named limits change.

The three `--type` values, one line each:
- **strategic** (default) — schema-aware merge; lists merged by key. Use this 95% of the time.
- **merge** (JSON merge patch) — dumb overlay: any list you mention is replaced WHOLE.
- **json** — a list of explicit operations: `-p '[{"op":"replace","path":"/spec/replicas","value":5}]'` — precise but brittle (paths use indices).

Patch from a file (more readable for big changes): `kubectl patch deployment X --patch-file=patch.yaml` (the file is a partial YAML — just the fields to change).

```bash
# verify exactly what the grader checks:
kubectl get deployment resource-app -n patch-ns \
  -o jsonpath='{.spec.template.spec.containers[0].resources}'
# → limits 500m/512Mi, requests untouched at 100m/128Mi
```

Lesson: you've now used patch four times in this module alone (Q1 claimRef, Q7 priorityClassName, Q14 SC annotation, here). It's the exam's scalpel — one-line, scriptable, no editor. Know that strategic merges container lists BY NAME; that's the entire trick.

---

## How to run these labs

```bash
# on a killercoda/playground cluster (NOT your machine):
git clone -b custom-main https://github.com/markdjones82/CKA-PREP-2025-v2.git
cd CKA-PREP-2025-v2/Question-5-HPA
bash LabSetUp.bash          # builds the broken/starting state
cat Questions.bash          # read the task — solve COLD, docs only
bash validate.bash          # grade yourself
cat SolutionNotes.bash      # compare approach
bash cleanup.bash           # reset for the next one
```

Order suggestion: do the ✅ ones first as speed runs (they're course-drill repeats — target <8 min each), then the ⚠️/🆕 ones open-book against this module, then all 19 again cold.

**BACK → 00-START-HERE.md**