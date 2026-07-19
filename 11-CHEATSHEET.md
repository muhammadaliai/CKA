# ⚡ THE CHEATSHEET — Everything at Your Fingertips

Read this the morning of the exam. If you know everything on this page cold, you pass.

## Setup (first 60 seconds)
```bash
export do="--dry-run=client -o yaml"
export now="--force --grace-period=0"
alias k=kubectl        # usually preset
```

## Create Anything Fast
```bash
k run p1 --image=nginx $do > p.yaml                          # Pod
k run p1 --image=busybox $do --command -- sleep 3600 > p.yaml # Pod w/ command
k create deploy d1 --image=nginx --replicas=3 $do > d.yaml    # Deployment
k expose deploy d1 --name=s1 --port=80 --target-port=8080 --type=NodePort $do > s.yaml
k create svc clusterip s1 --tcp=80:8080                       # Svc (selector=app:s1 ⚠)
k create ns team-a                                            # Namespace
k create cm c1 --from-literal=k=v --from-file=f.txt           # ConfigMap
k create secret generic s1 --from-literal=pass=123            # Secret
k create sa bot                                               # ServiceAccount
k create job j1 --image=busybox -- sh -c "echo hi"            # Job
k create cronjob cj1 --image=busybox --schedule="*/5 * * * *" -- sh -c "echo hi"
k create role r1 --verb=get,list,watch --resource=pods        # Role
k create rolebinding rb1 --role=r1 --serviceaccount=ns:bot    # RoleBinding
k create clusterrole cr1 --verb=get --resource=nodes
k create clusterrolebinding crb1 --clusterrole=cr1 --user=jane
k create ingress i1 --rule="host.com/path*=svc:80" $do
k create quota q1 --hard=pods=10,cpu=2 -n team-a              # ResourceQuota
```

## Change Things Fast
```bash
k set image deploy/d1 nginx=nginx:1.26      # update image
k scale deploy d1 --replicas=5
k edit deploy d1                            # live edit (deploy fields OK)
k replace -f p.yaml --force                 # for immutable pod fields
k label node n1 disk=ssd                    # add label ( -  to remove: disk-)
k taint node n1 key=val:NoSchedule          # add taint (trailing - removes)
k annotate pod p1 note=x
k rollout status deploy/d1
k rollout undo deploy/d1 [--to-revision=2]
k rollout history deploy/d1
k rollout restart deploy/d1
```

## Inspect Fast
```bash
k get po -o wide -A --show-labels
k get po --sort-by=.metadata.creationTimestamp
k get po -l app=web,env=prod
k get all -n ns1
k describe po p1 | tail -20                 # events!
k get events --sort-by=.metadata.creationTimestamp
k logs p1 [-c cont] [--previous] [-f]
k exec -it p1 [-c cont] -- sh
k get po p1 -o jsonpath='{.spec.containers[0].image}'
k get po -o custom-columns=NAME:.metadata.name,IMG:.spec.containers[0].image
k api-resources | grep -i netpol            # find shortnames/apiVersions
k explain pod.spec.tolerations              # field docs in terminal
k top nodes / k top pods -A --sort-by=cpu   # metrics
k auth can-i create pods --as=system:serviceaccount:ns:bot -n ns
```

## Numbers to Memorize
| What | Value |
|---|---|
| apiserver port | 6443 |
| etcd client port | 2379 |
| kubelet port | 10250 |
| NodePort range | 30000–32767 |
| CoreDNS svc name | kube-dns (ns kube-system) |
| DNS pattern (svc) | `svc.ns.svc.cluster.local` |
| DNS pattern (pod) | `1-2-3-4.ns.pod.cluster.local` |
| Static pods dir | /etc/kubernetes/manifests/ |
| Kubelet config | /var/lib/kubelet/config.yaml |
| Kubelet systemd drop-in | /etc/systemd/system/kubelet.service.d/10-kubeadm.conf |
| PKI dir | /etc/kubernetes/pki/ |
| CNI configs | /etc/cni/net.d/ |
| Pass mark | 66% |

## etcd Backup / Restore (WILL be on the exam)
```bash
# BACKUP
ETCDCTL_API=3 etcdctl snapshot save /opt/backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
ETCDCTL_API=3 etcdctl snapshot status /opt/backup.db --write-out=table
# (ETCDCTL_API=3 is optional on modern etcdctl — v3 is the default)

# RESTORE (to NEW dir, then point etcd at it) — etcdutl = modern tool:
etcdutl snapshot restore /opt/backup.db --data-dir=/var/lib/etcd-restore
# (fallback if etcdutl missing: ETCDCTL_API=3 etcdctl snapshot restore ... — works, warns)
vim /etc/kubernetes/manifests/etcd.yaml
#   → volumes: hostPath: path: /var/lib/etcd-restore   (the etcd-data volume)
# etcd pod restarts automatically; verify: k get po -A
```
(Cert paths if forgotten: `cat /etc/kubernetes/manifests/etcd.yaml | grep file`)

## Cluster Upgrade (kubeadm) — sequence
```bash
# CONTROLPLANE:
apt update && apt-cache madison kubeadm             # find version
apt-get install -y kubeadm=1.35.x-*                 # (allow-change-held-packages if held)
kubeadm upgrade plan
kubeadm upgrade apply v1.35.x
k drain controlplane --ignore-daemonsets
apt-get install -y kubelet=1.35.x-* kubectl=1.35.x-*
systemctl daemon-reload && systemctl restart kubelet
k uncordon controlplane

# EACH WORKER (from controlplane: k drain node01 ...; then ssh node01):
apt-get install -y kubeadm=1.35.x-*
kubeadm upgrade node
apt-get install -y kubelet=1.35.x-*
systemctl daemon-reload && systemctl restart kubelet
# back on controlplane: k uncordon node01
```

