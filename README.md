# golden-path-gitops
 
Everything Argo CD deploys on the platform cluster. Change this repo through a PR and the cluster follows. Nothing here is applied by hand except the root app, once.
 
## How it fits together
 
```
bootstrap/root-app.yaml      applied once by hand
        |
        |-- apps/            the platform apps: cert-manager, Traefik, monitoring
        '-- appsets/         the ApplicationSet that watches services/*
                |
                '-- services/<name>/values.yaml   one folder per service, rendered with charts/service/
```
 
## Layout
 
| Path | What it is |
|---|---|
| `bootstrap/` | `root-app.yaml`: the one thing applied by hand. It makes Argo read `apps/` and `appsets/`. |
| `apps/` | One Argo CD `Application` per platform app. Each pins its chart version. |
| `values/` | The Helm values for each platform app. Every limit has a reason written next to it. |
| `manifests/cert-manager/` | The staging `ClusterIssuer`. Applied with cert-manager. |
| `manifests/cert-manager/placeholders/` | The production issuer. **Not applied.** Argo does not read this folder. |
| `manifests/traefik/` | The wildcard `Certificate` and the default `TLSStore`. Applied with Traefik. |
| `appsets/` | The `ApplicationSet` that creates one Application per folder in `services/`. |
| `charts/service/` | The shared Helm chart every service uses (built in CHT-02). Empty until then. |
| `services/` | One folder per service, each with a `values.yaml`. Added by the front door through a PR. |
 
## Start it up
 
Do this once, after Argo CD is running on the cluster, Argo can read this repo (a read-only deploy key), and every `REPLACE_ME` below is filled in:
 
```bash
kubectl apply -n argocd -f bootstrap/root-app.yaml
```
 
From then on, Argo installs the platform apps by itself, in this order: cert-manager first, then Traefik and monitoring.
 
## How Argo CD reads this repo
 
Argo CD reads this private repo with a read-only deploy key, so every `repoURL` for this repo is an SSH address (`git@github.com:yassinsuleiman/golden-path-gitops.git`).
 
- **Public key:** added on GitHub under Settings, Deploy keys, titled `argocd-readonly`, with "Allow write access" off. Only the repo owner (`yassinsuleiman`) can add or remove it.
- **Private key:** stored in AWS SSM Parameter Store as a SecureString, `/golden-path/argocd/gitops-deploy-key` in `eu-west-2`. It is never in this repo. It was created by hand, outside Terraform, and it is kept when the platform is torn down.
- **In the cluster:** a Secret called `gitops-repo` in the `argocd` namespace. The cluster is torn down between sessions, so recreate it after every rebuild:
 
```bash
umask 077
aws ssm get-parameter --profile team-charlie --region eu-west-2 \
  --name /golden-path/argocd/gitops-deploy-key --with-decryption \
  --query Parameter.Value --output text > /tmp/argocd-key
 
kubectl -n argocd create secret generic gitops-repo \
  --from-literal=type=git \
  --from-literal=url=git@github.com:yassinsuleiman/golden-path-gitops.git \
  --from-file=sshPrivateKey=/tmp/argocd-key
kubectl -n argocd label secret gitops-repo argocd.argoproj.io/secret-type=repository
 
rm -f /tmp/argocd-key
```
 
- **Check it worked:** in the Argo CD UI, Settings, Repositories, the repo shows **Successful**.
- **To rotate the key:** make a new pair with `ssh-keygen -t ed25519 -f ~/.ssh/golden-path-gitops-argocd -N "" -C "argocd-readonly"`, ask the owner to replace the deploy key on GitHub with the new `.pub`, update the SSM parameter (`aws ssm put-parameter ... --overwrite`), then recreate the Secret.
 
## Add a service
 
Create `services/<name>/values.yaml` and merge it to `main`. Argo creates an Application and a namespace with the same name within a few minutes. Delete the folder and the service is removed.
 
The service name must be lowercase letters, numbers and hyphens, and must **not** be one of these, because it would clash with a platform app or namespace:
 
`root`, `cert-manager`, `traefik`, `monitoring`, `argocd`, `default`, `kube-system`
 
Until CHT-02 puts a chart in `charts/service/`, a new service's Application is created but shows an error. That is expected.
 
## Pinned versions
 
| App | Chart | Version | Checked |
|---|---|---|---|
| cert-manager | `https://charts.jetstack.io` / `cert-manager` | `v1.21.3` | 2026-12-12 |
| Traefik | `https://traefik.github.io/charts` / `traefik` | `42.3.0` | 2026-12-12 |
| kube-prometheus-stack | `https://prometheus-community.github.io/helm-charts` / `kube-prometheus-stack` | `96.2.0` | 2026-12-12 |
 
Never use `latest`, a range (`^`, `~`, `*`) or a branch for a chart version. To upgrade: change the number in `apps/`, open a PR, and test on `kind` first.
 
