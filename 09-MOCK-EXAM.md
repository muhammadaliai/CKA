# 🧪 MOCK EXAM — 16 Questions, 2 Hours

**Rules:** Do this on killercoda.com/playgrounds/scenario/kubernetes. Set a 2-hour timer. Don't peek at solutions until done (or truly stuck). Passing = 11/16 correct (≈66%). Solutions at the bottom.

---

### Q1 (4%) — Namespaces & Pods
Create a namespace `apex`. In it, run a pod named `web-pod` with image `nginx:1.25` and label `tier=frontend`.

### Q2 (4%) — Deployment & Scaling
Create a deployment `api` in namespace `apex` with image `httpd:2.4`, 2 replicas. Then scale it to 4 replicas.

### Q3 (5%) — Rolling Update & Rollback
Update deployment `api` to image `httpd:alpine`. Verify the rollout succeeded. Then roll back to the previous version and confirm the image is `httpd:2.4` again.

### Q4 (6%) — Multi-container Pod
Create a pod `sidecar-pod` (default ns) with:
- container `main`: image `busybox`, command `sh -c "while true; do echo $(date) >> /var/log/app.log; sleep 5; done"`
- container `reader`: image `busybox`, command `sh -c "tail -f /var/log/app.log"`
- Both share an `emptyDir` volume mounted at `/var/log`.
Verify `kubectl logs sidecar-pod -c reader` shows dates.

### Q5 (6%) — Scheduling: nodeSelector + taint
a) Label node01 with `env=prod`.
b) Taint node01 with `env=prod:NoSchedule`.
c) Create pod `prod-app` (image nginx) that schedules ONLY on node01 (must tolerate the taint AND select the label). Verify with `-o wide`.

### Q6 (5%) — Static Pod
Create a static pod named `static-nginx` (image nginx) on the controlplane node. Verify it appears via `kubectl get pods`.

### Q7 (6%) — Service + NodePort
Expose deployment `api` (ns `apex`) as a NodePort service `api-svc` on port 80, nodePort 30100. Verify with curl from the node.

### Q8 (6%) — NetworkPolicy
In namespace `apex`, create a NetworkPolicy `allow-frontend` that allows ingress to pods labeled `app=api` ONLY from pods labeled `tier=frontend`, on TCP port 80. (Label the `api` deployment pods with `app=api` if needed.)

### Q9 (7%) — PV / PVC / Pod
a) Create PV `mock-pv`: 1Gi, RWO, hostPath `/mnt/mock`, storageClassName `manual`.
b) Create PVC `mock-pvc` in default ns: 500Mi, RWO, storageClassName `manual`.
c) Create pod `storage-pod` (image nginx) mounting the PVC at `/usr/share/nginx/html`.
Verify PVC is `Bound`.

### Q10 (6%) — ConfigMap & Secret
a) Create configmap `app-settings` with `LOG_LEVEL=debug`.
b) Create secret `app-creds` with `API_KEY=abc123`.
c) Create pod `config-pod` (image busybox, command `sleep 3600`) with BOTH injected as env vars (envFrom). Verify with `kubectl exec config-pod -- env`.

### Q11 (7%) — RBAC
a) Create serviceaccount `deploy-bot` in namespace `apex`.
b) Create a Role `deploy-role` in `apex` allowing get, list, create on deployments.
c) Bind them with RoleBinding `deploy-rb`.
d) Verify with `kubectl auth can-i` (should be YES for create deployments, NO for delete pods).

### Q12 (7%) — etcd Backup
Take an etcd snapshot and save it to `/opt/etcd-backup.db`. Verify the snapshot with `etcdctl snapshot status`.

### Q13 (6%) — Node Maintenance
Drain node01 (ignore daemonsets). Verify pods moved. Then uncordon it.

### Q14 (8%) — Troubleshooting: Broken Pod
Run: `kubectl create deployment fixme --image=nginx:1.99-fake --replicas=1`
The pod is broken. Diagnose and fix it so it runs image `nginx:1.25` and becomes Ready.