## Node Maintenance
```bash
k cordon node01               # no new pods
k drain node01 --ignore-daemonsets --delete-emptydir-data --force
k uncordon node01
```

## Troubleshooting Decision Tree
```
Pod Pending          → describe: resources? nodeSelector? taint? PVC unbound?
ImagePullBackOff     → wrong image name/tag → k set image
CrashLoopBackOff     → k logs --previous → fix command/env/config
CreateContainerConfigError → missing ConfigMap/Secret → create it
Node NotReady        → ssh → systemctl status kubelet → start it → journalctl -u kubelet
kubectl refuses (6443 down) → /etc/kubernetes/manifests/kube-apiserver.yaml typo
                              → crictl ps -a | grep api → crictl logs <id>
Svc not working      → k get endpoints X → EMPTY = selector mismatch or pod NotReady
                       (v1.33+ deprecation warning = ignore; NotFound = svc name/ns wrong)
                     → check targetPort == container port
DNS broken           → k get po -n kube-system -l k8s-app=kube-dns
Pods not scheduled (no events at all) → kube-scheduler manifest broken
Deploy not making pods → kube-controller-manager broken
```

## Pod Spec Fragments (type from memory)
```yaml
# toleration
tolerations:
- key: env
  operator: Equal      # or Exists (no value)
  value: prod
  effect: NoSchedule

# nodeSelector
nodeSelector:
  disk: ssd

# node affinity (required)
affinity:
  nodeAffinity:
    requiredDuringSchedulingIgnoredDuringExecution:
      nodeSelectorTerms:
      - matchExpressions:
        - {key: disk, operator: In, values: [ssd]}

# resources
resources:
  requests: {cpu: 100m, memory: 128Mi}
  limits: {cpu: 500m, memory: 256Mi}

# probes
livenessProbe:
  httpGet: {path: /healthz, port: 8080}
  initialDelaySeconds: 5
  periodSeconds: 10
readinessProbe:
  exec: {command: [cat, /tmp/ready]}

# env from cm/secret (single key)
env:
- name: DB_HOST
  valueFrom:
    configMapKeyRef: {name: my-cm, key: host}
- name: DB_PASS
  valueFrom:
    secretKeyRef: {name: my-sec, key: pass}

# all keys
envFrom:
- configMapRef: {name: my-cm}
- secretRef: {name: my-sec}

# volume: cm / secret / pvc / emptyDir / hostPath
volumes:
- name: v1
  configMap: {name: my-cm}
- name: v2
  secret: {secretName: my-sec}
- name: v3
  persistentVolumeClaim: {claimName: my-pvc}
- name: v4
  emptyDir: {}
- name: v5
  hostPath: {path: /data}

# securityContext
securityContext:            # pod-level
  runAsUser: 1000
  fsGroup: 2000
containers:
- securityContext:          # container-level
    allowPrivilegeEscalation: false
    capabilities: {add: [NET_ADMIN]}
```

## NetworkPolicy Rules of Thumb
- Empty `podSelector: {}` = all pods in the namespace.
- `policyTypes: [Ingress]` with no `ingress:` rules = DENY all inbound.
- One `-` before two selectors = AND (same rule). Two `-` = OR (separate rules).
- Don't forget: policies only work if the CNI supports them (exam clusters do).

## RBAC Quick Facts
- Role/RoleBinding = namespaced. ClusterRole/ClusterRoleBinding = cluster-wide.
- RoleBinding CAN reference a ClusterRole (grants it within one ns).
- Deployments are apiGroup `apps`; pods/services/cm are `""` (core).
- Verify: `k auth can-i <verb> <resource> --as=<user|system:serviceaccount:ns:name> -n <ns>`

## Certs / Users (CSR flow)
```bash
openssl genrsa -out jane.key 2048
openssl req -new -key jane.key -subj "/CN=jane" -out jane.csr
cat jane.csr | base64 -w 0                     # goes in CSR yaml .spec.request
# CSR yaml: signerName: kubernetes.io/kube-apiserver-client, usages: [client auth]
k apply -f csr.yaml && k certificate approve jane
k get csr jane -o jsonpath='{.status.certificate}' | base64 -d > jane.crt
# check cluster cert expiry:
kubeadm certs check-expiration
```

## Helm & Kustomize (new-ish CKA topics)
```bash
helm repo add bitnami https://charts.bitnami.com/bitnami && helm repo update
helm search repo nginx
helm install myrel bitnami/nginx -n web --create-namespace
helm upgrade myrel bitnami/nginx --set replicaCount=3
helm list -A ; helm history myrel ; helm rollback myrel 1 ; helm uninstall myrel
helm show values bitnami/nginx > values.yaml     # inspect defaults

k apply -k ./dir-with-kustomization/             # kustomize apply
k kustomize ./dir/                               # render only
```

## Golden Rules
1. `kubectl config use-context` FIRST on every question.
2. Note the NAMESPACE. `-n` everywhere.
3. describe → Events answers most things.
4. Verify end state before moving on.
5. Stuck 8 min → flag → next question.