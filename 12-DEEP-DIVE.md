# 🔬 Deep Dive — Advanced Topics (complete the curriculum)

Everything below appears on the current CKA and isn't fully covered in Modules 1–8. Read + drill each section.

---

## 1. StatefulSets

Deployments give pods random names & shared storage. StatefulSets give **stable identity**: pods named `web-0, web-1, web-2`, created **in order**, each with **its own PVC**.

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: web
spec:
  serviceName: web-hl          # MUST point at a headless service
  replicas: 3
  selector:
    matchLabels: {app: web}
  template:
    metadata:
      labels: {app: web}
    spec:
      containers:
      - name: nginx
        image: nginx
        volumeMounts:
        - {name: data, mountPath: /usr/share/nginx/html}
  volumeClaimTemplates:        # a PVC per pod: data-web-0, data-web-1...
  - metadata: {name: data}
    spec:
      accessModes: [ReadWriteOnce]
      resources: {requests: {storage: 1Gi}}
```
Headless service (required):
```yaml
apiVersion: v1
kind: Service
metadata: {name: web-hl}
spec:
  clusterIP: None              # ← headless
  selector: {app: web}
  ports: [{port: 80}]
```
- DNS per pod: `web-0.web-hl.default.svc.cluster.local`
- Deleting a StatefulSet does NOT delete its PVCs (data survives).
- Scale down removes highest ordinal first (web-2 before web-1).

**Drill:** create the above, `k get pvc` (see 3 PVCs), `k scale sts web --replicas=1`, confirm pods removed in reverse order and PVCs remain.

---

## 2. Init Containers & Sidecars

**Init containers** run to completion, one at a time, BEFORE app containers start:
```yaml
spec:
  initContainers:
  - name: wait-db
    image: busybox:1.28
    command: [sh, -c, "until nslookup db; do sleep 2; done"]
  containers:
  - name: app
    image: myapp
```
- If an init container fails, kubelet restarts it (pod stuck in `Init:0/1` → check `k logs pod -c wait-db`).

**Native sidecar (K8s ≥1.28)** = an init container with `restartPolicy: Always` — starts before the app, keeps running alongside it:
```yaml
  initContainers:
  - name: log-shipper
    image: fluentbit
    restartPolicy: Always      # ← makes it a sidecar
```
Classic sidecar pattern (log tailer sharing a volume) — memorize:
```yaml
spec:
  containers:
  - name: app
    image: busybox
    command: [sh, -c, "while true; do date >> /var/log/app.log; sleep 5; done"]
    volumeMounts: [{name: logs, mountPath: /var/log}]
  - name: tail
    image: busybox
    command: [sh, -c, "tail -f /var/log/app.log"]
    volumeMounts: [{name: logs, mountPath: /var/log}]
  volumes:
  - {name: logs, emptyDir: {}}
```
**Drill:** build the sidecar pod, then `k logs <pod> -c tail -f` and watch dates stream.

---

## 3. Autoscaling — HPA (and friends)

```bash
# imperative (most exam questions):
k autoscale deploy web --min=2 --max=8 --cpu-percent=70
k get hpa
```
Declarative (autoscaling/v2 — know the shape):
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: web}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: web}
  minReplicas: 2
  maxReplicas: 8
  metrics:
  - type: Resource
    resource:
      name: cpu
      target: {type: Utilization, averageUtilization: 70}
```
- HPA **requires metrics-server** and pods **must have CPU requests** set, else `<unknown>` targets.
- VPA (vertical) adjusts requests/limits — know it exists, rarely tasked.
- HPA scales PODS; cluster autoscaler scales NODES (concept only).

**Drill:** deploy nginx with cpu requests, autoscale it, `k get hpa` until targets show numbers.

---

## 4. CRDs & Operators

A **CustomResourceDefinition** teaches the API server a new resource type. An **operator** = CRD + controller pod that acts on those resources.

```yaml
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: backups.example.com        # MUST be <plural>.<group>
spec:
  group: example.com
  names:
    plural: backups
    singular: backup
    kind: Backup
    shortNames: [bk]
  scope: Namespaced                # or Cluster
  versions:
  - name: v1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              target: {type: string}
              schedule: {type: string}
```
Then:
```bash
k apply -f crd.yaml
k api-resources | grep backup            # it's now a real resource
k explain backup.spec                    # even explain works
cat <<EOF | k apply -f -
apiVersion: example.com/v1
kind: Backup
metadata: {name: nightly}
spec: {target: db, schedule: "0 2 * * *"}
EOF
k get backups
```
Exam asks: create/inspect CRDs, list custom resources, find a CRD's version/group (`k get crd X -o yaml`).

