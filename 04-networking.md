# Module 4: Services & Networking (20% of exam)

## ⚡ TL;DR of this whole module

Core problem: **pod IPs change every restart.** 🧠 Picture: pod IPs = hotel room numbers — whoever you're calling checked out hours ago.

| Fix | What it gives you |
|---|---|
| **Service** ⭐ | permanent "phone number" for a GROUP of pods |
| **DNS** | human names for those numbers |
| **Ingress / Gateway API** | HTTP from OUTSIDE → the right Service |
| **NetworkPolicy** | the opposite: RESTRICT who talks to whom |

Background fact: every pod has its own IP, any pod can reach any pod (the CNI plugin — Calico/Flannel/Cilium — builds this flat network).

Read one section → do the matching drill → next.

---

## 4.1 Services — a stable address for mortal pods ⭐

How it works:
- Service = fixed virtual IP (**ClusterIP**) + DNS name, for life.
- It finds pods by **label selector** ("any Ready pod labeled `app=web`") — never by name.
- The live list of matching pod IPs = the **Endpoints** object.

### ⭐ THE master debugging command

```bash
kubectl get endpoints <service-name>    # the ACTUAL pod IPs behind the service, right now
```
(`web-svc` below is just this section's example name. ⚠️ In the drills you create a service literally named `web` — so there it's `kubectl get endpoints web`. Running `get endpoints web-svc` without having created it gives `NotFound`.)

⚠️ **v1.33+ prints a warning:** `v1 Endpoints is deprecated ... use discovery.k8s.io/v1 EndpointSlice`. Harmless — the command still works and is still the fastest check. The modern equivalent:
```bash
kubectl get endpointslices -l kubernetes.io/service-name=<service-name>   # same info, new API
```
Either is fine on the exam; just don't panic at the warning.

**Three distinct outcomes — know all three:**
| Output | Meaning |
|---|---|
| `NotFound` | the SERVICE itself doesn't exist — wrong name or wrong namespace. Check `kubectl get svc` first |
| `<none>` (empty) | service exists, but selector matches no Ready pods |
| pod IPs listed | service is wired up — the problem is elsewhere (ports, policy) |

- **Empty?** → selector matches no Ready pods. Either labels ≠ selector, or pods fail readinessProbe (M2).
- **Populated but still broken?** → problem is elsewhere (ports, policy).
- One command bisects the whole problem.

### Service YAML, annotated

```yaml
apiVersion: v1
kind: Service
metadata:
  name: web-svc
spec:
  type: NodePort             # omit this line for ClusterIP (the default)
  selector:
    app: web                 # ← matches POD labels — NOT the deployment's name!
  ports:
  - port: 80                 # the Service's own port  → clients use web-svc:80
    targetPort: 8080         # the CONTAINER's port    → where traffic actually lands
    nodePort: 30080          # optional; auto-assigned from 30000–32767 if omitted
```

### The 3 ports

Traffic path: `outside → nodePort → port → targetPort (container)`

| Port | Who uses it | Trap |
|---|---|---|
| `port` | other PODS: `curl web-svc:80` | — |
| `targetPort` | where the app REALLY listens | ⚠️ app listens on 8080, targetPort says 80 → everything looks fine, nothing works. Classic exam bug |
| `nodePort` | the OUTSIDE world | only exists for NodePort/LoadBalancer |

### Service types = layers of one onion (each CONTAINS the previous)

| Type | Adds | Reachable from |
|---|---|---|
| **ClusterIP** | stable IP + DNS | inside cluster only |
| **NodePort** | + open port 3xxxx on EVERY node | outside: `<node-ip>:<nodePort>` |
| **LoadBalancer** | + ask the CLOUD for a public IP | internet |
| **ExternalName** | (none — just a DNS alias to an external hostname) | inside cluster |

- A NodePort service STILL has a ClusterIP — pods keep using `web-svc:80`.
- ⚠️ `LoadBalancer` on bare metal (= exam clusters) shows `EXTERNAL-IP: <pending>` **forever**. Normal, not broken.

### ⚠️ You can't ping a Service

- The ClusterIP doesn't exist anywhere. No machine owns it.
- **kube-proxy** (DaemonSet, M2) writes firewall rules into every node's kernel: "packet to 10.96.4.7:80 → rewrite destination to a random matching pod IP."
- `ping <cluster-ip>` FAILS (ICMP — nothing answers). **A failed ping to a Service means NOTHING.**
- ✅ Always test with:
```bash
kubectl run tmp --image=busybox:1.28 -it --rm -- wget -O- web-svc:80
```

### Create services fast

```bash
kubectl expose deployment web --name=web-svc --port=80 --target-port=8080 --type=NodePort
kubectl expose pod mypod --port=80
```

