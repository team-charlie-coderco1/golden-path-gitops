{{/*
The workload type: "web" (the default) or "worker". Anything else stops the chart with a clear message.
*/}}
{{- define "service.workload" -}}
{{- $w := default "web" .Values.workload -}}
{{- if not (or (eq $w "web") (eq $w "worker")) -}}
{{- fail (printf "workload must be web or worker, not %q" $w) -}}
{{- end -}}
{{- $w -}}
{{- end -}}
