# Module 15: Guided Drills — the 19 Repo Questions 🎯

## Read this first (2 minutes)

**What is this file?** 19 practice tasks that look like real CKA exam questions. For each one you get:
1. The **question exactly as written** in the practice repo (untouched — even its typos).
2. **"In plain English"** — what the question is actually asking, in simple words.
3. **Step-by-step instructions** — every command written out in full. Copy, paste, done. Each step tells you WHY you're doing it.
4. A **check** at the end so you know you got it right.

**Where do I do this?** In a free online terminal: https://killercoda.com/playgrounds/scenario/kubernetes — open it in your browser, you get a real Kubernetes cluster for 1 hour. When time runs out, just open it again.

**How each drill works — the 4-step ritual:**
```bash
# Step A: (once per session) download the practice repo:
git clone -b custom-main https://github.com/markdjones82/CKA-PREP-2025-v2.git
cd CKA-PREP-2025-v2

# Step B: go into the question's folder and build the scenario:
cd Question-1-MariaDB-Persistent-volume     # (folder name changes per drill)
bash LabSetUp.bash                          # this creates the broken/starting situation

# Step C: solve the task (that's the drill)

# Step D: grade yourself, then clean up:
bash validate.bash     # tells you PASS or FAIL
bash cleanup.bash      # removes everything so the next drill starts clean
```

**How to study with this file:**
- **Round 1:** follow my steps exactly. Type every command yourself (don't just read). You WILL understand more by typing.
- **Round 2:** re-do the drill looking only at the question. Peek at steps when stuck.
- **Round 3:** question only, no peeking, under the target time. That's exam-ready.

---

## DRILL 1 — Reuse an old disk for a new database 🕐 target 8 min

```bash
cd Question-1-MariaDB-Persistent-volume && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question:
# A user accidentally deleted the MariaDB Deployment in the mariadb namespace. The deployment
# was configured with persistent storage. Your responsibility is to re-establish the deployment
# while ensuring data is preserved by reusing the available PersistentVolume

#Task
# A PersistentVolume already exists and is retained for reuse. Only one PV exists
# Create a Persistent Volume Claim (PVC) named mariadb in the mariadb namespace with the spec
# Access Mode = ReadWriteOnce
# Storage = 250Mi
# Edit the MariaDb Deployment file located at ~/mariadb-deploy.yaml to use the PVC created in the previous step
# Apply the updated Deployment file to the cluster
# Ensure the MariaDB Deployment is running and Stable

#Video Link - https://youtu.be/aXvvc1EB1zg

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# Concepts -> Storage -> Persistent Volumes
# https://kubernetes.io/docs/concepts/storage/persistent-volumes/
```

**🟢 In plain English:**
A **PersistentVolume (PV)** is a disk. A **PersistentVolumeClaim (PVC)** is a "ticket" a pod uses to grab a disk. Someone deleted the database app, but the disk (with the data on it) still exists. Your job: make a new ticket (PVC), connect it to the old disk, and restart the database app using that ticket.

**The catch you must know:** when a PVC is deleted, its old disk goes into `Released` state. A `Released` disk **refuses new tickets** — it still "remembers" the dead old ticket. You must erase that memory first.

**Step by step:**

1. Look at the disk:
```bash
kubectl get pv
```
You'll see STATUS = `Released`. That's the problem described above.

2. Erase the disk's memory of the old dead ticket (replace `<pv-name>` with the name you see):
```bash
kubectl patch pv <pv-name> -p '{"spec":{"claimRef":null}}'
kubectl get pv    # STATUS should now say "Available" — it accepts tickets again
```
(`claimRef` = the field where the PV remembers which claim owned it. Setting it to `null` erases it.)

3. Before writing the PVC, check the PV's storage class name (they must match or they won't connect):
```bash
kubectl get pv -o jsonpath='{.items[0].spec.storageClassName}'; echo
```

4. Create the ticket (PVC). Make a file:
```bash
vi pvc.yaml
```
Put this in (if step 3 printed a name, put it in `storageClassName`; if it printed nothing, use `""`):
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mariadb
  namespace: mariadb
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 250Mi
  storageClassName: ""    # ← must match the PV's storageClassName from step 3
```
```bash
kubectl apply -f pvc.yaml
kubectl get pvc -n mariadb    # STATUS must say "Bound" (= ticket connected to disk). Wait for it.
```

5. Edit the deployment file the question mentions:
```bash
vi ~/mariadb-deploy.yaml
```
Scroll to the `volumes:` section near the bottom. Make sure it points at YOUR PVC:
```yaml
      volumes:
      - name: mariadb-storage          # (whatever name is already there — keep it)
        persistentVolumeClaim:
          claimName: mariadb           # ← must be exactly "mariadb" (your PVC's name)
```

6. Apply and watch it start:
```bash
kubectl apply -f ~/mariadb-deploy.yaml
kubectl get pods -n mariadb -w        # wait until STATUS = Running, then Ctrl+C
```

**Check:** `bash validate.bash` → PASS. Then `bash cleanup.bash`.
**Still stuck?** Module 14 Q1 explains the whole thing again with pictures-in-words.

---

## DRILL 2 — Helm: render ArgoCD without CRDs 🕐 target 10 min

```bash
cd Question-2-ArgoCD && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question ArgoCD

#Task
# Install Argo CD in a kubernetes cluster using helm while ensuring the CRDs are not installed
# (as they are pre installed)
# 1. Add the official Argo CD Helm repository with the name argocd (https://argoproj.github.io/argo-helm)
# 2. Create a namespace called argocd
# 3. Generate a Helm template from the Argo CD chart version 7.7.3 for the argocd namespace
# 4. Ensure that CRDs are not installed by configuring the chart accordingly
# 5. Save the generated YAML manifest to /root/argo-helm.yaml

