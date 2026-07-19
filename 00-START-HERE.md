# 🎯 CKA Exam Prep — 12-Day Plan (4 hours/day)

## About the CKA Exam (know your enemy)

| Fact | Detail |
|---|---|
| Kubernetes version | **v1.35** (your exam cluster version) |
| Duration | **2 hours** |
| Questions | **15–20 performance-based tasks** (NO multiple choice — you type real commands in a real cluster) |
| Passing score | **66%** |
| Environment | Remote Linux terminal, 6–8 clusters you switch between |
| Allowed resources | **kubernetes.io/docs** (official docs) — that's it, but it's open during the exam! |
| Retakes | 1 free retake included |

### Exam Domains & Weights (2025 curriculum)
| Domain | Weight |
|---|---|
| Troubleshooting | **30%** ← biggest! |
| Cluster Architecture, Installation & Configuration | 25% |
| Services & Networking | 20% |
| Workloads & Scheduling | 15% |
| Storage | 10% |

---

## How this plan works

**12 days × 4 focused hours = 48 hours.** The pace is deliberately unhurried: **one module per day** (the biggest module gets TWO days), so you never rush a topic, and every day bakes in spaced repetition — the thing that actually makes commands stick.

### The daily 4-hour skeleton (every day follows this shape)

| Block | Time | What |
|---|---|---|
| 🔥 Warm-up | 0:00–0:15 | Flashcards (web app) — yesterday's categories first |
| 📖 Core | 0:15–3:00 | Today's module: read a section → IMMEDIATELY drill it in killercoda. Never read two sections back-to-back without touching a terminal. |
| 🔁 Re-drill | 3:00–3:45 | Redo 2–3 drills from a PREVIOUS day, from memory, no peeking (schedule below tells you which) |
| 🃏 Cool-down | 3:45–4:00 | Flashcards — today's new categories. Note anything you missed twice in a "weak list" text file. |

**Four non-negotiable rules:**
1. **Terminal > reading.** If your killercoda session expired, restart it. Reading YAML is not knowing YAML.
2. **The re-drill block is the secret weapon.** It feels redundant. It is the reason you'll pass.
3. **Keep a `weak-list.txt`.** Every drill you fumble, every flashcard you miss twice → one line in the file. The final days are built from this list.
4. **Didn't finish today's material? DON'T stress and DON'T skip drills to catch up.** Drills > reading, always. Carry unfinished sections into tomorrow's re-drill block, and there's a dedicated catch-up buffer on Day 10.

---

## 📅 The 12-Day Schedule

### PHASE 1 — Foundations, one topic at a time (Days 1–7)

**Day 1 — Architecture & kubectl (Module 01)**
- Core: `01-architecture-kubectl.md` + its drills. This is the foundation day — take it slow, understand WHY each component exists.
- Extra reps: the imperative generators (`kubectl run/create --dry-run=client -o yaml`) until you type them without thinking — this workflow is used EVERY later day.
- Re-drill block: repeat drills 1, 5, and any you fumbled (no previous day yet).
- Flashcards: architecture + kubectl categories.

**Day 2 — Workloads part 1 (Module 02, first half)**
- Core: `02-workloads.md` sections on **Pods, multi-container pods, init containers, resources/limits, and probes** + only those drills. Stop there — Deployments are tomorrow.
- Re-drill: M01 — recreate a pod via `--dry-run=client -o yaml`, one `kubectl config use-context`, one JSONPath query. From memory.
- Flashcards: workloads (pod cards).

**Day 3 — Workloads part 2 (Module 02, second half)**
- Core: `02-workloads.md` sections on **Deployments, ReplicaSets, rollouts/rollbacks, Jobs, CronJobs** + the remaining drills.
- Re-drill: Day 2 — build a liveness probe pod from memory; break a pod with a bad command and read `logs --previous`.
- Flashcards: workloads (full category).

**Day 4 — Scheduling (Module 03)**
- Core: all of `03-scheduling.md` + its drills. Do the taint/toleration drill and the static-pod drill TWICE — both feed directly into troubleshooting later.
- Re-drill: M02 — rollout undo a deployment, create a Job with completions, scale a deployment.
- Flashcards: scheduling.

**Day 5 — Networking (Module 04) — 20% of the exam**
- Core: all of `04-networking.md` + its drills. The NetworkPolicy drill (both-sides verification) is exam gold — do it twice.
- Re-drill: M03 — taint a node then land a tolerating pod on it; create a static pod; read a Pending event.
- Flashcards: networking.

**Day 6 — Storage (Module 05)**
- Core: all of `05-storage.md` + its drills — a full, relaxed day for PV↔PVC matchmaking, the Released-limbo drill, and StorageClass behavior.
- Re-drill: M04 — `kubectl get endpoints` debugging flow, expose a deployment as NodePort, the DNS three-names drill.
- Flashcards: storage.

**Day 7 — Config & Security (Module 06)**
- Core: all of `06-security-config.md` + its drills — ConfigMaps, Secrets, then RBAC, ServiceAccounts, SecurityContext. `kubectl auth can-i` until reflexive.
- Re-drill: M05 — PV/PVC bind from scratch, break it with a storageClassName mismatch, fix it.
- Flashcards: config + security. Then a FULL deck pass — note your score.

### PHASE 2 — The exam-weighted heavy hitters (Days 8–10)