## Before the first sync
 
Every `REPLACE_ME` must be filled in. Do not put secrets here. These are names and IDs only.
 
| Placeholder | File | What goes there |
|---|---|---|
| `REPLACE_ME_TEAM_EMAIL` | `manifests/cert-manager/clusterissuer-staging.yaml` | A team mailbox Let's Encrypt can reach for expiry notices |
| `REPLACE_ME_HOSTED_ZONE_ID` | `manifests/cert-manager/clusterissuer-staging.yaml` | The Route53 hosted zone ID for our domain |
| `REPLACE_ME_DOMAIN` | `manifests/traefik/wildcard-certificate.yaml` | Our domain: `linkly.example` gives `*.linkly.example` |
| `Team`, `Environment`, `CostCentre` | `values/traefik.yaml` | The project tag values (same as the Terraform `default_tags`) |
 
Check nothing is left: `grep -rn REPLACE_ME .` should print nothing once they are filled in.
 
## What these apps need from elsewhere
 
- **GIT-03:** Argo CD read access to this repo (a read-only deploy key).
- **SEC:** the cert-manager role and Pod Identity association for Route53. Without it the issuer exists but cannot prove domain ownership, so the certificate stays `Pending`.
- **CHT-02:** the shared chart in `charts/service/`.
- **INF-05:** the domain and its hosted zone.
 
## Checks
 
```bash
# 1. No floating chart versions (prints nothing when clean)
grep -rniE 'latest|targetRevision: *["'"'"']?(\*|\^|~|HEAD)' apps values
 
# 2. Every chart is pinned (prints three chart and version pairs)
grep -rn -B1 'targetRevision: [v0-9]' apps | grep -E 'chart:|targetRevision'
 
# 3. Traefik makes exactly one load balancer (expects: 1)
helm repo add traefik https://traefik.github.io/charts && helm repo update
helm template traefik traefik/traefik --version 42.3.0 -f values/traefik.yaml \
  | grep -c 'type: LoadBalancer'
 
# 4. The issuers are valid (needs the cert-manager CRDs: run it on the kind cluster below)
kubectl apply --dry-run=client -f manifests/cert-manager/clusterissuer-staging.yaml \
  -f manifests/cert-manager/placeholders/clusterissuer-production.yaml
```
 
Check 4 only works on a cluster that already has the cert-manager CRDs. Without them `kubectl` says `no matches for kind "ClusterIssuer"`.
 
## Test on kind
 
This installs the same charts with the same values files, without Argo CD. It proves the charts and values work. It does not test the Argo files, the load balancer or DNS. Docker needs about 3 GB of free memory for the monitoring stack.
 
```bash
kind create cluster --name golden-path-test
 
# 1. cert-manager
helm install cert-manager cert-manager --repo https://charts.jetstack.io \
  --version v1.21.3 -n cert-manager --create-namespace -f values/cert-manager.yaml
kubectl -n cert-manager rollout status deploy/cert-manager-webhook --timeout=180s
 
# 2. The issuers (see check 4 above)
 
# 3. Traefik (the Service stays <pending>: kind has no load balancer)
helm install traefik traefik --repo https://traefik.github.io/charts \
  --version 42.3.0 -n traefik --create-namespace -f values/traefik.yaml
kubectl -n traefik get svc
 
# 4. Monitoring (the slowest one)
helm install monitoring kube-prometheus-stack \
  --repo https://prometheus-community.github.io/helm-charts \
  --version 96.2.0 -n monitoring --create-namespace -f values/monitoring.yaml
kubectl wait --for=condition=Ready pods --all -n monitoring --timeout=300s
 
# 5. All pods Running
kubectl get pods -A
 
# 6. No restarts from running out of memory (reason column should be empty)
kubectl -n monitoring get pod -l app.kubernetes.io/name=grafana \
  -o jsonpath='{range .items[0].status.containerStatuses[*]}{.name}{"\t"}{.restartCount}{"\t"}{.lastState.terminated.reason}{"\n"}{end}'
 
kind delete cluster --name golden-path-test
```
 
**Expected to be skipped on kind, and why:**
 
- The Traefik load balancer: kind has no cloud to create one.
- The wildcard certificate: it needs Route53, which needs our AWS account and the Pod Identity role.
- The Argo `Application` files: kind has no Argo CD in this test.
 
## Teardown
 
Deleting the root app removes every Application it created, and with them Traefik's load balancer:
 
```bash
kubectl -n argocd delete application root
```
 
Wait until the Traefik namespace is gone before destroying the cluster, then follow `docs/teardown.md` in the main `golden-path` repo.
 
## Rules
 
- No secrets in this repo, ever. Names and IDs only.
- No Terraform, state files or application source code here.
- Argo follows `main`: change it only through a PR with one review.
- Chart versions are exact. Upgrade by PR and test on `kind` first.
 