# Note: The `--skip-crds` Helm flag does NOT reliably prevent CRD installation for all charts.
# Some charts (like argo-cd) bundle CRDs as regular templates controlled by a chart value. 
# Hint search for the crds value in the argo-cd chart and set it to false to prevent CRD installation.

# Video link - https://youtu.be/e0YGRSjb8CU
```

**🟢 In plain English:**
**Helm** = an app store for Kubernetes. A **chart** = an app package. `helm template` = "don't install the app, just print out all the YAML it WOULD install." **CRDs** = extra resource types an app teaches Kubernetes. The task: print ArgoCD's YAML to a file, but WITHOUT the CRD parts — and the question itself hints there's a special switch (`crds` value) for that.

**Step by step:**

1. Add the app store shelf and refresh it:
```bash
helm repo add argocd https://argoproj.github.io/argo-helm
helm repo update
```

2. Create the namespace (a namespace = a folder inside the cluster):
```bash
kubectl create namespace argocd
```

3. Find the CRD on/off switch inside the chart's settings:
```bash
helm show values argocd/argo-cd --version 7.7.3 | grep -i "crds:" -A 3
```
You'll see a `crds:` section with `install: true`. So the switch is `crds.install` and we need it `false`.

4. Print the YAML with that switch off, into the file:
```bash
helm template argocd argocd/argo-cd --version 7.7.3 --namespace argocd --set crds.install=false > /root/argo-helm.yaml
```
(word by word: `template` = print don't install · `argocd` = a release name, any name works · `argocd/argo-cd` = shelf/app · `--set crds.install=false` = flip the switch · `>` = save output to the file.)

5. Prove there are no CRDs in the file (must print `0`):
```bash
grep -c CustomResourceDefinition /root/argo-helm.yaml
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q2 teaches Helm from zero.

---

## DRILL 3 — Add a sidecar container 🕐 target 8 min

```bash
cd Question-3-Sidecar && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question SideCar

# Task
# Update the existing wordpress deployment adding a sidecar container named sidecar using the busybox:stable
# image to the existing pod
# The new sidecar container has to run the following command (as given by the exam task):
"/bin/sh -c tail -f /var/log/wordpress.log"
# Note: In your solution use `tail -F` (capital F) – it follows log files across
# rotation and re-creation, whereas `-f` (lowercase) can miss logs after rotation.

#Video link - https://youtu.be/3xraEGGQJDY

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# Concepts -> Workloads -> pod -> Sidecar Containers
# https://kubernetes.io/docs/concepts/workloads/pods/sidecar-containers/
```

**🟢 In plain English:**
A **sidecar** = a little helper container that lives inside the same pod as the main app. Here the main app (wordpress) writes a log file, and your helper's only job is to read that log file out loud forever (`tail -F` = "keep printing new lines of this file").

**Two things people get wrong:**
- A sidecar is written as an **initContainer** that has `restartPolicy: Always`. That one line is what makes it run forever instead of running once and quitting.
- Containers in a pod DON'T share files by default. The main container writes the log into a shared **volume** — your sidecar must mount **the same volume**, or it will be staring at an empty folder.

**Step by step:**

1. Open the deployment for editing:
```bash
kubectl edit deployment wordpress
```

2. First, LOOK at the main container's `volumeMounts:` — note the volume **name** it mounts at `/var/log` (e.g. `log-volume`). You'll reuse that exact name.

3. In the pod spec (same indent level as `containers:`), add:
```yaml
      initContainers:
      - name: sidecar
        image: busybox:stable
        restartPolicy: Always            # ← THE magic line: init container that never quits = sidecar
        command: ["/bin/sh", "-c", "tail -F /var/log/wordpress.log"]
        volumeMounts:
        - name: log-volume               # ← same name as the main container's /var/log volume
          mountPath: /var/log
```
Save and quit (`Esc`, then `:wq`).

4. Verify:
```bash
kubectl get pods                          # READY should show 2/2
kubectl logs <pod-name> -c sidecar        # should stream the wordpress log
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** 12-DEEP-DIVE sidecar section, then Module 14 Q3.

---

## DRILL 4 — Split the node's resources between 3 pods 🕐 target 12 min

```bash
cd Question-4-Resource-Allocation && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question
# You are managing a WordPress application running in a Kubernetes cluster
# Your task is to adjust the Pod resource requests and limits to ensure stable operation

# Tasks
# 1. Scale down the wordpress deployment to 0 replicas
# 2. Edit the deployment and divide the node resource evenly across all 3 pods
# 3. Assign fair and equal CPU and memory to each Pod
# 4. Add sufficient overhead to avoid node instability
# Ensure both the init containers and the main containers use exactly the same resource requests and limits
# After making the changes scale the deployment back to 3 replicas