**Day 8 — Cluster Maintenance (Module 07) — 25% domain**
- Core: all of `07-cluster-maintenance.md` + its drills.
- **Do etcd backup + restore 3 TIMES until it's muscle memory.** Do a full drain → upgrade-simulate → uncordon cycle twice.
- Re-drill: M06 — create Role+RoleBinding for a user, verify with `auth can-i`; mount a Secret as env.
- Flashcards: maintenance.

**Day 9 — Troubleshooting (Module 08) — 30% of your score**
- Core: all of `08-troubleshooting.md` + its drills. Do EVERY drill: break the kubelet yourself, break the apiserver manifest yourself, fix both blind.
- Re-drill: M07 — one more etcd backup/restore (yes, again), one drain/uncordon.
- Flashcards: troubleshooting.

**Day 10 — Deep Dive + Docs workflow + CATCH-UP buffer (Modules 12 + 13)**
- Core (1h45m): `12-DEEP-DIVE.md` — StatefulSets, HPA, CRDs, Gateway API, PDB, quotas, JSONPath + drills. Skim what feels familiar; drill what doesn't.
- Core (30m): `13-PRACTICE-LABS.md` — the docs-navigation workflow: practice FINDING each YAML skeleton on kubernetes.io/docs fast. Docs speed = points.
- **Catch-up buffer (45m): anything you didn't finish on Days 1–9, plus your `weak-list.txt` top items.** If you're fully caught up, do extra M08 drills instead.
- Re-drill: M08 — break & fix kubelet from memory, diagnose a NotReady node.
- Flashcards: your weakest categories.

### PHASE 3 — Exam simulation & polish (Days 11–12)

**Day 11 — Real-style questions (Modules 14 + 15)**
- Core (2h): `14-REPO-QUESTIONS.md` — all 19 walkthroughs. Attempt each BEFORE reading the solution.
- Core (45m): `15-REPO-DRILLS.md` — run your weakest 5–6 labs on killercoda with the validate scripts.
- Re-drill: your `weak-list.txt`, top to bottom.
- Flashcards: full deck. Target: 85%+.
- Bought the exam? **killer.sh session #1 this evening** — it's harder than the real exam; 50–60% there ≈ passing for real.

**Day 12 — MOCK EXAM + final polish (day before exam)**
- (2h) **`09-MOCK-EXAM.md` — strict 2-hour timer. No notes, no peeking, only kubernetes.io/docs.** Treat it like the real thing: use-context first, flag & skip anything >7 min.
- (1h) Grade yourself. For EVERY miss: redo that exact task once in killercoda.
- (30m) Read `11-CHEATSHEET.md` top to bottom + skim `10-EXAM-TIPS.md`.
- (15m) Final flashcard pass on missed categories. Target: 90%+.
- (15m) Exam logistics: ID, clean desk, webcam check, stable internet.
- **Then STOP. Sleep beats cramming — this is a reflexes exam, and reflexes need sleep.**
- (Optional, only if the mock went well and you have energy: killer.sh session #2.)

### Exam Morning
1. Read `11-CHEATSHEET.md` once more (20 min).
2. ONE warm-up in killercoda: create deploy → expose → break kubelet → fix (15 min).
3. Setup checklist in your head: `use-context` first on every question, `export do="--dry-run=client -o yaml"`, describe → Events.

---

## Practice Environment
Go to: **https://killercoda.com/playgrounds/scenario/kubernetes**
- Free, no signup needed (or free GitHub login)
- Gives you a real 2-node cluster (controlplane + worker) with kubectl, kubeadm, etcd — everything
- Sessions last 1 hour, just restart when it expires
- If you bought the exam: **killer.sh** gives you 2 free exam simulator sessions — use them Days 11–12!

## Files in This Course
| File | Topic | Plan day |
|---|---|---|
| 01-architecture-kubectl.md | K8s architecture + kubectl mastery | Day 1 |
| 02-workloads.md | Pods, Deployments, ReplicaSets, Jobs | Days 2–3 |
| 03-scheduling.md | Taints, tolerations, affinity, nodeSelector | Day 4 |
| 04-networking.md | Services, Ingress, Gateway API, NetworkPolicy, DNS | Day 5 |
| 05-storage.md | PV, PVC, StorageClass | Day 6 |
| 06-security-config.md | ConfigMaps, Secrets, RBAC, ServiceAccounts | Day 7 |
| 07-cluster-maintenance.md | kubeadm, upgrades, etcd backup/restore, drain | Day 8 |
| 08-troubleshooting.md | The 30% domain — debug everything | Day 9 |
| 12-DEEP-DIVE.md | 🔬 StatefulSets, HPA, CRDs, kubeadm init, Gateway API, PDB, quotas, JSONPath | Day 10 |
| 13-PRACTICE-LABS.md | Docs workflow + guided labs | Day 10 |
| 14-REPO-QUESTIONS.md | 🎯 19 real-style exam questions — full walkthroughs | Day 11 |
| 15-REPO-DRILLS.md | 🏗️ Guided drills for all 19 repo labs — self-graded via validate scripts | Day 11 |
| 09-MOCK-EXAM.md | Full practice exam with solutions | Day 12 |
| 10-EXAM-TIPS.md | Time management, tricks, muscle-memory commands | Day 12 |
| 11-CHEATSHEET.md | ⚡ Everything-at-your-fingertips exam-day reference | Day 12 + exam morning |
| Flashcards (in the web app) | 70 rapid-recall cards — drill daily, finish at 90%+ | Every day |
| yaml-templates/ | Copy-paste YAML skeletons for every resource | As needed |

**START NOW → Day 1: Open 01-architecture-kubectl.md**