{{/*
Traefik's "service" label for this release, as it appears in traefik_service_* metrics.
Expected look: <namespace>-<service name>-<port>@kubernetes   e.g. dev-orders-dev-80@kubernetes
The optional "(name-)?" also accepts <namespace>-<ingress>-<service>-<port>.
NOT yet checked on a live cluster. If the real labels look different, change only this line.
Names only hold letters, numbers and hyphens, so nothing here needs escaping.
*/}}
{{- define "service.trafficSelector" -}}
{{ .Release.Namespace }}-{{ include "service.name" . }}-({{ include "service.name" . }}-)?[a-z0-9]+@kubernetes
{{- end -}}
