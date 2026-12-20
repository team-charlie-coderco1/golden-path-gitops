# service chart

The one shared chart for Linkly web services. Argo CD renders it for every folder in `services/`, using that folder's `values.yaml`.

## What it creates

| Object | Notes |
|---|---|
| Deployment | liveness and readiness probes, resource requests and limits, non-root, read-only filesystem |
| Service | ClusterIP, port 80 to the container |
| ServiceAccount | named after the service, so Pod Identity (SEC-12) can link a role to it |
| Ingress | `https://<name>.<domain>` through Traefik, using the wildcard certificate |

Every object has the labels `team`, `service`, `environment`, `version` and the annotation `owner`.

## What a service must set

A service's `values.yaml` needs only this:

```yaml
team: payments
owner: team-charlie
image:
  repository: 673664038538.dkr.ecr.eu-west-2.amazonaws.com/orders
  tag: <commit SHA>
  digest: sha256:<64 hex characters from the build>
probes:
  liveness:
    path: /healthz
  readiness:
    path: /readyz
```

If one of these is missing, the chart stops and says which one.

Everything else has a default. See `values.yaml`, which explains each value.

- The service name is the release name, which Argo CD takes from the folder name.
- `image.tag` is the commit SHA and becomes the `version` label. `image.digest` is required: the image is always pulled by digest, so a movable tag can never be deployed. The tag is only the label.
- Do not put secrets in `env`.
- The container runs as user ID 65532 with a read-only root filesystem. If the image writes to disk or needs a different user, set `runAsUser` and talk to the platform team.

## Checks

Needs `helm` and Python 3 with PyYAML.

```
bash charts/service/test.sh
```

It runs `helm lint`, renders the chart, checks that a missing probe path or a missing or malformed digest fails with a clear message, checks the image is rendered as `repository@sha256:...`, and checks every object has the labels and annotation.

To try it on a kind cluster with a small public image:

```
helm install demo charts/service -f charts/service/ci/whoami-values.yaml
kubectl get pods
```

## Not here yet

- The ServiceMonitor, alerts and dashboard.
- The worker type.
- The check that `https://<name>.<domain>` works. That needs the real cluster and the domain.