### ⭐ Service-debugging playbook (memorize the ORDER)

1. `kubectl get endpoints <svc>` — empty? → compare `describe svc` (Selector:) vs `get pods --show-labels`. Mismatch → fix. Labels fine? → pods not Ready → check readinessProbe.
2. Endpoints OK? → does `targetPort` = the container's REAL listening port?
3. Still broken? → `wget -O- <pod-ip>:8080` directly. Pod works, service doesn't → service config. Pod broken too → app problem, not networking.
4. IPs work, names fail? → DNS (next section).

---

### 🏋️ Do these now (Drills 1–3)

**Drill 1 — Walk the full NodePort chain.**
```bash
kubectl create deployment web --image=nginx --replicas=2
kubectl expose deployment web --port=80 --type=NodePort
kubectl get svc web            # note the pair, e.g. 80:31234/TCP
kubectl get nodes -o wide      # note a node's INTERNAL-IP
curl <nodeIP>:31234            # expect: nginx welcome HTML
```
Lesson: curl traveled nodePort → port → targetPort. NodePort "doesn't work" = check which of the 3 links is wrong.

**Drill 2 — Endpoints are live label-matching.**
```bash
kubectl get endpoints web      # expect: 2 pod IPs
kubectl scale deployment web --replicas=4
kubectl get endpoints web      # expect: 4 IPs — updated in seconds, automatically
```
Lesson: endpoints = "who matches my selector AND is Ready, right now?" Recalculated continuously — why Services survive pod churn.

**Drill 3 — Sabotage: cause & fix the #1 Service bug.**
```bash
kubectl edit svc web           # change selector: app: web → app: wrong
kubectl get endpoints web      # expect: <none>  ← the smoking gun
kubectl run tmp --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 web
# expect: timeout — Service exists, DNS resolves, NOBODY behind it
kubectl edit svc web           # fix selector back
kubectl get endpoints web      # IPs return
```
Lesson: empty endpoints = silently dead service, no error anywhere. `get endpoints` = ALWAYS first check.

---

## 4.2 DNS — names instead of IPs

- **CoreDNS** = a normal Deployment in kube-system runs the cluster's DNS.
  - `kubectl get pods -n kube-system -l k8s-app=kube-dns`
- Every Service auto-gets a name:

```
<service>.<namespace>.svc.cluster.local
   web-svc .   dev    .svc.cluster.local
```

### How much of the name you need = where you're standing

| Caller is in... | Use |
|---|---|
| SAME namespace | `web-svc` |
| ANOTHER namespace | `web-svc.dev` (service.namespace) |
| anywhere | `web-svc.dev.svc.cluster.local` (always works) |

⭐ **Classic bug decoded:** "app in namespace A can't find db in namespace B" = app uses short name `db`, which only resolves inside B. Fix connection string → `db.B`.

Test DNS (⚠️ busybox **:1.28** specifically — newer tags have broken nslookup):
```bash
kubectl run tmp --image=busybox:1.28 -it --rm -- nslookup web-svc
```

DNS dead cluster-wide? → CoreDNS pods down → check them + read their logs.

---

### 🏋️ Do this now (Drill 4)

**Drill 4 — DNS: one service, three names.**
```bash
kubectl run tmp --image=busybox:1.28 -it --rm -- sh
nslookup web                            # short (same namespace)
nslookup web.default                    # name.namespace
nslookup web.default.svc.cluster.local  # FQDN
exit
# all three → SAME ClusterIP
```
Lesson: short names only work same-namespace. Cross-namespace = `name.namespace`. Use busybox:1.28 (newer = broken nslookup).

---

## 4.3 Ingress — one front door for many HTTP services

Problem: 20 web services → 20 ugly NodePorts, or 20 paid LoadBalancers. ❌
Want: ONE entry point routing by URL: `myshop.com/api` → api-svc, `/blog` → blog-svc. ✅

### ⭐ #1 thing to understand: TWO halves

| Half | What it is | Role |
|---|---|---|
| **Ingress controller** | real reverse-proxy pods (usually nginx) | does the WORK |
| **Ingress resource** | YAML with routing rules | just CONFIG |

⚠️ **Resource without a controller = does NOTHING, silently.** No errors, no events.
Exam check: `kubectl get pods -A | grep ingress` — is a controller even running?

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web-ingress
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /   # strip path prefix before forwarding
spec:
  ingressClassName: nginx        # WHICH controller handles this
  rules:
  - host: myapp.example.com      # match this hostname (omit = match any)
    http:
      paths:
      - path: /app               # requests to myapp.example.com/app...
        pathType: Prefix         # Prefix = /app, /app/x... | Exact = only /app
        backend:
          service:
            name: web-svc        # ...go to this Service
            port:
              number: 80
