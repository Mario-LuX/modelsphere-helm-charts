# llm-slo-decision-gen

Turns SLO requirements into replica recommendations: a `decision-gen` service
plus optional `slo-api`, and the two CRDs they read.

```bash
helm install llm-slo modelsphere/llm-slo-decision-gen -n llm-scaler --create-namespace
```

Workloads use `{{ .Release.Namespace }}` (set with `helm install -n`). Service
DNS is `http://decision-gen.<namespace>.svc:80` for
`LLMScaler.customProvider.serverAddress`.

## What this chart owns

| Resource | Notes |
|---|---|
| `decision-gen` Deployment/Service/SA | Stable recommendation endpoint |
| `slo-api` Deployment/Service/SA/Secret | HTTP API for editing SLO specs by route; on by default (`sloApi.enabled`) |
| CRDs `LLMSLORequirement`, `JobSLORequirement` | Under `inference.modelsphere.dev`; annotated `helm.sh/resource-policy: keep` |

This chart does **not** create or patch Namespace resources. Create the target
namespace yourself (or pass `--create-namespace`).

`LLMScaler` and its operator live in the separate `llmscaleoperator` chart.

### CRD keep policy

Both CRDs under `crds/` carry `helm.sh/resource-policy: keep`. Uninstalling
the release does **not** delete the CRDs or existing CRs. That is intentional
so SLO objects survive chart churn. Do not ship a second chart that also
defines these CRDs into the same cluster.

### Upgrading the CRDs

Helm installs `crds/` on first install only; `helm upgrade` never touches
them. When a chart release changes a CRD, apply it yourself before (or right
after) upgrading:

```bash
kubectl apply --server-side -f charts/llm-slo-decision-gen/crds/
```

## ModelFleet traffic policy

decision-gen's RBAC is read-only with one exception: it Server-Side Applies
`ModelFleet.spec.trafficPolicy` (field manager `decision-gen`). The
ClusterRole grants `get`, `list` and `watch` on
`modelfleets.routing.modelsphere.dev`, plus `patch` when
`trafficPolicyMode=apply`, and nothing else in that group (no `update`, no
`modelfleets/status`, no ModelRoutes). Without the ModelFleet CRD those
rules grant nothing.

`decisionGen.trafficPolicyMode` is rendered as `TRAFFIC_POLICY_MODE`:

| Value | Behaviour |
|---|---|
| `off` | No fleet reads |
| `dry-run` (default) | Computes the policy and shows it on `/fleets`; never writes |
| `apply` | Writes `trafficPolicy` on fleets that opt in |

Any other value fails the render. `apply` also requires
`decisionGen.replicas: 1`: there is no leader election, so a second replica
would write under the same field manager.

There is no `decision-gen-unstable` variant any more (removed in 0.4.0) for
the same reason; a values file that still sets `decisionGen.unstable` fails
to render. For debug logs set `decisionGen.env`:

```yaml
decisionGen:
  env:
    - name: LOG_LEVEL
      value: DEBUG
```

## ClusterRole naming

ClusterRole / ClusterRoleBinding names are release-scoped
(`{{Release.Name}}-decision-gen`, `{{Release.Name}}-slo-api`) so two installs
do not collide. Namespaced objects keep fixed names for DNS stability.

Upgrading from chart `<0.3.0` replaces the old bare `decision-gen` /
`slo-api` ClusterRole names via Helm; Service DNS is unchanged.

## Images

| Component | Default image |
|---|---|
| decision-gen | `4pdosc/llm-scaler-decision-gen:0.8.1` (matches `appVersion`) |
| slo-api | `4pdosc/llm-slo-api:0.3.0` |