### Q15 (8%) — Troubleshooting: Node NotReady
Run: `ssh node01 "sudo systemctl stop kubelet"` — node01 will go NotReady.
Now diagnose (pretend you don't know why) and fix it. Node must return to Ready.

### Q16 (9%) — Troubleshooting: Broken Service
Run these to set up the broken scenario:
```bash
kubectl create deployment target --image=nginx --replicas=2
kubectl create service clusterip target-svc --tcp=80:80
```
The service `target-svc` returns no responses from the deployment's pods. Find why and fix it (do NOT delete the service). Verify: `kubectl run tmp --image=busybox:1.28 -it --rm -- wget -qO- target-svc` returns nginx HTML.

---
---

# ✅ SOLUTIONS

### Q1
```bash
kubectl create ns apex
kubectl run web-pod --image=nginx:1.25 --labels=tier=frontend -n apex
```

### Q2
```bash
kubectl create deployment api --image=httpd:2.4 --replicas=2 -n apex
kubectl scale deployment api --replicas=4 -n apex
```

### Q3
```bash
kubectl set image deployment/api httpd=httpd:alpine -n apex
kubectl rollout status deployment/api -n apex
kubectl rollout undo deployment/api -n apex
kubectl get deployment api -n apex -o jsonpath='{.spec.template.spec.containers[0].image}'   # httpd:2.4
```

### Q4
```bash
kubectl run sidecar-pod --image=busybox --dry-run=client -o yaml > sp.yaml
# edit sp.yaml to:
```
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: sidecar-pod
spec:
  volumes:
  - name: logs
    emptyDir: {}
  containers:
  - name: main
    image: busybox
    command: ["sh", "-c", "while true; do echo $(date) >> /var/log/app.log; sleep 5; done"]
    volumeMounts:
    - name: logs
      mountPath: /var/log
  - name: reader
    image: busybox
    command: ["sh", "-c", "tail -f /var/log/app.log"]
    volumeMounts:
    - name: logs
      mountPath: /var/log
```
```bash
kubectl apply -f sp.yaml
kubectl logs sidecar-pod -c reader
```

### Q5
```bash
kubectl label node node01 env=prod
kubectl taint node node01 env=prod:NoSchedule
```
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: prod-app
spec:
  nodeSelector:
    env: prod
  tolerations:
  - key: env
    operator: Equal
    value: prod
    effect: NoSchedule
  containers:
  - name: nginx
    image: nginx
```
```bash
kubectl apply -f prod-app.yaml && kubectl get pod prod-app -o wide   # NODE=node01
# cleanup taint later: kubectl taint node node01 env=prod:NoSchedule-
```

### Q6
```bash
# on controlplane:
kubectl run static-nginx --image=nginx --dry-run=client -o yaml > /etc/kubernetes/manifests/static-nginx.yaml
kubectl get pods    # static-nginx-controlplane appears
```

### Q7
```bash
kubectl expose deployment api -n apex --name=api-svc --port=80 --type=NodePort --dry-run=client -o yaml > svc.yaml
# edit svc.yaml: add "nodePort: 30100" under the port entry, then:
kubectl apply -f svc.yaml
curl localhost:30100      # from a node — Apache "It works!" page
```
(Note: httpd serves on port 80 by default, so port/targetPort 80 works.)

### Q8
```bash
kubectl label pods -n apex -l app=api app=api --overwrite   # deployment pods already have app=api from create deployment
```
```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend
  namespace: apex
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          tier: frontend
    ports:
    - protocol: TCP
      port: 80
```

### Q9
```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: mock-pv
spec:
  capacity:
    storage: 1Gi
  accessModes: ["ReadWriteOnce"]
  storageClassName: manual
  hostPath:
    path: /mnt/mock
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mock-pvc
spec:
  accessModes: ["ReadWriteOnce"]
  storageClassName: manual
  resources:
    requests:
      storage: 500Mi
---
apiVersion: v1
kind: Pod
metadata:
  name: storage-pod
spec:
  containers:
  - name: nginx
    image: nginx
    volumeMounts:
    - name: data
      mountPath: /usr/share/nginx/html
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: mock-pvc
```
```bash
kubectl get pvc mock-pvc    # Bound
```

### Q10
```bash
kubectl create configmap app-settings --from-literal=LOG_LEVEL=debug
kubectl create secret generic app-creds --from-literal=API_KEY=abc123
kubectl run config-pod --image=busybox --dry-run=client -o yaml --command -- sleep 3600 > cp.yaml
# edit cp.yaml, add under the container:
#    envFrom:
#    - configMapRef:
#        name: app-settings
#    - secretRef:
#        name: app-creds
kubectl apply -f cp.yaml
kubectl exec config-pod -- env | grep -e LOG_LEVEL -e API_KEY
```

### Q11
```bash
kubectl create sa deploy-bot -n apex
kubectl create role deploy-role --verb=get,list,create --resource=deployments -n apex
kubectl create rolebinding deploy-rb --role=deploy-role --serviceaccount=apex:deploy-bot -n apex
kubectl auth can-i create deployments --as=system:serviceaccount:apex:deploy-bot -n apex   # yes
kubectl auth can-i delete pods --as=system:serviceaccount:apex:deploy-bot -n apex          # no
```

### Q12
```bash
ETCDCTL_API=3 etcdctl snapshot save /opt/etcd-backup.db \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key
ETCDCTL_API=3 etcdctl snapshot status /opt/etcd-backup.db --write-out=table
```

### Q13
```bash
kubectl drain node01 --ignore-daemonsets --delete-emptydir-data
kubectl get pods -o wide     # everything on controlplane now
kubectl uncordon node01
```

### Q14
```bash
kubectl get pods                             # ImagePullBackOff
kubectl describe pod <fixme-pod>             # "failed to pull image nginx:1.99-fake"
kubectl set image deployment/fixme nginx=nginx:1.25
kubectl get pods                             # Running, 1/1 Ready
```

### Q15
```bash
kubectl get nodes                            # node01 NotReady
kubectl describe node node01                 # "Kubelet stopped posting node status"
ssh node01
systemctl status kubelet                     # inactive (dead)
sudo systemctl start kubelet
sudo systemctl enable kubelet
exit
kubectl get nodes                            # Ready (within ~30s)
```

### Q16
```bash
kubectl get endpoints target-svc             # EMPTY!
kubectl describe svc target-svc              # Selector: app=target-svc  ← WRONG
kubectl get pods --show-labels               # pods have app=target
kubectl edit svc target-svc                  # change selector to app: target
kubectl get endpoints target-svc             # now has 2 pod IPs
kubectl run tmp --image=busybox:1.28 -it --rm -- wget -qO- target-svc   # nginx HTML ✓
```
(Why broken: `kubectl create service clusterip target-svc` sets selector `app=target-svc` — the service NAME — but the deployment's pods are labeled `app=target`.)

---

## Scoring
- 14–16 correct: You're ready. 💪
- 11–13: Passing zone — review the ones you missed.
- <11: Redo modules for your weak areas, then retake this mock tomorrow.