# Golden Path GitOps

This repository defines everything Argo CD runs on the Linkly platform cluster. A merged pull request is the only step needed to deploy, update or remove a service.

[Request a service](https://github.com/team-charlie-coderco1/golden-path/issues/new?template=new-service.yml) · [Platform repository](https://github.com/team-charlie-coderco1/golden-path) · [Front door guide](https://github.com/team-charlie-coderco1/golden-path/blob/main/docs/front-door.md) · [Architecture decisions](https://github.com/team-charlie-coderco1/golden-path/blob/main/docs/decisions.md)

## How it works

```
AWS CodeBuild
        |
        '-- bootstrap/root-app.yaml
                |
                |-- apps/       cert-manager, Traefik, ExternalDNS, monitoring
                |
                '-- appsets/    one Application per service environment
                        |
                        '-- services/<name>/<env>/values.yaml
                                    rendered with charts/service/
```

AWS CodeBuild installs Argo CD and applies the root application. It runs inside the VPC, so it reaches the cluster through the private EKS endpoint. Argo CD then follows `main`, applies merged changes and corrects any drift in the cluster.

## Repository structure

| Path | Contents |
|---|---|
| `bootstrap/` | Root application that loads `apps/` and `appsets/` |
| `platform/argocd/` | Helm values for Argo CD |
| `apps/` | One Argo CD Application for each platform component |
| `values/` | Helm values for each platform component |
| `manifests/` | Let's Encrypt issuers, the wildcard certificate and the Traefik TLS store |
| `appsets/` | ApplicationSet that creates an Application for each service environment |
| `charts/service/` | Shared Helm chart for web services and workers |
| `services/` | Dev and prod values for each service |

## Platform components

| Component | Purpose | Chart version |
|---|---|---|
| cert-manager | Issues and renews the wildcard TLS certificate through Let's Encrypt | `v1.21.3` |
| Traefik | Routes HTTPS traffic to services through one shared load balancer | `42.3.0` |
| kube-prometheus-stack | Runs Prometheus and Grafana, with alert rules evaluated in Prometheus | `96.2.0` |
| ExternalDNS | Manages the platform DNS record in Route 53 | `1.24.0` |

Chart versions are exact, so every rebuild installs the same components.

## Services

Each service has a folder for each environment:

```
services/orders-api/dev/values.yaml
services/orders-api/prod/values.yaml
```

| | Dev | Prod |
|---|---|---|
| Argo CD Application | `orders-api-dev` | `orders-api-prod` |
| Namespace | `dev` | `prod` |
| Address | `orders-api-dev.linkly-platform.click` | `orders-api-prod.linkly-platform.click` |

### Add a service

Use the [New service form](https://github.com/team-charlie-coderco1/golden-path/issues/new?template=new-service.yml). The front door opens a pull request here with values for both environments. After the merge, Argo CD deploys the service.

A service starts on a placeholder image, so its address, certificate and dashboard can be checked before the application is deployed.

These names are reserved for the platform:

`root`, `cert-manager`, `traefik`, `monitoring`, `external-dns`, `argocd`, `default`, `kube-system`

### Service values

```yaml
team: payments
owner: payments-team
environment: dev
image:
  repository: 673664038538.dkr.ecr.eu-west-2.amazonaws.com/linkly-svc-orders-api
  tag: <commit SHA>
  digest: sha256:<image digest>
port: 8080
probes:
  liveness:
    path: /healthz
  readiness:
    path: /readyz
```

The shared chart sets CPU and memory limits, health checks and team labels. It supports two workload types:

| Workload | What it creates |
|---|---|
| `web` | Deployment, Service, Ingress, Grafana dashboard and alert rules |
| `worker` | Deployment that runs in the background without a public address |

All defaults are documented in [`charts/service/values.yaml`](charts/service/values.yaml).

### Update an image

Images are deployed by digest, so the image that was built and tested is the image that runs.

- **Dev:** the shared build workflow opens a pull request with the published digest for services that set `dev-service`.
- **Prod:** the [Promote Image](https://github.com/team-charlie-coderco1/golden-path/blob/main/docs/image-promotion.md) workflow opens a pull request with the digest tested in dev.
- **First application image:** the pull request also sets the image repository, tag and health check paths.

To roll back, restore the previous digest through a pull request.

### Remove a service

Delete the service's folder through a pull request. Argo CD removes its Kubernetes resources. AWS resources are managed separately in the [platform repository](https://github.com/team-charlie-coderco1/golden-path/tree/main/terraform/services).

## Check the cluster

```bash
kubectl get applications,applicationsets -n argocd
kubectl get pods -n dev
kubectl get pods -n prod
kubectl get ingress -A
kubectl get certificate -n traefik
```

Applications should report `Synced` and `Healthy`.

## Contributing

1. Create a branch from `main`.
2. Make the change and run the chart tests if `charts/service/` is affected:

   ```bash
   bash charts/service/test.sh
   ```

3. Open a pull request and get it reviewed.
4. After the merge, check that Argo CD reports the Application as `Synced` and `Healthy`.

Repository rules:

- Store names and IDs only. Secrets are never committed.
- Use exact chart versions, not `latest`, ranges or branches.
- Keep Terraform and application source code in their own repositories.

## Bootstrap and teardown

Both run through AWS CodeBuild, started by GitHub Actions in the platform repository. The public EKS endpoint only accepts approved addresses, so CodeBuild connects from the private subnets instead.

| Stage | What CodeBuild does |
|---|---|
| Bootstrap | Installs Argo CD, gives it read access to this repository and applies `bootstrap/root-app.yaml` |
| Teardown | Removes the applications, load balancer and volumes before Terraform destroys the cluster |

- [Platform guide](https://github.com/team-charlie-coderco1/golden-path/blob/main/docs/README.md#kubernetes-and-argo-cd-bootstrap): bootstrap, verification and manual recovery
- [Teardown runbook](https://github.com/team-charlie-coderco1/golden-path/blob/main/docs/teardown.md): teardown steps and checks
