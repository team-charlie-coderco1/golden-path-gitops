{{/* The service name is the release name. */}}
{{- define "service.name" -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* The version label is the image tag (the commit SHA). */}}
{{- define "service.version" -}}
{{- required "image.tag is required (use the commit SHA of the build)" .Values.image.tag | toString | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Labels used to match pods. These never change, so they do not include the version. */}}
{{- define "service.selectorLabels" -}}
app.kubernetes.io/name: {{ include "service.name" . | quote }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end -}}

{{/* The labels every object carries. */}}
{{- define "service.labels" -}}
{{ include "service.selectorLabels" . }}
team: {{ required "team is required (the squad that owns the service)" .Values.team | quote }}
service: {{ include "service.name" . | quote }}
environment: {{ required "environment is required (for example dev)" .Values.environment | quote }}
version: {{ include "service.version" . | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
{{- end -}}

{{/* The annotation every object carries. */}}
{{- define "service.annotations" -}}
owner: {{ required "owner is required (a person or team to contact)" .Values.owner | quote }}
{{- end -}}

{{/* The image is always pulled by digest, never by a movable tag. */}}
{{- define "service.image" -}}
{{- $repo := required "image.repository is required" .Values.image.repository -}}
{{- $digest := required "image.digest is required (sha256:..., from the build). Deploy by digest, not by tag." .Values.image.digest -}}
{{- if not (regexMatch "^sha256:[a-f0-9]{64}$" $digest) -}}
{{- fail (printf "image.digest must look like sha256:<64 hex characters>, got %q" $digest) -}}
{{- end -}}
{{- printf "%s@%s" $repo $digest -}}
{{- end -}}
