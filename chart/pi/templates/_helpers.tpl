{{- define "pi.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "pi.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "pi.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
{{ include "pi.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "pi.selectorLabels" -}}
app.kubernetes.io/name: {{ include "pi.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "pi.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "pi.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "pi.llamaSecretName" -}}
{{- if .Values.llamacpp.existingSecret }}
{{- .Values.llamacpp.existingSecret }}
{{- else }}
{{- include "pi.fullname" . }}
{{- end }}
{{- end }}

{{- define "pi.llamaSecretKey" -}}
{{- if .Values.llamacpp.existingSecret }}
{{- .Values.llamacpp.existingSecretKey }}
{{- else }}
{{- "LLAMA_API_KEY" }}
{{- end }}
{{- end }}

{{- define "pi.hasLlamaSecret" -}}
{{- if or .Values.llamacpp.existingSecret .Values.llamacpp.apiKey }}true{{- end }}
{{- end }}

{{/* baseUrl ohne abschließendes / und ohne /v1 */}}
{{- define "pi.llamaBaseUrl" -}}
{{- .Values.llamacpp.baseUrl | trimSuffix "/" | trimSuffix "/v1" }}
{{- end }}