**Drill:** create the CRD above + one Backup object; verify with `k get bk`.

---

## 5. kubeadm Cluster Bootstrap (Install)

You may be asked to join a node or know the install order.

```bash
# 0. every node: container runtime (containerd), swap OFF
swapoff -a                                     # and remove from /etc/fstab
# kernel prereqs:
modprobe br_netfilter
sysctl -w net.ipv4.ip_forward=1                # persist in /etc/sysctl.d/

# 1. install kubeadm, kubelet, kubectl (apt) — pin versions, apt-mark hold

# 2. controlplane only:
kubeadm init --pod-network-cidr=10.244.0.0/16
mkdir -p $HOME/.kube && cp /etc/kubernetes/admin.conf $HOME/.kube/config

# 3. install CNI (flannel/calico) — nodes stay NotReady until CNI is up!

# 4. workers join:
kubeadm token create --print-join-command      # run on controlplane, prints:
kubeadm join 10.0.0.1:6443 --token ... --discovery-token-ca-cert-hash sha256:...
```
Facts:
- Tokens expire in 24h → `kubeadm token create --print-join-command` regenerates.
- `kubeadm reset` removes a node's cluster state.
- Nodes NotReady right after join = CNI not installed → check `/etc/cni/net.d/` and CNI pods.

**Drill (killercoda has a "join node" scenario):** generate a join command, understand each part.

---

## 6. API Access, Admission & kubeconfig

**Request path:** client → **AuthN** (certs/tokens) → **AuthZ** (RBAC) → **Admission controllers** (mutate/validate) → etcd.

- Admission controllers are flags on the apiserver:
  `--enable-admission-plugins=NodeRestriction,...` in `/etc/kubernetes/manifests/kube-apiserver.yaml`
- Common ones: `NamespaceLifecycle`, `LimitRanger`, `ResourceQuota`, `NodeRestriction`.

**kubeconfig anatomy** (`~/.kube/config`):
```yaml
clusters:   # where (server URL + CA)
users:      # who (client cert/key or token)
contexts:   # cluster + user + default namespace
current-context: ...
```
```bash
k config get-contexts
k config use-context prod
k config set-context --current --namespace=team-a   # sticky namespace!
k config view --minify                              # current context only
```
**ServiceAccount tokens (modern way):**
```bash
k create sa bot
k create token bot                 # short-lived JWT (since 1.24 no auto secret)
```
Pod using a SA: `spec.serviceAccountName: bot`; disable mounting: `automountServiceAccountToken: false`.

---

## 7. Resource Management — LimitRange & ResourceQuota

**ResourceQuota** = ceiling for a NAMESPACE:
```yaml
apiVersion: v1
kind: ResourceQuota
metadata: {name: rq, namespace: team-a}
spec:
  hard:
    pods: "10"
    requests.cpu: "2"
    requests.memory: 4Gi
    limits.cpu: "4"
```
**LimitRange** = defaults/bounds for EACH container:
```yaml
apiVersion: v1
kind: LimitRange
metadata: {name: lr, namespace: team-a}
spec:
  limits:
  - type: Container
    default:        {cpu: 500m, memory: 256Mi}   # applied if pod sets no limits
    defaultRequest: {cpu: 100m, memory: 128Mi}
    max:            {cpu: "1",  memory: 1Gi}
```
- Quota active + pod without requests/limits = pod REJECTED (unless LimitRange fills defaults).
- Trap: pod creation fails silently inside a deployment → `k describe rs` shows the quota error.

**Drill:** create ns + quota, create a plain pod → watch it fail; add a LimitRange → succeeds.

---

## 8. Gateway API (in the current exam!)

Three layers:
```
GatewayClass (like a StorageClass, provided by controller e.g. nginx-gateway)
   └── Gateway (a listener: protocol/port/hostname)
         └── HTTPRoute (routing rules → backend Services)
```
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: gw, namespace: default}
spec:
  gatewayClassName: nginx
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    hostname: "app.example.com"
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: app-route}
spec:
  parentRefs: [{name: gw}]
  hostnames: ["app.example.com"]
  rules:
  - matches:
    - path: {type: PathPrefix, value: /api}
    backendRefs:
    - {name: api-svc, port: 8080}
  - matches:
    - path: {type: PathPrefix, value: /}
    backendRefs:
    - {name: web-svc, port: 80}
```
Also know **traffic split** (canary):
```yaml
    backendRefs:
    - {name: v1-svc, port: 80, weight: 90}
    - {name: v2-svc, port: 80, weight: 10}
