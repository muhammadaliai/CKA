# Module 6: Security & App Config

## ⚡ TL;DR of this whole module

Two themes, one module:

| Theme | Tools | Question answered |
|---|---|---|
| 🔐 Security | certificates, RBAC, ServiceAccounts, SecurityContext | "WHO can do WHAT?" |
| ⚙️ Config | ConfigMaps, Secrets | "How do I inject settings without rebuilding images?" |

Read one section → do the matching drill → next.

---

## 6.1 How the apiserver decides (3 gates)

Every request passes 3 gates, in order:

```
request → ① Authentication → ② Authorization → ③ Admission → etcd
            "who are you?"     "may YOU do THIS?"   "is the object legal?"
```

- ① = certificates / ServiceAccount tokens
- ② = RBAC (this module's star)
- ③ = admission controllers (quota checks, defaults; know the concept)

Two kinds of "who":
- **Users** (humans) — NOT Kubernetes objects. A "user" = whatever name is in your client certificate.
- **ServiceAccounts** (programs/pods) — ARE Kubernetes objects.

---

## 6.2 Certificates — how humans authenticate

- All cluster traffic = TLS. One CA rules them all: `/etc/kubernetes/pki/ca.crt` + `ca.key`.
- Your identity = a client certificate. ⭐ **CN = username, O = group:**
  - `CN=jane, O=developers` → user "jane" in group "developers"
- kubeadm already made certs for every component: `/etc/kubernetes/pki/`

**Check a cert's expiry (exam task):**
```bash
kubeadm certs check-expiration                                  # all component certs
openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -text | grep -A2 Validity
kubeadm certs renew all                                         # renew everything
```

### ⭐ The CSR flow — "give user jane access" (classic exam task)

1. Jane makes a key + CSR (certificate request):
```bash
openssl genrsa -out jane.key 2048
openssl req -new -key jane.key -subj "/CN=jane" -out jane.csr
```
2. Wrap it in a CertificateSigningRequest object (⚠️ base64 the CSR, one line):
```yaml
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: jane
spec:
  request: <cat jane.csr | base64 | tr -d "\n">
  signerName: kubernetes.io/kube-apiserver-client   # "sign me as a client cert"
  usages: ["client auth"]
```
3. Admin approves + extracts the signed cert:
```bash
kubectl get csr                          # jane: Pending
kubectl certificate approve jane         # (or: kubectl certificate deny jane)
kubectl get csr jane -o jsonpath='{.status.certificate}' | base64 -d > jane.crt
```
Jane now authenticates. But she can do NOTHING — authentication ≠ authorization. Next: RBAC.

---

### 🏋️ Do this now (Drill 6)

**Drill 6 — CSR approve flow.**
```bash
openssl genrsa -out u.key 2048
openssl req -new -key u.key -subj "/CN=drilluser" -out u.csr
cat u.csr | base64 | tr -d "\n"     # paste into the CSR object's spec.request
# create the CertificateSigningRequest (skeleton: docs → "certificatesigningrequest")
kubectl get csr                      # Pending
kubectl certificate approve drilluser
kubectl get csr                      # Approved,Issued
```
Lesson: the object is `CertificateSigningRequest`, the approval is one command. Docs page has the exact skeleton — don't memorize, find fast.

---

## 6.3 RBAC — the permission system ⭐

4 objects, 2 questions:

| | "What is allowed?" | "Who gets it?" |
|---|---|---|
| namespace-scoped | **Role** | **RoleBinding** |
| cluster-wide | **ClusterRole** | **ClusterRoleBinding** |

🧠 Picture: Role = a keycard's permissions. Binding = handing the keycard to someone.

### Role — a list of allowed verbs on resources

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-reader
  namespace: dev              # Role = valid in ONE namespace only
rules:
- apiGroups: [""]             # "" = the CORE group (pods, services, configmaps...)
  resources: ["pods"]
  verbs: ["get", "list", "watch"]
- apiGroups: ["apps"]         # deployments live in "apps" — NOT core!
  resources: ["deployments"]
  verbs: ["get", "list"]
```

⚠️ **#1 RBAC bug: wrong apiGroups.**
- core (`""`): pods, services, configmaps, secrets, pv, pvc, namespaces
- `apps`: deployments, replicasets, daemonsets, statefulsets
- `batch`: jobs, cronjobs
- Forgot which? `kubectl api-resources | grep deployment` → APIVERSION column.

### RoleBinding — attach the Role to someone

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: jane-reads-pods
  namespace: dev
subjects:                     # WHO
- kind: User                  # or Group, or ServiceAccount
  name: jane
  apiGroup: rbac.authorization.k8s.io
roleRef:                      # WHAT (exactly ONE role, immutable after creation)
  kind: Role
  name: pod-reader
  apiGroup: rbac.authorization.k8s.io
```

### ClusterRole / ClusterRoleBinding — same idea, no namespace walls

- Needed for cluster-scoped resources: **nodes, PVs, namespaces themselves**. A Role literally can't grant nodes — they aren't IN a namespace.
- ⭐ Mix-and-match trick: **ClusterRole + RoleBinding** = reusable permission list, applied per-namespace. (RoleBinding limits it to its own namespace.)

| Combination | Result |
|---|---|
| Role + RoleBinding | permissions in one namespace |
| ClusterRole + ClusterRoleBinding | permissions everywhere |
| ClusterRole + RoleBinding | shared definition, ONE namespace's scope |

### ⭐ Do it all imperatively (fastest in exam)

```bash
kubectl create role pod-reader --verb=get,list,watch --resource=pods -n dev
kubectl create rolebinding jane-reads --role=pod-reader --user=jane -n dev
kubectl create clusterrole node-reader --verb=get,list --resource=nodes
kubectl create clusterrolebinding jane-nodes --clusterrole=node-reader --user=jane
```

### ⭐ THE verification command (use after EVERY RBAC task)

```bash
kubectl auth can-i list pods --as jane -n dev          # yes / no
kubectl auth can-i create deployments --as jane -n dev
kubectl auth can-i '*' '*' --as system:serviceaccount:dev:mysa
```
`--as` = impersonate. Free, instant proof your binding works. Never skip it.

---

### 🏋️ Do this now (Drill 1)

**Drill 1 — Full RBAC loop, imperative only, 2 minutes.**
```bash
kubectl create ns rbac-test
kubectl create role dep-reader --verb=get,list --resource=deployments -n rbac-test
kubectl create rolebinding bob-reads --role=dep-reader --user=bob -n rbac-test
kubectl auth can-i list deployments --as bob -n rbac-test    # yes ✅
kubectl auth can-i delete deployments --as bob -n rbac-test  # no ✅
kubectl auth can-i list deployments --as bob                 # no — wrong namespace ✅
```
Lesson: create → bind → VERIFY with `auth can-i`. All three answers must match expectations, including the "no"s.

---

## 6.4 ServiceAccounts — identity for PODS

- Every pod runs AS a ServiceAccount (default: the `default` SA of its namespace — which has NO permissions).
- App inside a pod needs to call the Kubernetes API? → give it its own SA + RBAC:

```bash
kubectl create serviceaccount app-sa -n dev
kubectl create rolebinding app-sa-reads --role=pod-reader \
  --serviceaccount=dev:app-sa -n dev        # note the namespace:name format
```

```yaml
# pod uses it:
spec:
  serviceAccountName: app-sa      # ← under spec, sibling of containers
  containers: [...]
```

- The SA's token is auto-mounted into the pod at `/var/run/secrets/kubernetes.io/serviceaccount/`.
- Don't need API access? `automountServiceAccountToken: false` (hardening).
- Subject name in RBAC/auth commands: `system:serviceaccount:<namespace>:<name>`.

---

### 🏋️ Do this now (Drill 2)

**Drill 2 — ServiceAccount wired to a pod.**
```bash
kubectl create sa app-sa
kubectl create clusterrole pod-lister --verb=list --resource=pods
kubectl create clusterrolebinding app-sa-lists --clusterrole=pod-lister --serviceaccount=default:app-sa
kubectl run api-pod --image=nginx --dry-run=client -o yaml > ap.yaml
# edit: add under spec:    serviceAccountName: app-sa
kubectl apply -f ap.yaml
kubectl auth can-i list pods --as system:serviceaccount:default:app-sa   # yes
```
Lesson: SA subjects = `namespace:name` in the binding, `system:serviceaccount:ns:name` in auth checks.

---

## 6.5 ConfigMaps — settings outside the image

Problem: same image, different settings per environment. Rebuilding per env = ❌.
**ConfigMap = a dictionary of key→value settings**, injected at runtime.

```bash
kubectl create configmap app-config \
  --from-literal=MODE=production \
  --from-literal=DB_HOST=db.prod \
  --from-file=nginx.conf                    # file name = key, content = value
```

### 2 ways into the pod

```yaml
spec:
  containers:
  - name: app
    image: nginx
    # WAY 1: as environment variables
    envFrom:                        # ALL keys become env vars
    - configMapRef:
        name: app-config
    env:                            # ...or cherry-pick ONE key
    - name: MODE
      valueFrom:
        configMapKeyRef:
          name: app-config
          key: MODE
    # WAY 2: as files in a folder
    volumeMounts:
    - name: config-vol
      mountPath: /etc/config        # each key = a file here (nginx.conf, MODE...)
  volumes:
  - name: config-vol
    configMap:
      name: app-config
```

### ⚠️ THE trap: env vars are read AT STARTUP

- Change the ConfigMap → running pods keep the OLD values (env style; volume style updates after ~a minute).
- ⭐ Standard exam combo: `kubectl edit configmap app-config` → then `kubectl rollout restart deployment app` (M2) to make pods re-read it.

---

### 🏋️ Do this now (Drill 3)

**Drill 3 — ConfigMap env trap, experienced live.**
```bash
kubectl create configmap mode-cm --from-literal=MODE=dev
kubectl create deployment cfg --image=nginx --dry-run=client -o yaml > cfg.yaml
# edit: give the container   envFrom: [{configMapRef: {name: mode-cm}}]
kubectl apply -f cfg.yaml
kubectl exec deploy/cfg -- env | grep MODE       # MODE=dev
kubectl edit configmap mode-cm                   # change to MODE=prod
kubectl exec deploy/cfg -- env | grep MODE       # STILL dev! ⚠️
kubectl rollout restart deployment cfg
kubectl exec deploy/cfg -- env | grep MODE       # NOW prod ✅
```
Lesson: env vars snapshot at container start. edit configmap + rollout restart = the standard pair.

---

## 6.6 Secrets — ConfigMaps for sensitive data

Same mechanics as ConfigMaps (env or volume), different intent + one gotcha:

```bash
kubectl create secret generic db-secret \
  --from-literal=username=admin \
  --from-literal=password=s3cret
```

```yaml
# injection — identical shapes, with "secret" words:
    envFrom:
    - secretRef:                    # (was configMapRef)
        name: db-secret
    env:
    - name: DB_PASS
      valueFrom:
        secretKeyRef:               # (was configMapKeyRef)
          name: db-secret
          key: password
  volumes:
  - name: sec-vol
    secret:
      secretName: db-secret         # ⚠️ secretName, not name!
```

### ⚠️ base64 = encoding, NOT encryption

- `kubectl get secret db-secret -o yaml` shows values base64-ENCODED. Anyone can decode:
```bash
echo czNjcmV0 | base64 -d          # → s3cret
kubectl get secret db-secret -o jsonpath='{.data.password}' | base64 -d   # ⭐ exam one-liner
```
- Writing a Secret by YAML? `data:` needs base64'd values — or use `stringData:` and write plaintext (Kubernetes encodes for you).
- Real protection = RBAC (limit who can `get secrets`) + encryption-at-rest in etcd.

---

### 🏋️ Do this now (Drill 4)

**Drill 4 — Secret decode one-liner.**
```bash
kubectl create secret generic creds --from-literal=password=hunter2
kubectl get secret creds -o jsonpath='{.data.password}' | base64 -d; echo
# expect: hunter2
```
Lesson: base64 hides nothing. This one-liner appears in exams and real life weekly.

---

## 6.7 SecurityContext — lock the container down

Two levels — pod-wide defaults, per-container overrides (container wins):

```yaml
spec:
  securityContext:                  # POD level
    runAsUser: 1000                 # UID for all containers
    runAsGroup: 3000
    fsGroup: 2000                   # group ownership of mounted volumes
  containers:
  - name: app
    image: nginx
    securityContext:                # CONTAINER level (overrides pod)
      runAsNonRoot: true            # refuse to start if image wants root
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        add: ["NET_ADMIN"]          # grant ONE root-power, not all of root
        drop: ["ALL"]
```

- `capabilities` = root's powers split into pieces; grant only what's needed. ⚠️ Container-level ONLY (not pod-level).
- Verify: `kubectl exec pod -- id` → `uid=1000`.
- 🔗 M8: pod `CreateContainerConfigError` + "runAsNonRoot" event = image runs as root but context forbids it.

---

### 🏋️ Do this now (Drill 5)

**Drill 5 — SecurityContext: prove the UID.**
```bash
kubectl run secpod --image=busybox --dry-run=client -o yaml -- sleep 3600 > sp.yaml
# edit: add under spec:    securityContext: {runAsUser: 1000}
kubectl apply -f sp.yaml
kubectl exec secpod -- id        # expect: uid=1000
```
Lesson: pod-level securityContext = one line + one verify. Free exam points.

---

## 🏋️ DRILLS (killercoda playground)

> Try the Goal cold first. Steps = answer key. Never skip the Lesson.

**Drill 1 — Full RBAC loop, imperative only, 2 minutes.**
```bash
kubectl create ns rbac-test
kubectl create role dep-reader --verb=get,list --resource=deployments -n rbac-test
kubectl create rolebinding bob-reads --role=dep-reader --user=bob -n rbac-test
kubectl auth can-i list deployments --as bob -n rbac-test    # yes ✅
kubectl auth can-i delete deployments --as bob -n rbac-test  # no ✅
kubectl auth can-i list deployments --as bob                 # no — wrong namespace ✅
```
Lesson: create → bind → VERIFY with `auth can-i`. All three answers must match expectations, including the "no"s.

**Drill 2 — ServiceAccount wired to a pod.**
```bash
kubectl create sa app-sa
kubectl create clusterrole pod-lister --verb=list --resource=pods
kubectl create clusterrolebinding app-sa-lists --clusterrole=pod-lister --serviceaccount=default:app-sa
kubectl run api-pod --image=nginx --dry-run=client -o yaml > ap.yaml
# edit: add under spec:    serviceAccountName: app-sa
kubectl apply -f ap.yaml
kubectl auth can-i list pods --as system:serviceaccount:default:app-sa   # yes
```
Lesson: SA subjects = `namespace:name` in the binding, `system:serviceaccount:ns:name` in auth checks.

**Drill 3 — ConfigMap env trap, experienced live.**
```bash
kubectl create configmap mode-cm --from-literal=MODE=dev
kubectl create deployment cfg --image=nginx --dry-run=client -o yaml > cfg.yaml
# edit: give the container   envFrom: [{configMapRef: {name: mode-cm}}]
kubectl apply -f cfg.yaml
kubectl exec deploy/cfg -- env | grep MODE       # MODE=dev
kubectl edit configmap mode-cm                   # change to MODE=prod
kubectl exec deploy/cfg -- env | grep MODE       # STILL dev! ⚠️
kubectl rollout restart deployment cfg
kubectl exec deploy/cfg -- env | grep MODE       # NOW prod ✅
```
Lesson: env vars snapshot at container start. edit configmap + rollout restart = the standard pair.

**Drill 4 — Secret decode one-liner.**
```bash
kubectl create secret generic creds --from-literal=password=hunter2
kubectl get secret creds -o jsonpath='{.data.password}' | base64 -d; echo
# expect: hunter2
```
Lesson: base64 hides nothing. This one-liner appears in exams and real life weekly.

**Drill 5 — SecurityContext: prove the UID.**
```bash
kubectl run secpod --image=busybox --dry-run=client -o yaml -- sleep 3600 > sp.yaml
# edit: add under spec:    securityContext: {runAsUser: 1000}
kubectl apply -f sp.yaml
kubectl exec secpod -- id        # expect: uid=1000
```
Lesson: pod-level securityContext = one line + one verify. Free exam points.

**Drill 6 — CSR approve flow.**
```bash
openssl genrsa -out u.key 2048
openssl req -new -key u.key -subj "/CN=drilluser" -out u.csr
cat u.csr | base64 | tr -d "\n"     # paste into the CSR object's spec.request
# create the CertificateSigningRequest (skeleton: docs → "certificatesigningrequest")
kubectl get csr                      # Pending
kubectl certificate approve drilluser
kubectl get csr                      # Approved,Issued
```
Lesson: the object is `CertificateSigningRequest`, the approval is one command. Docs page has the exact skeleton — don't memorize, find fast.

**NEXT → 07-cluster-maintenance.md**