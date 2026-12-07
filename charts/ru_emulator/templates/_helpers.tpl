{{/*
SPDX-FileCopyrightText: Copyright (C) 2021-2026 Software Radio Systems Limited
SPDX-License-Identifier: BSD-3-Clause-Open-MPI
*/}}

#
# Copyright 2021-2026 Software Radio Systems Limited
#
# By using this file, you agree to the terms and conditions set
# forth in the LICENSE file which can be found at the top level of
# the distribution.
#

{{/*
Expand the name of the chart.
*/}}
{{- define "ru-emulator.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "ru-emulator.fullname" -}}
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

{{/*
configmap.nameOverride, or empty.
*/}}
{{- define "ru-emulator.configmapOverride" -}}
{{- (.Values.configmap | default dict).nameOverride | default "" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
ConfigMap name: the override, or <fullname>-config-<8 hex of sha256(data)>, at most 63
characters; the fullname is cut, never the hash. The ConfigMap is immutable, so a change of
data renders a new name: Helm creates the new ConfigMap, the pod rolls to it, and Helm
removes the old one.
*/}}
{{- define "ru-emulator.configmapName" -}}
{{- $base := include "ru-emulator.fullname" . | trunc 47 | trimSuffix "-" }}
{{- include "ru-emulator.configmapOverride" . | default (printf "%s-config-%s" $base (include "ru-emulator.configData" . | sha256sum | trunc 8)) }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "ru-emulator.serviceAccountName" -}}
{{- include "ru-emulator.fullname" . }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "ru-emulator.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "ru-emulator.labels" -}}
helm.sh/chart: {{ include "ru-emulator.chart" . }}
{{ include "ru-emulator.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "ru-emulator.selectorLabels" -}}
app.kubernetes.io/name: {{ include "ru-emulator.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
"true" when resources.limits or resources.requests sets hugepages of the given size
("1Gi" or "2Mi"). Takes a dict with "root" (the chart context) and "size".
*/}}
{{- define "ru-emulator.hugepages" -}}
{{- $key := printf "hugepages-%s" .size -}}
{{- $resources := .root.Values.resources | default dict -}}
{{- if or (get ($resources.limits | default dict) $key) (get ($resources.requests | default dict) $key) -}}
true
{{- end -}}
{{- end -}}

{{/*
Fail unless resources.requests and resources.limits both set cpu and memory.
*/}}
{{- define "ru-emulator.requireResources" -}}
{{- $resources := .Values.resources | default dict -}}
{{- range $kind := list "requests" "limits" -}}
{{- range $name := list "cpu" "memory" -}}
{{- $_ := required (printf "resources.%s.%s is required (set cpu and memory in both resources.requests and resources.limits)" $kind $name) (get (get $resources $kind | default dict) $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Fail on persistence settings that cannot render a working log volume.
*/}}
{{- define "ru-emulator.requirePersistence" -}}
{{- $logDir := clean .Values.persistence.mountPath -}}
{{- if has $logDir (list "/tmp" "/run/ocudu") -}}
{{- fail (printf "persistence.mountPath is %q, which already holds a scratch volume; use a directory of its own, such as /var/log/ocudu" .Values.persistence.mountPath) -}}
{{- end -}}
{{- if and .Values.persistence.enabled (not (has .Values.persistence.type (list "pvc" "hostPath"))) -}}
{{- fail (printf "persistence.type is %q; it must be \"pvc\" or \"hostPath\"" (toString .Values.persistence.type)) -}}
{{- end -}}
{{- end -}}

{{/*
Fail when the emulator would write outside its volumes. With a read-only root
filesystem only /tmp, /run/ocudu and persistence.mountPath are writable, so
log.filename must lie under one of them. With persistence enabled it must lie
under persistence.mountPath, or the log misses the volume. "stdout" is allowed.
*/}}
{{- define "ru-emulator.requireWritablePaths" -}}
{{- $path := toString ((.Values.config.log | default dict).filename | default "") -}}
{{- $logDir := clean .Values.persistence.mountPath -}}
{{- if and .Values.persistence.enabled $path (ne $path "stdout") (not (hasPrefix (printf "%s/" $logDir) (clean $path))) -}}
{{- fail (printf "config: log.filename is %q, outside persistence.mountPath %s, so the log would not reach the persistent volume" $path $logDir) -}}
{{- end -}}
{{- if .Values.securityContext.readOnlyRootFilesystem -}}
{{- $dirs := list $logDir "/run/ocudu" "/tmp" -}}
{{- $writable := or (eq $path "") (eq $path "stdout") -}}
{{- range $dirs -}}
{{- if hasPrefix (printf "%s/" .) (clean $path) -}}
{{- $writable = true -}}
{{- end -}}
{{- end -}}
{{- if not $writable -}}
{{- fail (printf "config: log.filename is %q, outside the directories a read-only root filesystem leaves writable: %s" $path (join ", " $dirs)) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
Fail on network settings the emulator cannot start with. With hostNetwork the chart
requests no VF, and only the SR-IOV path replaces network_interface "auto".
*/}}
{{- define "ru-emulator.requireNetworkMode" -}}
{{- if and .Values.network.hostNetwork .Values.sriovConfig.enabled -}}
{{- fail "network.hostNetwork needs sriovConfig.enabled to be false: with host networking the chart requests no VF" -}}
{{- end -}}
{{- if not .Values.sriovConfig.enabled -}}
{{- range $i, $cell := ((.Values.config.ru_emu | default dict).cells | default list) -}}
{{- if eq (toString $cell.network_interface) "auto" -}}
{{- fail (printf "config: ru_emu.cells[%d].network_interface is \"auto\", which only SR-IOV replaces; set the interface name" $i) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}