```

Read as: "host X + path Y → Service Z port N." Ingress always points at a **Service**, never pods.

```bash
kubectl create ingress web-ingress --rule="myapp.example.com/app*=web-svc:80"   # fast generator
```

---

### 🏋️ Do this now (Drill 6)

**Drill 6 — Ingress: generate, then decode.**
```bash
kubectl create ingress test --rule="/testpath*=web:80" --dry-run=client -o yaml
# find in the output: path, pathType, backend.service.name, backend.service.port.number
# quiz yourself: which object receives the HTTP traffic?
# answer: the ingress CONTROLLER pod — the resource is only its config
```
Lesson: `--rule` grammar = `host/path*=service:port`. Never hand-type Ingress YAML.

---

## 4.4 Gateway API — Ingress's successor (new in CKA 2025)

Ingress = one object + vendor annotations. Gateway API splits by ROLE:

```
GatewayClass  →  "which technology"     (infra provider; like a driver)
Gateway       →  "the actual listener"  (cluster admin: open port 80/443)
HTTPRoute     →  "the routing rules"    (app developer: /app → my service)
```

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: example-gateway
spec:
  gatewayClassName: example-class     # ties to the GatewayClass
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: web-route
spec:
  parentRefs:
  - name: example-gateway             # attach my rules to THAT gateway
  hostnames: ["myapp.example.com"]
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /app
    backendRefs:
    - name: web-svc                   # → Service, same as Ingress backends
      port: 80
```

- HTTPRoute ≈ the Ingress `rules:` block as its own object, attached via `parentRefs`.
- ⭐ Exam: you'll most likely create/edit an **HTTPRoute** — docs → search "httproute" → copy skeleton.

---

## 4.5 NetworkPolicy — the pod firewall (VERY common exam task)

Default = total openness: any pod ↔ any pod, all namespaces. Intern's test pod can hit prod DB. NetworkPolicy locks it down.

### ⭐ The ONE rule that explains everything

- Pods start "non-isolated" = accept everything.
- The moment ANY policy **selects** a pod → pod becomes "isolated": **deny all, except what some policy allows.**
- Policies = whitelists that also flip that switch.

Consequences:
- "Deny all ingress" = select pods, allow nothing:
```yaml
spec:
  podSelector: {}            # select ALL pods here (flips their switch)
  policyTypes: ["Ingress"]
  # no ingress: section = empty whitelist = deny everything
```
- There is NO "deny" syntax. Policies only ADD allowances. Multiple policies merge (union).

### A realistic policy, line by line

"Only API pods may talk to the DB, only on 3306":

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-policy
  namespace: prod            # policies are namespaced; protects pods HERE
spec:
  podSelector:               # WHO does this protect?
    matchLabels:
      app: db                # → pods labeled app=db (in prod)
  policyTypes:
  - Ingress                  # rules about INCOMING traffic
  - Egress                   # ...and OUTGOING
  ingress:                   # incoming whitelist:
  - from:
    - podSelector:           # allow pods labeled app=api (same ns)...
        matchLabels:
          app: api
    - namespaceSelector:     # ...OR any pod in a namespace labeled team=backend
        matchLabels:
          team: backend
    ports:
    - protocol: TCP
      port: 3306             # ...only to 3306
  egress:                    # outgoing whitelist:
  - to:
    - podSelector:
        matchLabels:
          app: backup
    ports:
    - protocol: TCP
      port: 9000
```

### ⚠️ The OR/AND trap (exam writers LOVE this)

Each `-` under `from:` starts a separate list item:

```yaml
# TWO dashes = TWO items = OR — either condition admits traffic:
- from:
  - podSelector:        {matchLabels: {app: api}}       # api pods (this ns)  OR
  - namespaceSelector:  {matchLabels: {team: backend}}  # anybody in backend namespaces

# ONE dash (second selector has NO dash) = ONE item = AND — both must hold:
- from:
  - namespaceSelector:  {matchLabels: {team: backend}}
    podSelector:        {matchLabels: {app: api}}       # api pods INSIDE backend namespaces
```

One `-` character flips the meaning. Always ask: "do I mean OR (separate items) or AND (merged item)?"

### Two more gotchas

- ⚠️ `podSelector: {}` ≠ missing. Empty braces = "ALL pods in the namespace."
- ⚠️ Enforcement = the CNI plugin's job. CNI without policy support (plain Flannel) → policies accepted and **silently ignored**. Killercoda's CNI does enforce.

---

### 🏋️ Do this now (Drill 5)

**Drill 5 — NetworkPolicy: build a wall, test BOTH sides.**
```bash
kubectl create ns secure
kubectl run db --image=nginx -n secure --labels=app=db
kubectl get pod db -n secure -o wide       # note pod IP
# no imperative command for NetworkPolicy — paste this (or copy from docs → "network policies"):
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-policy
  namespace: secure
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: api
    ports:
    - protocol: TCP
      port: 80