#Video link - https://youtu.be/ZqGDdETii8c

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# Concepts -> Configuration -> Resource Management for Pods and Containers
# https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/
```

**🟢 In plain English:**
The node (the machine) has a certain amount of CPU and memory. You must split it fairly into 3 slices — one per pod — while leaving a bit of headroom so the machine doesn't choke. It's just: **(what the node has − what's already used) ÷ 3, then round DOWN.**

**Step by step:**

1. Turn the app off while you operate (find the namespace first if needed: `kubectl get deploy -A | grep wordpress`):
```bash
kubectl scale deployment wordpress --replicas=0
```

2. Get the node's total usable resources ("Allocatable" = what pods are allowed to use):
```bash
kubectl get nodes                                     # note the worker node's name
kubectl describe node <node-name> | grep -A 6 "Allocatable"
```
Write the two numbers down, e.g. `cpu: 1` (= 1000m, "m" = thousandths of a CPU) and `memory: 1877Mi`.

3. See what's ALREADY being used by other stuff on the node:
```bash
kubectl describe node <node-name> | grep -A 10 "Allocated resources"
```
e.g. already requested: `350m` CPU, `290Mi` memory.

4. Do the math (with the example numbers):
```
CPU:    (1000m − 350m) ÷ 3 = 216m per pod   → round DOWN to 200m (nice round number = safe headroom)
Memory: (1877Mi − 290Mi) ÷ 3 = 529Mi        → round DOWN to 500Mi
```
Rounding down IS the "overhead to avoid instability" the question asks for.

5. Put those numbers into the deployment:
```bash
kubectl edit deployment wordpress
```
Find EVERY container (under `containers:` AND under `initContainers:` if present) and give them ALL the exact same block:
```yaml
        resources:
          requests:
            cpu: 200m
            memory: 500Mi
          limits:
            cpu: 200m
            memory: 500Mi
```
Save and quit.

6. Turn the app back on and confirm all 3 pods run:
```bash
kubectl scale deployment wordpress --replicas=3
kubectl get pods -w        # all 3 must reach Running. If one stays "Pending" = your slices
                           # were too big → edit again with smaller numbers.
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q4 walks the same math slower.

---

## DRILL 5 — Autoscaler (HPA) with a 30s cool-down 🕐 target 8 min

```bash
cd Question-5-HPA && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question HPA
# Create a new HorizontalPodAutoScaler(HPA) named apache-server in the autoscale namespace

# Task
# 1. The HPA must target the existing deployment called apache-deployment in the autoscale namespace
# 2. Set the HPA to target for 50% CPU usage per Pod
# 3. Configure the HPA to have a minimum of 1 pod and a maximum of 4 pods
# 4. Set the downscale stabilization window to 30 seconds

# Video Link - https://youtu.be/YGkARVFKtmM

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# (hpa) Tasks -> Run Application -> HorizontalPodAutoscaling Walkthrough
# https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale-walkthrough/
# (downscale) Concepts -> Workloads -> Horizontal Pod Autoscaling
# https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/
```

**🟢 In plain English:**
An **HPA** watches your app's CPU. Too busy → adds pods. Idle → removes pods. You configure: aim for 50% CPU, never fewer than 1 pod, never more than 4. The "downscale stabilization window" = **how long the HPA waits before removing pods** (so it doesn't panic-remove during a short quiet moment). Default is 5 minutes; the question wants 30 seconds.

**Step by step:**

1. Create the HPA with one command (this covers tasks 1–3):
```bash
kubectl autoscale deployment apache-deployment -n autoscale --name=apache-server --min=1 --max=4 --cpu-percent=50
```

2. The 30-second wait has NO command flag — you must edit the HPA and add it by hand:
```bash
kubectl edit hpa apache-server -n autoscale
```
Inside `spec:` (same indent level as `minReplicas:`), add this block:
```yaml
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30
```
Save and quit. (Plain reading: "behavior when scaling down: wait 30 seconds before acting.")

3. Confirm the field is really there:
```bash
kubectl get hpa apache-server -n autoscale -o yaml | grep -B 2 stabilization
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q5.

---

## DRILL 6 — List CRDs + read a field's docs 🕐 target 5 min

```bash
cd Question-6-CRDs && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question CRDs

#Task
# 1. Create a list of all cert-manager [CRDs] and save it to /root/resources.yaml
# 2. Using kubectl extract the documentation for the subject specification field of the Certifciate
# Custom Resource and save it to /root/subject.yaml
# You may use any output format that kubectl supports

# Video Link - https://youtu.be/SA1DzLQaDJs
```

**🟢 In plain English:**
Two tiny tasks. (1) List the custom resource types that cert-manager added, save the list to a file. (2) Kubernetes has a built-in dictionary command — `kubectl explain` — that prints what any field means. Use it on the `Certificate` resource's `spec.subject` field and save the output.

**Step by step:**

1. Task 1 — list CRDs, keep only the cert-manager ones, save:
```bash
kubectl get crd | grep cert-manager > /root/resources.yaml
```
(`|` = feed the output into the next command · `grep cert-manager` = keep matching lines only · `>` = save to file.)

2. Task 2 — the dictionary command:
```bash
kubectl explain certificate.spec.subject > /root/subject.yaml
```

3. Look at both files to be sure they're not empty:
```bash
cat /root/resources.yaml
cat /root/subject.yaml     # should show field DESCRIPTIONS (text), not data
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q6.

---

## DRILL 7 — PriorityClass: "one less than the highest" 🕐 target 8 min

```bash
cd Question-7-PriorityClass && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question
# You're working in a kubernetes cluster with an existing deployment named busybox-logger running
# in the priority namespace.
# The cluster already has at least one user defined Priority Class

# Tasks:
# 1. Create a new Priority Class named high-priority for user workloads. The value of this class should
# be exactly one less than the highest existing user-defined priority class
# 2. Patch the existing deployment busybox-logger in the priority namespace to use the newly created
# high-priority class

# Video Link - https://youtu.be/CZzxGyF6OHc

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# (yaml) Reference -> Command line tool (kubectl) -> kubectl reference -> kubectle create -> kubectl create priorityClass
# https://kubernetes.io/docs/reference/kubectl/generated/kubectl_create/kubectl_create_priorityclass/
# (patch by A-Elfiiky) Tasks -> Manage Kubernetes Objects -> Update API Objects in place using Kubectl patch
# https://kubernetes.io/docs/tasks/manage-kubernetes-objects/update-api-object-kubectl-patch/
```