```
`k get gatewayclass,gateway,httproute` to inspect.

---

## 9. JSONPath & Output Mastery

```bash
# basics
k get po -o jsonpath='{.items[*].metadata.name}'
k get no -o jsonpath='{.items[*].status.addresses[?(@.type=="InternalIP")].address}'
# newline separated:
k get po -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}'
# custom columns:
k get po -o custom-columns='NAME:.metadata.name,IMAGE:.spec.containers[0].image'
# sort:
k get pv --sort-by=.spec.capacity.storage
k get events --sort-by=.metadata.creationTimestamp
# write results to a file the grader checks:
k get po -o jsonpath='{...}' > /opt/answer.txt
```
Trick: get ANY object with `-o yaml` first, then figure out the path by eye.

---

## 10. Monitoring & Logging Architecture

- **metrics-server** = powers `k top`; NOT a long-term store. If `k top` fails → `k get po -n kube-system | grep metrics`.
- Container logs live on the node at `/var/log/containers/*.log` (symlinks to `/var/log/pods/...`).
- Control-plane logs (static pods): `k logs -n kube-system kube-apiserver-controlplane` or `crictl logs` if API is down.
- kubelet/containerd logs: `journalctl -u kubelet` / `journalctl -u containerd`.
- `k get --raw /readyz?verbose` — apiserver health endpoints (`/livez`, `/readyz`).
- Events are namespaced: `k get events -n x --sort-by=.metadata.creationTimestamp | tail`.

---

## 11. Pod Disruption Budgets (PDB)

Protects apps from voluntary disruptions (drain!):
```bash
k create pdb web-pdb --selector=app=web --min-available=2
```
```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata: {name: web-pdb}
spec:
  minAvailable: 2            # or maxUnavailable: 1
  selector:
    matchLabels: {app: web}
```
- `k drain` will HANG/refuse if evicting would violate a PDB — recognize this in troubleshooting!

---

## 12. Priority, Preemption & Runtime Classes

```yaml
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: high-prio}
value: 100000
globalDefault: false
description: "critical workloads"
```
Pod: `spec.priorityClassName: high-prio`. Higher value pods can **preempt** (evict) lower ones when nodes are full.

RuntimeClass (e.g., gVisor sandbox): pod sets `spec.runtimeClassName: gvisor` — know the field exists.

---

## 13. OS-Level Node Facts

```bash
# swap must be off for kubelet:
swapoff -a && sed -i '/swap/d' /etc/fstab
# required sysctl:
net.ipv4.ip_forward = 1
# check a port in use / listening:
ss -tlnp | grep 6443
# certificates dir quick look:
ls /etc/kubernetes/pki/
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -dates   # expiry
# static pod kubelet flag: staticPodPath in /var/lib/kubelet/config.yaml
grep staticPodPath /var/lib/kubelet/config.yaml
```

---

## 14. Rollout Strategies — details that get tested

```yaml
spec:
  strategy:
    type: RollingUpdate          # or Recreate (kill all, then create)
    rollingUpdate:
      maxSurge: 25%              # extra pods allowed above replicas
      maxUnavailable: 25%        # pods allowed below replicas
```
```bash
k rollout pause deploy/web       # batch multiple changes
k set image deploy/web nginx=nginx:1.27
k set resources deploy/web -c nginx --limits=memory=256Mi
k rollout resume deploy/web
k rollout status deploy/web --timeout=60s
```
- `Recreate` = downtime, needed when two versions can't coexist (e.g., DB lock).
- Rollout stuck? → new RS pods failing → `k describe rs <new-rs>`, fix, or `k rollout undo`.

---

## ✅ Deep-Dive Drills (do all in killercoda)
1. StatefulSet with volumeClaimTemplates + headless svc; verify per-pod DNS with a busybox nslookup.
2. Sidecar pod (app writes log, tail streams it); read the tail container's logs.
3. `k autoscale` a deployment; load it with `k run load --image=busybox -- sh -c "while true; do wget -qO- web; done"`; watch `k get hpa -w` scale up.
4. Create the Backup CRD + a Backup object; `k get bk`.
5. Create ns `q1` + ResourceQuota + LimitRange; prove a limitless pod gets defaulted.
6. Create a PDB minAvailable=2 on a 2-replica deploy, then try `k drain` — watch it block; scale to 3 → drain succeeds.
7. Write all node InternalIPs to /tmp/ips.txt using jsonpath only.
8. `kubeadm token create --print-join-command` and explain every flag out loud.