EOF
# blocked side — must FAIL (hang → timeout):
kubectl run test1 -n secure --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 <db-pod-ip>
# allowed side — must SUCCEED:
kubectl run test2 -n secure --labels=app=api --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 <db-pod-ip>
```
Lesson: isolation denies SILENTLY (timeout, not "refused"). Verify from BOTH sides or you verified nothing.

---

## 4.6 Cluster networking facts (kubeadm troubleshooting)

- CNI configs: `/etc/cni/net.d/` — binaries: `/opt/cni/bin/`
- ⚠️ No CNI installed → nodes `NotReady`, pods stuck `ContainerCreating`. Classic exam trap (M8).
- kube-proxy = DaemonSet: `kubectl get ds -n kube-system`
- Service CIDR: `kubectl -n kube-system describe pod kube-apiserver-controlplane | grep service-cluster-ip-range`
- Pod CIDR: `kubectl get nodes -o jsonpath='{.items[*].spec.podCIDR}'`

---

## 🏋️ DRILLS (killercoda playground)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — Walk the full NodePort chain.**
```bash
kubectl create deployment web --image=nginx --replicas=2
kubectl expose deployment web --port=80 --type=NodePort
kubectl get svc web            # note the pair, e.g. 80:31234/TCP
kubectl get nodes -o wide      # note a node's INTERNAL-IP
curl <nodeIP>:31234            # expect: nginx welcome HTML
```
Lesson: curl traveled nodePort → port → targetPort. NodePort "doesn't work" = check which of the 3 links is wrong.

**Drill 2 — Endpoints are live label-matching.**
```bash
kubectl get endpoints web      # expect: 2 pod IPs
kubectl scale deployment web --replicas=4
kubectl get endpoints web      # expect: 4 IPs — updated in seconds, automatically
```
Lesson: endpoints = "who matches my selector AND is Ready, right now?" Recalculated continuously — why Services survive pod churn.

**Drill 3 — Sabotage: cause & fix the #1 Service bug.**
```bash
kubectl edit svc web           # change selector: app: web → app: wrong
kubectl get endpoints web      # expect: <none>  ← the smoking gun
kubectl run tmp --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 web
# expect: timeout — Service exists, DNS resolves, NOBODY behind it
kubectl edit svc web           # fix selector back
kubectl get endpoints web      # IPs return
```
Lesson: empty endpoints = silently dead service, no error anywhere. `get endpoints` = ALWAYS first check.

**Drill 4 — DNS: one service, three names.**
```bash
kubectl run tmp --image=busybox:1.28 -it --rm -- sh
nslookup web                            # short (same namespace)
nslookup web.default                    # name.namespace
nslookup web.default.svc.cluster.local  # FQDN
exit
# all three → SAME ClusterIP
```
Lesson: short names only work same-namespace. Cross-namespace = `name.namespace`. Use busybox:1.28 (newer = broken nslookup).

**Drill 5 — NetworkPolicy: build a wall, test BOTH sides.**
```bash
kubectl create ns secure
kubectl run db --image=nginx -n secure --labels=app=db
kubectl get pod db -n secure -o wide       # note pod IP
# no imperative command for NetworkPolicy — paste this (or copy from docs → "network policies"):
cat <<EOF | kubectl apply -f -
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: db-policy
  namespace: secure
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: api
    ports:
    - protocol: TCP
      port: 80
EOF
# blocked side — must FAIL (hang → timeout):
kubectl run test1 -n secure --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 <db-pod-ip>
# allowed side — must SUCCEED:
kubectl run test2 -n secure --labels=app=api --image=busybox:1.28 -it --rm -- wget -qO- --timeout=2 <db-pod-ip>
```
Lesson: isolation denies SILENTLY (timeout, not "refused"). Verify from BOTH sides or you verified nothing.

**Drill 6 — Ingress: generate, then decode.**
```bash
kubectl create ingress test --rule="/testpath*=web:80" --dry-run=client -o yaml
# find in the output: path, pathType, backend.service.name, backend.service.port.number
# quiz yourself: which object receives the HTTP traffic?
# answer: the ingress CONTROLLER pod — the resource is only its config
```
Lesson: `--rule` grammar = `host/path*=service:port`. Never hand-type Ingress YAML.

**NEXT → 05-storage.md**