**🟢 In plain English:**
A **PriorityClass** = a VIP level for pods (higher number = more important; low-priority pods get kicked out first when the node is full). Task: find the highest VIP level a *human* created, make a new one worth exactly 1 less, and give it to an existing deployment.

**⚠️ The trap:** Kubernetes ships with two built-in classes worth ~2 BILLION (`system-cluster-critical`, `system-node-critical`). Those are the SYSTEM's, not "user-defined" — **ignore them.** Look at the remaining classes only.

**Step by step:**

1. List the classes:
```bash
kubectl get priorityclass
```
Ignore the two 2-billion system ones. Find the highest number among the rest — say it's `1000`. Your new value = `999`.

2. Create yours (one command, no YAML needed):
```bash
kubectl create priorityclass high-priority --value=999 --description="user high priority"
```

3. Give it to the deployment using `patch` (the question says patch, so don't use edit):
```bash
kubectl patch deployment busybox-logger -n priority -p '{"spec":{"template":{"spec":{"priorityClassName":"high-priority"}}}}'
```
(Why this shape? The setting belongs to the PODS, and the pods' blueprint lives at `spec.template.spec` inside a deployment. The patch mirrors that path.)

4. Confirm the new pods carry it:
```bash
kubectl get pods -n priority                                   # new pods appeared (rollout)
kubectl describe pod <new-pod-name> -n priority | grep -i priority
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q7.

---

## DRILL 8 — Install a CNI (pick the right one!) 🕐 target 10 min

```bash
cd Question-8-CNI-Network-Policy && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question
# Install and configure a CNI of your choice tht meets the specified requirements,
# Choose one of the following:

# Flannel (v0.26.1) using the manifest kube-flannel.yml
# (https://github.com/flannel-io/flannel/releases/download/v0.26.1/kube-flannel.yml)

# or

# Calico (v3.28.2) using the manifest tigera-operator.yaml
# (https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/tigera-operator.yaml)

# The CNI you choose must
# 1. Let pods communicate with each other
# 2. Support network policy enforcement
# 3. Install from manifest

#Video Link - https://youtu.be/Uc04Ui4x3EM
```

**🟢 In plain English:**
A **CNI** = the networking plugin that gives pods their IP addresses. The question LOOKS like "pick whichever you like" — it's not. Requirement 2 says it must enforce **NetworkPolicies** (pod firewalls). **Flannel CANNOT do that. Calico can.** So the real question is just: "do you know Flannel doesn't support NetworkPolicy?" → **Install Calico.**

**Step by step:**

1. Install Calico from the given manifest:
```bash
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.28.2/manifests/tigera-operator.yaml
```
(If it errors about size, use `kubectl create -f <same-url>` instead — this manifest is huge and `apply` sometimes chokes on it.)

2. Watch it start up (takes 1–2 minutes):
```bash
kubectl get pods -n tigera-operator      # operator pod → Running
kubectl get nodes                        # nodes should become "Ready"
kubectl get pods -n kube-system | grep coredns    # coredns → Running
```

3. Prove pods can talk (requirement 1):
```bash
kubectl run web --image=nginx
kubectl run tester --image=busybox -- sleep 3600
kubectl get pod web -o wide              # note web's IP
kubectl exec tester -- wget -qO- --timeout=2 <web-pod-IP>    # should print HTML
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q8.

---

## DRILL 9 — cri-dockerd + kernel settings 🕐 target 10 min

```bash
cd Question-9-Cri-Dockerd && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question: Cri-Dockerd

# Task:
# Set up cri-dockerd
# Install the debian package ~/cri-dockerd.deb using dpkg
# Enable and start the cri-docker service
# Configure these parameters:
# 1. Set net.bridge.bridge-nf-call-iptables to 1
# 2. Set net.ipv6.conf.all.forwarding to 1
# 3. Set net.ipv4.ip_forward to 1
# 4. Set net.netfilter.nf_conntrack_max to 131072

# Video Link - https://youtu.be/ybzo1vXiqjU
```

**🟢 In plain English:**
Pure Linux admin, no Kubernetes: (a) install a software package from a `.deb` file, (b) turn its background service on — both NOW and automatically at every boot, (c) set 4 kernel network switches in a way that **survives a reboot** (that's the trap — the quick way of setting them is wiped on reboot).

**Step by step:**

1. Install the package (`dpkg -i` = "install this .deb file"):
```bash
sudo dpkg -i ~/cri-dockerd.deb
```

2. Turn the service on, now AND at every boot, in one command (`--now` = also start it immediately):
```bash
sudo systemctl enable --now cri-docker.service
sudo systemctl status cri-docker.service    # must say "active (running)" AND "enabled". q to quit.
```

3. Kernel switches — write them into a config file (files under `/etc/sysctl.d/` are re-applied at every boot; that's why we use a file, not just a command):
```bash
sudo tee /etc/sysctl.d/99-cka.conf <<EOF
net.bridge.bridge-nf-call-iptables = 1
net.ipv6.conf.all.forwarding = 1
net.ipv4.ip_forward = 1
net.netfilter.nf_conntrack_max = 131072
EOF
```
(`tee` writes the lines between `<<EOF ... EOF` into the file.)

4. Apply the file right now without rebooting (`--system` = load ALL sysctl config files):
```bash
sudo sysctl --system
```

5. Spot-check one value:
```bash
sysctl net.ipv4.ip_forward     # must print: net.ipv4.ip_forward = 1
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q9.

---

## DRILL 10 — Taints & tolerations 🕐 target 6 min

```bash
cd Question-10-Taints-Tolerations && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question: Taints & Tolerances

# Tasks:
# 1. Add a taint to node01 so tht no normal pods can be scheduled in this node. key=PERMISSION, value=granted, Type=NoSchedule
# 2. Schedule a Pod on node01 adding the correct toleration to the spec so it can be deployed

# Video Link - https://youtu.be/oy6Mdqt1-jk

#Documentation Reference
# Tip: Navigate the documentation manually to build familiarity with its structure
# Concepts -> Scheduling, Preemption and Eviction -> Taints and Tolerations
# https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/
```

**🟢 In plain English:**
A **taint** = a "keep out" sign on a node. A **toleration** = a permission slip a pod carries that lets it ignore that sign. Task: put the sign on node01, then create a pod carrying the matching slip.

**Important idea:** the slip only lets the pod ENTER node01 — it doesn't FORCE it there (the pod could still land on another node). Adding `nodeName: node01` to the pod forces it.

**Step by step:**

1. Put the keep-out sign on node01 (format is `key=value:effect`):
```bash
kubectl taint node node01 PERMISSION=granted:NoSchedule
kubectl describe node node01 | grep -i taint     # confirm it's there
```

2. Create the pod with the matching permission slip:
```bash
vi pod.yaml
```
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: mypod
spec:
  nodeName: node01              # ← forces the pod onto node01 (see note above)
  containers:
  - name: nginx
    image: nginx
  tolerations:                  # ← the permission slip; must match the taint exactly
  - key: "PERMISSION"
    operator: "Equal"
    value: "granted"
    effect: "NoSchedule"
```
```bash
kubectl apply -f pod.yaml
```

3. Confirm it landed on node01:
```bash
kubectl get pod mypod -o wide     # NODE column must say node01
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 3 Drill 3.

---

## DRILL 11 — Convert an Ingress to Gateway API 🕐 target 15 min

```bash
cd Question-11-Gateway-API && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question
# You have an existing web application deployed in a Kubernetes cluster using an Ingress resource named web.
# You must migrate the existing Ingress configuration to the new Kubernetes Gateway API, maintaining the
# existing HTTPS access configuration

# Tasks
# 1. Create a Gateway Resource named web-gateway with hostname gateway.web.k8s.local that maintains the
# exisiting TLS and listener configuration from the existing Ingress resource named web
# 2. Create a HTTPRoute resource named web-route with hostname gateway.web.k8s.local that maintains the
# existing routing rules from the current Ingress resource named web.
# Note: A GatewayClass named nginx-class is already installed in the cluster

#Video link - https://youtu.be/G9zispvOCHE
```

**🟢 In plain English:**
**Ingress** is the OLD way to route web traffic into the cluster; **Gateway API** is the NEW way, split into two objects: a **Gateway** (the front door: which port, which hostname, which TLS certificate) and an **HTTPRoute** (the signposts: "requests for /path go to service X"). Task: read the old Ingress and rewrite the same information into these two new objects. It's a translation job — nothing more.

**Step by step:**

1. Read the old Ingress and write down 4 facts:
```bash
kubectl get ingress web -o yaml
```
Note: ① the TLS secret name (under `tls.secretName`) ② the hostname ③ the path(s) ④ the backend service name + port.

2. Create the Gateway (the front door):
```bash
vi gateway.yaml
```
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web-gateway
spec:
  gatewayClassName: nginx-class          # ← given in the question
  listeners:
  - name: https
    hostname: gateway.web.k8s.local
    port: 443
    protocol: HTTPS
    tls:
      certificateRefs:
      - name: <TLS-secret-name-from-step-1>    # ← fact ①
```
```bash
kubectl apply -f gateway.yaml
```
(Note: in Ingress the certificate goes in `spec.tls`; in a Gateway it goes INSIDE the listener, under `tls.certificateRefs`.)

3. Create the HTTPRoute (the signposts):
```bash
vi route.yaml
```
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: web-route
spec:
  parentRefs:
  - name: web-gateway                    # ← attaches this route to your gateway
  hostnames:
  - gateway.web.k8s.local
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /                          # ← fact ③ (copy the Ingress path)
    backendRefs:
    - name: <service-name-from-step-1>    # ← fact ④
      port: <port-from-step-1>
```
```bash
kubectl apply -f route.yaml
```

4. Confirm both exist and the Gateway is accepted:
```bash
kubectl get gateway,httproute
kubectl describe gateway web-gateway     # conditions should show Accepted/Programmed = True
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q11 has an Ingress↔Gateway translation table.

---

## DRILL 12 — Service + Ingress + /etc/hosts 🕐 target 10 min

```bash
cd Question-12-Ingress && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question Ingress

# Task
# 1. Expose the existing deployment with a service called echo-service
# using Service Port 8080 type=NodePort
# 2. Create a new ingress resource named echo in the echo-sound namespace for http://example.org/echo
# 3. The availability of the Service echo-service can be checked using the following command
curl NODEIP:NODEPORT/echo

# In the exam it may give you a command like curl -o /dev/null -s -w "%{http_code}\n" http://example.org/echo
# This requires an ingress controller, to get this to work ensure your /etc/hosts file has an entry for your NodeIP
# pointing to example.org

# Video Link - https://youtu.be/sy9zABvDedQ
```

**🟢 In plain English:**
Three small jobs: (1) put a **Service** in front of the app (a stable address for the pods), (2) put an **Ingress** in front of the service (routes the URL `example.org/echo` to it), (3) teach your machine that "example.org" means your node's IP by adding one line to `/etc/hosts` (the file your computer checks BEFORE asking the internet's DNS).

**Step by step:**

1. Find the deployment's name, then expose it as a Service:
```bash
kubectl get deploy -n echo-sound       # note the deployment name
kubectl expose deployment <deploy-name> -n echo-sound --name=echo-service --port=8080 --type=NodePort
```

2. Create the Ingress with one command (`--rule` format is `host/path=service:port`):
```bash
kubectl create ingress echo -n echo-sound --rule="example.org/echo=echo-service:8080"
```

3. Point example.org at your node. Get the node IP, then append one line to /etc/hosts:
```bash
kubectl get nodes -o wide              # note the INTERNAL-IP
echo "<NodeIP> example.org" >> /etc/hosts     # >> means append, not overwrite!
```

4. Test both routes the question mentions:
```bash
kubectl get svc echo-service -n echo-sound    # note the NodePort (the 3xxxx number)
curl <NodeIP>:<NodePort>/echo                 # tests the Service directly
curl http://example.org/echo                  # tests the Ingress path
```
(If the second curl fails but the first works: the Service is fine, the problem is in the Ingress or /etc/hosts line.)

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 4 Drill 6.

---

## DRILL 13 — Choose the least-permissive NetworkPolicy 🕐 target 10 min

```bash
cd Question-13-Network-Policy && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question:
# There are two deployments, Frontend and Backend
# Frontend is in the frontend namespace, Backend is in the backend namespace

# Task
# Look at the Network Policy YAML files in ./network-policies
# Decide which of the policies provides the functionality to allow interaction between the
# frontend and the backend deployments in the least permissive way and deploy that yaml

# Video Link - https://youtu.be/rA8mXYTU0W8
```

**🟢 In plain English:**
A **NetworkPolicy** = a firewall rule for pods. You're given several ready-made rule files. Only apply ONE — the one that lets frontend talk to backend while letting in as LITTLE else as possible. This is a **reading** exercise: you don't write YAML, you judge YAML.

**How to judge each file — 3 questions:**
1. Who does it protect? (`spec.podSelector` = which pods the rule applies to — it should select the **backend** pods, since we're controlling who may talk TO the backend.)
2. Who does it let in? (the `from:` section.) **THE BIG TRAP:**
   - `namespaceSelector` and `podSelector` in the **same list item** (one `-`) = BOTH must match = strict ✅
   - the same two as **separate list items** (two `-`) = EITHER may match = loose ❌
   Look at the dashes carefully!
3. Does it limit the port? A rule naming a specific port beats a rule allowing all ports.

**Step by step:**

1. Read every candidate:
```bash
ls ./network-policies/
cat ./network-policies/*.yaml
```

2. Score each file with the 3 questions above. The winner: selects backend pods, one combined (single-dash) `from:` entry matching the frontend namespace AND frontend pods, and names a specific port.

3. Apply ONLY the winner:
```bash
kubectl apply -f ./network-policies/<winner>.yaml
```

4. Prove it: allowed traffic works, everything else is blocked:
```bash
# from a frontend pod → backend: should WORK
kubectl exec -n frontend <frontend-pod> -- wget -qO- --timeout=2 <backend-service>.backend:80
# from a random pod → backend: should TIME OUT (blocked)
kubectl run intruder --image=busybox --restart=Never -- sleep 300
kubectl exec intruder -- wget -qO- --timeout=2 <backend-service>.backend:80
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q13.

---

## DRILL 14 — Make a StorageClass the (only) default 🕐 target 8 min

```bash
cd Question-14-Storage-Class && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question Storage Class

# Tasks
# 1. Create a new StorageClass named local-storage with the provisioner rancher.io/local-path. Set
# the VolumeBindingMode to WaitForFirstConsumer. Do not make the SC default
# 2. Patch the StorageClass to make it the default StorageClass
# 3. Ensure local-storage is the only default class
# Do not modify any existing Deployments or PersistentVolumeClaims

# Video link - https://youtu.be/di7X7OHn2fc
```

**🟢 In plain English:**
A **StorageClass** = a recipe for creating disks automatically. The "default" class is the one used when a PVC doesn't name a class. Weirdly, "default" is NOT a normal setting — it's an **annotation** (a sticky label): `storageclass.kubernetes.io/is-default-class: "true"`. Task: create a class WITHOUT the label, then add the label, then make sure no OTHER class also has the label (two defaults = broken).

**Step by step:**

1. Create the class (no default label yet — task 1 says so):
```bash
vi sc.yaml
```
```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-storage
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
```
```bash
kubectl apply -f sc.yaml
```

2. Now stick the "I am default" label on it (task 2 says patch):
```bash
kubectl patch storageclass local-storage -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
```

3. Check for OTHER defaults:
```bash
kubectl get sc     # look for "(default)" next to names — only local-storage may have it
```
If another class also says `(default)`, flip its label to false:
```bash
kubectl patch storageclass <other-class> -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
kubectl get sc     # verify: exactly ONE "(default)" remains
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q14.

---

## DRILL 15 — apiserver down: wrong etcd port 🕐 target 10 min

```bash
cd Question-15-Etcd-Fix && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question:
# After a cluster migration, the controlplane kube-apiserver is not coming up
# Before the migration, the etcd was external and in HA, after migration the kube-api server was pointing to etcd peer port 2380

# Task
# Fix it

# Video Link - https://youtu.be/IL448T6r8H4
```

**🟢 In plain English:**
The **apiserver** is Kubernetes' brain — every `kubectl` command goes through it. It stores everything in a database called **etcd**. etcd listens on TWO ports: **2379 for clients** (apiserver talks here) and **2380 for etcd-to-etcd chatter** (peers only). Someone configured the apiserver to call the WRONG port (2380). Result: apiserver can't reach its database → it dies → `kubectl` doesn't work at all. Fix = change one number in one file.

**Key fact:** the apiserver's config lives in a file: `/etc/kubernetes/manifests/kube-apiserver.yaml`. The kubelet watches this folder — save a change and it restarts the apiserver automatically.

**Step by step:**

1. kubectl is dead, so inspect containers directly with `crictl` (like `docker ps` but for Kubernetes nodes):
```bash
crictl ps -a | grep kube-apiserver       # you'll see it Exited / crashing
crictl logs <container-id> 2>&1 | tail -20    # logs will complain it can't connect to etcd
```

2. Look at the suspicious setting:
```bash
grep etcd-servers /etc/kubernetes/manifests/kube-apiserver.yaml
```
You'll see `--etcd-servers=https://...:2380` ← wrong, that's the peer port.

3. Fix it:
```bash
vi /etc/kubernetes/manifests/kube-apiserver.yaml
```
Change `2380` → `2379` on the `--etcd-servers=` line. Save and quit.

4. Wait ~30–60s while kubelet restarts the apiserver, then confirm:
```bash
watch crictl ps          # wait for kube-apiserver to show "Running", then Ctrl+C
kubectl get nodes        # works again = fixed
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 8 Drill 1 practices this exact repair pattern.

---

## DRILL 16 — NodePort Service with a named port 🕐 target 8 min

```bash
cd Question-16-NodePort && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question
# There is a deployment named nodeport-deployment in the relative namespace

# Tasks:
# 1. Configure the deployment so it can be exposed on port 80, name=http, protocol TCP
# 2. Create a new Service named nodeport-service exposing the container port 80, protocol TCP, Node Port 30080
# 3. Configure the new Service to also expose the individual pods using NodePort

# Video Link
```

**🟢 In plain English:**
Two jobs: (1) inside the deployment, declare the container's port and give it a **name** ("http"), (2) create a **NodePort Service** — a service reachable from OUTSIDE the cluster at `<NodeIP>:30080`. Because the question demands the exact node port number 30080, you must write the Service YAML by hand (`kubectl expose` can't set a specific nodePort).

**Step by step:**

1. Declare the named port inside the deployment:
```bash
kubectl edit deployment nodeport-deployment -n relative
```
Inside the container (under `image:`), add:
```yaml
        ports:
        - containerPort: 80
          name: http
          protocol: TCP
```
Save and quit.

2. Check what labels the pods carry (the Service finds pods BY LABEL):
```bash
kubectl get pods -n relative --show-labels     # e.g. app=nodeport-app
```

3. Write the Service:
```bash
vi svc.yaml
```
```yaml
apiVersion: v1
kind: Service
metadata:
  name: nodeport-service
  namespace: relative
spec:
  type: NodePort
  selector:
    app: nodeport-app          # ← the label you saw in step 2 (yours may differ!)
  ports:
  - port: 80                   # the service's own port
    targetPort: http           # ← the NAMED container port from step 1
    protocol: TCP
    nodePort: 30080            # the outside-world port on every node
```
```bash
kubectl apply -f svc.yaml
```

4. Test from outside:
```bash
kubectl get nodes -o wide      # note a node's INTERNAL-IP
curl <NodeIP>:30080            # should answer
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q16.

---

## DRILL 17 — Force TLS 1.3 via a ConfigMap 🕐 target 10 min

```bash
cd Question-17-TLS-Config && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question:
# There is an existing deployment in the nginx-static namespace. The deployment contains a ConfigMap that supports
# TLSv1.2 and TLSv1.3 as well as a Secret for TLS.

# There is a service called nginx-static in the nginx-static namespace that is currently exposing the deployment.

# Task:
# 1. Configure the ConfigMap to only support TLSv1.3
# 2. Add the IP address of the service in /etc/hosts and name it ckaquestion.k8s.local
# 3. Verify everything is working using the following commands
    curl -vk --tls-max 1.2 https://ckaquestion.k8s.local # should fail
    curl -vk --tlsv1.3 https://ckaquestion.k8s.local # should work

# Video Link
```

**🟢 In plain English:**
An nginx web server reads its settings from a **ConfigMap** (a bag of config text). Right now it accepts old TLS 1.2 connections; you must allow ONLY TLS 1.3. Edit the ConfigMap, map a hostname to the service IP in /etc/hosts, verify with curl.

**⚠️ THE TRAP that fails most people:** editing a ConfigMap does NOT update running pods. The pod loaded its config at startup and keeps the OLD copy in memory. You must **restart the pods** after editing — one command: `kubectl rollout restart`.

**Step by step:**

1. Find and edit the ConfigMap:
```bash
kubectl get configmap -n nginx-static
kubectl edit configmap <cm-name> -n nginx-static
```
Find the line `ssl_protocols TLSv1.2 TLSv1.3;` → delete `TLSv1.2` so it reads:
```
ssl_protocols TLSv1.3;
```
Save and quit.

2. **Restart the pods so they pick up the new config (the trap!):**
```bash
kubectl rollout restart deployment <deploy-name> -n nginx-static
kubectl get pods -n nginx-static      # wait for the NEW pod to be Running
```

3. Map the hostname to the service IP:
```bash
kubectl get svc nginx-static -n nginx-static      # note the CLUSTER-IP
echo "<Cluster-IP> ckaquestion.k8s.local" >> /etc/hosts
```

4. Run the question's own two tests:
```bash
curl -vk --tls-max 1.2 https://ckaquestion.k8s.local    # must FAIL (handshake error) ✅
curl -vk --tlsv1.3 https://ckaquestion.k8s.local        # must WORK ✅
```
If the 1.2 test still works → you forgot step 2 (restart).

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 6 Drill 4 practices this exact trap.

---

## DRILL 18 — kubectl patch (and ONLY patch) 🕐 target 8 min

```bash
cd Question-18-Kubectl-Patch && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question 18 – kubectl patch
#
# Context:
#   A deployment named resource-app exists in the patch-ns namespace.
#   The current resource limits are too low for the expected workload:
#     CPU limit:    200m
#     Memory limit: 256Mi
#
# Task:
#   Using ONLY kubectl patch (not kubectl edit or kubectl apply):
#   1. Update the CPU limit of the nginx container to 500m
#   2. Update the Memory limit of the nginx container to 512Mi
#
# Constraints:
#   - You must use kubectl patch to make these changes
#   - Do not change the CPU or Memory requests
#   - The deployment must remain available (2 replicas)
#
# Verification:
#   Run the following command to confirm your changes are correct:
#
#     kubectl get deployment resource-app -n patch-ns \
#       -o jsonpath='{.spec.template.spec.containers[0].resources}' | python3 -m json.tool
#
#   Expected output should show:
#     "limits": { "cpu": "500m", "memory": "512Mi" }
#     "requests": { "cpu": "100m", "memory": "128Mi" }
#
```

**🟢 In plain English:**
`kubectl patch` = change ONE piece of an object from the command line, without opening an editor. You feed it a mini-JSON containing only the part you want changed. Task: raise the container's CPU/memory **limits**, leave the **requests** untouched.

**One rule to understand:** when you patch something inside a LIST (like the `containers:` list), your mini-JSON must include the item's `"name"` so Kubernetes knows WHICH item you mean (and merges instead of wiping the list).

**Step by step:**

1. Build and run the patch. The JSON just mirrors the YAML path `spec → template → spec → containers → (the one named nginx) → resources → limits`:
```bash
kubectl patch deployment resource-app -n patch-ns -p '{"spec":{"template":{"spec":{"containers":[{"name":"nginx","resources":{"limits":{"cpu":"500m","memory":"512Mi"}}}]}}}}'
```
(We only mention `limits` — so `requests` stays exactly as it was. That satisfies the constraint.)

2. Wait for the rollout (pods get replaced with the new settings):
```bash
kubectl rollout status deployment resource-app -n patch-ns
```

3. Run the question's own verification command:
```bash
kubectl get deployment resource-app -n patch-ns -o jsonpath='{.spec.template.spec.containers[0].resources}' | python3 -m json.tool
```
Expect: limits `500m`/`512Mi`, requests still `100m`/`128Mi`.

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q18 explains the patch types in depth.

---

## DRILL 19 — Size requests to fit the node 🕐 target 10 min

```bash
cd Question-19-Resource-Allocation-v2 && bash LabSetUp.bash
```

**The question (verbatim from Questions.bash):**
```
# Question 19: WordPress Deployment — Properly Size Resource Requests

# SCENARIO:
# A WordPress deployment in namespace 'relative-fawn' has 3 replicas.

# TASK:
# Edit the WordPress deployment so that each pod's resource requests
# equally divide the node's available resources among the 3 replicas.
# Limits do not need to be changed.
```

**🟢 In plain English:**
Same math as Drill 4 — **(node's allocatable − already used) ÷ 3, round down** — but this time you only set **requests** (what a pod reserves), not limits (its ceiling). One extra rule: a request may never be BIGGER than an existing limit, or Kubernetes rejects the pod.

**Step by step:**

1. Get the node numbers (same as Drill 4 steps 2–3):
```bash
kubectl get nodes
kubectl describe node <node-name> | grep -A 6 "Allocatable"
kubectl describe node <node-name> | grep -A 10 "Allocated resources"
```
Compute per pod: `(allocatable − already-requested) ÷ 3`, round down.

2. Check the existing limits first (your requests must stay UNDER them):
```bash
kubectl get deploy wordpress -n relative-fawn -o jsonpath='{.spec.template.spec.containers[0].resources}'
```
If your computed request is bigger than a limit, lower the request to just under the limit.

3. Set only the requests with one safe command (`set resources` changes only what you name):
```bash
kubectl -n relative-fawn set resources deployment/wordpress --requests=cpu=<your-cpu>,memory=<your-memory>
```
(Example: `--requests=cpu=200m,memory=400Mi`.)

4. Confirm all 3 pods run:
```bash
kubectl rollout status deployment wordpress -n relative-fawn
kubectl get pods -n relative-fawn      # 3 × Running. A "Pending" pod = request too big → shrink it.
```

**Check:** `bash validate.bash` → PASS. `bash cleanup.bash`.
**Still stuck?** Module 14 Q4/Q19.

---

## Scorecard — track your rounds

| Drill | Round 1 (guided) | Round 2 (peek) | Round 3 (solo, timed) |
|---|---|---|---|
| 1 PV reuse | | | |
| 2 Helm | | | |
| 3 Sidecar | | | |
| 4 Resources | | | |
| 5 HPA | | | |
| 6 CRDs | | | |
| 7 PriorityClass | | | |
| 8 CNI | | | |
| 9 cri-dockerd | | | |
| 10 Taints | | | |
| 11 Gateway API | | | |
| 12 Ingress | | | |
| 13 NetPol choice | | | |
| 14 StorageClass | | | |
| 15 etcd port | | | |
| 16 NodePort | | | |
| 17 TLS CM | | | |
| 18 patch | | | |
| 19 Requests | | | |

A drill is DONE when Round 3 passes `validate.bash` within its target time. Anything else goes back in the queue.

**BACK → 00-START-HERE.md**
