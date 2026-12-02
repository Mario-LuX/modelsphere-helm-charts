{{- define "llm-slo.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end -}}

{{/*
Cluster-scoped RBAC names. Bare "decision-gen" / "slo-api" collide when two
releases of this chart are installed (even into different namespaces). Scope
by Release.Name so each release owns its own ClusterRole/Binding. Namespaced
workloads (Service, Deployment, ServiceAccount) stay on fixed names so the
DNS contract decision-gen.<Release.Namespace>.svc remains stable.
*/}}
{{- define "llm-slo.decisionGen.clusterRoleName" -}}
{{- printf "%s-decision-gen" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "llm-slo.sloApi.clusterRoleName" -}}
{{- printf "%s-slo-api" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Render-time guards for decision-gen. Included from validate.yaml so they run
whether or not decisionGen.enabled is set.
*/}}
{{- define "llm-slo.decisionGen.validate" -}}
{{- $dg := .Values.decisionGen -}}
{{- if hasKey $dg "unstable" -}}
{{- fail "decisionGen.unstable was removed in chart 0.4.0: a second decision-gen would apply ModelFleet trafficPolicy under the same field manager and overwrite the first. Drop decisionGen.unstable from your values; for debug logs add {name: LOG_LEVEL, value: DEBUG} to decisionGen.env." -}}
{{- end -}}
{{- $modes := list "off" "dry-run" "apply" -}}
{{- if kindIs "bool" $dg.trafficPolicyMode -}}
{{- fail (printf "decisionGen.trafficPolicyMode is the boolean %v: an unquoted off/no/false in YAML parses as a boolean. Quote it: trafficPolicyMode: \"off\"" $dg.trafficPolicyMode) -}}
{{- end -}}
{{- if not (has $dg.trafficPolicyMode $modes) -}}
{{- fail (printf "decisionGen.trafficPolicyMode must be one of off, dry-run, apply (got %v)" $dg.trafficPolicyMode) -}}
{{- end -}}
{{- range $dg.env -}}
{{- if eq (toString .name) "TRAFFIC_POLICY_MODE" -}}
{{- fail "TRAFFIC_POLICY_MODE is set in decisionGen.env; set decisionGen.trafficPolicyMode instead" -}}
{{- end -}}
{{- end -}}
{{- if and $dg.enabled (eq $dg.trafficPolicyMode "apply") (gt (int $dg.replicas) 1) -}}
{{- fail (printf "decisionGen.replicas=%v with trafficPolicyMode=apply: decision-gen has no leader election, so every replica would apply trafficPolicy under the same field manager. Use replicas: 1." $dg.replicas) -}}
{{- end -}}
{{- end -}}
