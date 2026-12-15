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
