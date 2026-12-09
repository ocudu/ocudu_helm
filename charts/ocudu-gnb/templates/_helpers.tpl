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
{{- define "ocudu-gnb.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "ocudu-gnb.fullname" -}}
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
"<fullname>-<suffix>" in at most 63 characters, the limit for Service names. The
fullname is cut, not the suffix, so two names with different suffixes stay distinct.
Usage: include "ocudu-gnb.suffixedName" (list . "o1")
*/}}
{{- define "ocudu-gnb.suffixedName" -}}
{{- $suffix := index . 1 -}}
{{- printf "%s-%s" (include "ocudu-gnb.fullname" (index . 0) | trunc (int (sub 62 (len $suffix))) | trimSuffix "-") $suffix -}}
{{- end }}

{{/*
The data of each ConfigMap, rendered in one place so that the body and the hash in the
name always agree.
*/}}
{{- define "ocudu-gnb.mainConfigData" -}}
{{- .Values.config | toYaml }}
{{- end }}

{{- define "ocudu-gnb.o1ConfigData" -}}
{{- .Values.o1Config | toYaml }}
{{- end }}

{{- define "ocudu-gnb.entrypointData" -}}
entrypoint-ocudu-gnb.sh: {{ tpl (.Files.Get "resources/entrypoint.sh") . | quote | default 000 }}
{{- end }}

{{/*
configmap.<key>.nameOverride, or empty. Called with (dict "root" $ "key" "main").
*/}}
{{- define "ocudu-gnb.configmapOverride" -}}
{{- dig .key "nameOverride" "" (.root.Values.configmap | default dict) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
<fullname>-<suffix>-<8 hex of sha256(data)>, at most 63 characters; the fullname is cut,
never the suffix or the hash. The ConfigMaps are immutable, so a change of data renders a
new name: Helm creates the new ConfigMap, the pod rolls to it, and Helm removes the old one.
*/}}
{{- define "ocudu-gnb.hashedConfigmapName" -}}
{{- $base := include "ocudu-gnb.fullname" .root | trunc (int (sub 53 (len .suffix))) | trimSuffix "-" }}
{{- printf "%s-%s-%s" $base .suffix (.data | sha256sum | trunc 8) }}
{{- end }}

{{/*
Main configmap for normal mode (values.config)
*/}}
{{- define "ocudu-gnb.mainConfigmapName" -}}
{{- include "ocudu-gnb.configmapOverride" (dict "root" . "key" "main") | default (include "ocudu-gnb.hashedConfigmapName" (dict "root" . "suffix" "config" "data" (include "ocudu-gnb.mainConfigData" .))) }}
{{- end }}

{{/*
O1 mode configmap (values.o1Config)
*/}}
{{- define "ocudu-gnb.o1ConfigmapName" -}}
{{- include "ocudu-gnb.configmapOverride" (dict "root" . "key" "o1") | default (include "ocudu-gnb.hashedConfigmapName" (dict "root" . "suffix" "o1-config" "data" (include "ocudu-gnb.o1ConfigData" .))) }}
{{- end }}

{{/*
O-RU provisioning profile for the o1 adapter (values.o1.ru.provision). Rendered as JSON,
which the adapter reads as YAML: toYaml leaves a MAC such as 11:22:33:44:55:66 unquoted,
and the adapter's YAML 1.1 parser reads that as a base-60 integer.
*/}}
{{- define "ocudu-gnb.ruProvisionData" -}}
ru-provision.yaml: {{ .Values.o1.ru.provision | toPrettyJson | quote }}
{{- end }}

{{/*
Checks o1.ru, the O-RU M-Plane session. Fails at render what the o1 adapter would only refuse
at start, in a restart loop.
*/}}
{{- define "ocudu-gnb.o1.ru.validate" -}}
{{- $ru := (.Values.o1).ru | default dict }}
{{- if $ru.enabled }}
{{- if not (.Values.o1).enable_ocudu_o1 }}
{{- fail "o1.ru.enabled needs o1.enable_ocudu_o1: true: the M-Plane session runs in the o1 adapter, which runs only with O1" }}
{{- end }}
{{- range $key := list "host" "username" "passwordSecret" }}
{{- if not (index $ru $key) }}
{{- fail (printf "o1.ru.%s is required when o1.ru.enabled is true" $key) }}
{{- end }}
{{- end }}
{{- if not (or (kindIs "invalid" $ru.insecure) (kindIs "bool" $ru.insecure)) }}
{{- fail "o1.ru.insecure must be a boolean: true or false, without quotes" }}
{{- end }}
{{- if not (or $ru.knownHostsSecret $ru.insecure) }}
{{- fail "o1.ru.knownHostsSecret is required when o1.ru.enabled is true, or set o1.ru.insecure: true to accept any O-RU host key (lab use only)" }}
{{- end }}
{{- if not (has $ru.role (list "sudo" "hybrid-odu")) }}
{{- fail (printf "o1.ru.role must be sudo or hybrid-odu, not %v" $ru.role) }}
{{- end }}
{{- end }}
{{- end }}

{{- define "ocudu-gnb.ruProvisionConfigmapName" -}}
{{- include "ocudu-gnb.hashedConfigmapName" (dict "root" . "suffix" "ru-provision" "data" (include "ocudu-gnb.ruProvisionData" .)) }}
{{- end }}

{{/*
Entrypoint script configmap
*/}}
{{- define "ocudu-gnb.entrypointConfigmapName" -}}
{{- include "ocudu-gnb.configmapOverride" (dict "root" . "key" "entrypoint") | default (include "ocudu-gnb.hashedConfigmapName" (dict "root" . "suffix" "entrypoint" "data" (include "ocudu-gnb.entrypointData" .))) }}
{{- end }}

{{/*
"true" when the configuration or the entrypoint ConfigMap the pod mounts is kept fixed and
mutable by a nameOverride. Only then does the pod need a checksum annotation to roll on a
change; a hashed name rolls it by itself.
*/}}
{{- define "ocudu-gnb.mutableConfigmaps" -}}
{{- $config := ternary "o1" "main" (eq (toString .Values.o1.enable_ocudu_o1) "true") }}
{{- if or (include "ocudu-gnb.configmapOverride" (dict "root" . "key" $config)) (include "ocudu-gnb.configmapOverride" (dict "root" . "key" "entrypoint")) }}true{{ end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "ocudu-gnb.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "ocudu-gnb.labels" -}}
helm.sh/chart: {{ include "ocudu-gnb.chart" . }}
{{ include "ocudu-gnb.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "ocudu-gnb.selectorLabels" -}}
app.kubernetes.io/name: {{ include "ocudu-gnb.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "ocudu-gnb.serviceAccountName" -}}
{{- include "ocudu-gnb.fullname" . }}
{{- end }}

{{/*
Create the image path for the passed in image field of gnb image
*/}}
{{- define "ocudu-gnb.image" -}}
{{- if eq (substr 0 7 (.tag | toString)) "sha256:" -}}
{{- printf "%s@%s" .repository (.tag | toString) -}}
{{- else -}}
{{- printf "%s:%s" .repository (.tag | toString) -}}
{{- end -}}
{{- end -}}

{{/*
Create the image path for the passed in image field of netconf-server image
*/}}
{{- define "ocudu-gnb.o1.netconfServer.image" -}}
{{- if eq (substr 0 7 (.tag | toString)) "sha256:" -}}
{{- printf "%s@%s" .repository (.tag | toString) -}}
{{- else -}}
{{- printf "%s:%s" .repository (.tag | toString) -}}
{{- end -}}
{{- end -}}

{{/*
Create the image path for the passed in image field of o1-adapter image
*/}}
{{- define "ocudu-gnb.o1.o1Adapter.image" -}}
{{- if eq (substr 0 7 (.tag | toString)) "sha256:" -}}
{{- printf "%s@%s" .repository (.tag | toString) -}}
{{- else -}}
{{- printf "%s:%s" .repository (.tag | toString) -}}
{{- end -}}
{{- end -}}

{{/*
Check whether N3 has an address that must be advertised to an external core.
*/}}
{{- define "useExtCore" -}}
{{- with .Values.service -}}
  {{- if and .enabled .ports (or .advertisedAddress .loadBalancerIP) -}}
    {{- $p := .ports -}}
    {{- if and (hasKey $p "n3") (index $p "n3" "enabled") -}}
      "true"
    {{- else -}}
      "false"
    {{- end -}}
  {{- else -}}
    "false"
  {{- end -}}
{{- else -}}
  "false"
{{- end -}}
{{- end -}}

{{/*
Fail unless resources.requests and resources.limits both set cpu and memory.
*/}}
{{- define "ocudu-gnb.requireResources" -}}
{{- $resources := .Values.resources | default dict -}}
{{- range $kind := list "requests" "limits" -}}
{{- range $name := list "cpu" "memory" -}}
{{- $_ := required (printf "resources.%s.%s is required (set cpu and memory in both resources.requests and resources.limits)" $kind $name) (get (get $resources $kind | default dict) $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Fail when the application would write outside its volumes. With a read-only root
filesystem only /tmp, /run/ocudu and persistence.mountPath are writable, so
every key ending in filename under log, trace and pcap must lie under one of them.
"stdout" is allowed. Skipped with O1, where the O1 adapter writes the configuration.
*/}}
{{- define "ocudu-gnb.requireWritablePaths" -}}
{{- if and .Values.securityContext.readOnlyRootFilesystem (not .Values.o1.enable_ocudu_o1) -}}
{{- $config := fromYaml (index .Values.config "gnb-config.yml" | default "") -}}
{{- $dirs := list (clean .Values.persistence.mountPath) "/run/ocudu" "/tmp" -}}
{{- $paths := dict -}}
{{- range $section := list "log" "trace" "pcap" -}}
{{- range $key, $path := (get $config $section | default dict) -}}
{{- if hasSuffix "filename" $key -}}
{{- $_ := set $paths (printf "%s.%s" $section $key) $path -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- range $key, $path := $paths -}}
{{- $path = toString ($path | default "") -}}
{{- $writable := or (eq $path "") (eq $path "stdout") -}}
{{- range $dirs -}}
{{- if hasPrefix (printf "%s/" .) (clean $path) -}}
{{- $writable = true -}}
{{- end -}}
{{- end -}}
{{- if not $writable -}}
{{- fail (printf "config: %s is %q, outside the directories a read-only root filesystem leaves writable: %s" $key $path (join ", " $dirs)) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Name of the Secret holding the NETCONF SSH user's password (key "password").
Production: o1.netconfServer.ssh.passwordSecret (operator-managed Secret).
Otherwise: the chart-created Secret named after the release.
*/}}
{{- define "ocudu-gnb.netconfSshCredentialsSecretName" -}}
{{- $ssh := .Values.o1.netconfServer.ssh | default dict -}}
{{- if $ssh.passwordSecret -}}
{{- $ssh.passwordSecret -}}
{{- else -}}
{{- printf "%s-netconf-ssh-credentials" (include "ocudu-gnb.fullname" $) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{/*
Name of the Secret holding the VES collector password (key "password").
Production: o1.ves.passwordSecret (operator-managed Secret).
Otherwise: the chart-created Secret named after the release.
*/}}
{{- define "ocudu-gnb.vesCredentialsSecretName" -}}
{{- $ves := (.Values.o1).ves | default dict -}}
{{- if $ves.passwordSecret -}}
{{- $ves.passwordSecret -}}
{{- else -}}
{{- printf "%s-ves-credentials" (include "ocudu-gnb.fullname" $) -}}
{{- end -}}
{{- end }}

{{/*
Name of the headless service that publishes this pod's outer IPsec address.
A cluster IP service cannot be used: it forwards only the ports it declares, and it
rewrites addresses, which breaks the peer address detection IKE relies on.
*/}}
{{- define "ocudu-gnb.ipsec.serviceName" -}}
{{- include "ocudu-gnb.suffixedName" (list . "ipsec") -}}
{{- end -}}

{{/*
Name of the configmap holding the IPsec configuration.
*/}}
{{- define "ocudu-gnb.ipsec.configmapName" -}}
{{- include "ocudu-gnb.hashedConfigmapName" (dict "root" . "suffix" "ipsec-config" "data" (include "ocudu-gnb.ipsec.configData" .)) -}}
{{- end -}}

{{/*
Sidecar image reference.
*/}}
{{- define "ocudu-gnb.ipsec.image" -}}
{{- include "ocudu-gnb.image" .Values.ipsec.image -}}
{{- end -}}

{{/*
Every application config document joined into one string, so it can be searched.
*/}}
{{- define "ocudu-gnb.ipsec.configBlob" -}}
{{- range $name, $doc := .Values.config }}
{{ $doc }}
{{- end }}
{{- end -}}

{{/*
Pull one section out of an application config document, by key name.

The config is an opaque string rather than a structure, so this works on text: it finds a
line whose only content is "<key>:" and returns every following line indented further than
that one. Comment lines are dropped, so a value that only appears in a comment cannot
satisfy a check.

Reading whole documents instead would be wrong in both directions. A wildcard bind address
is correct under some keys and is the plaintext bypass under the F1 ones, and an address
mentioned anywhere at all would otherwise look like a binding.

Call with: dict "blob" <string> "key" <string>
*/}}
{{- define "ocudu-gnb.ipsec.section" -}}
{{- $key := printf "%s:" .key -}}
{{- $out := list -}}
{{- $collect := false -}}
{{- $indent := 0 -}}
{{- range $line := splitList "\n" .blob -}}
  {{- $text := trim $line -}}
  {{- if and (ne $text "") (not (hasPrefix "#" $text)) -}}
    {{- $width := len (regexFind "^ *" $line) -}}
    {{- if $collect -}}
      {{- if le $width $indent -}}
        {{- $collect = false -}}
      {{- else -}}
        {{- $out = append $out $text -}}
      {{- end -}}
    {{- end -}}
    {{- if eq $text $key -}}
      {{- $collect = true -}}
      {{- $indent = $width -}}
    {{- end -}}
  {{- end -}}
{{- end -}}
{{- join "\n" $out -}}
{{- end -}}

{{/*
Refuse to render anything that would leave a protected interface unprotected.

Every one of these is a way the tunnel can end up configured but bypassed, which looks
like success and is not. A failed install is recoverable; plaintext on the wire is not.
*/}}
{{- define "ocudu-gnb.ipsec.validate" -}}
{{- if and .Values.ipsec.protectE2 (not .Values.ipsec.enabled) -}}
{{- fail "ipsec.protectE2 needs ipsec.enabled to be true: without the sidecar there is no tunnel to carry E2, and E2 would stay in clear" -}}
{{- end -}}
{{- if .Values.ipsec.enabled -}}

{{- if .Values.network.hostNetwork -}}
{{- fail "ipsec.enabled needs network.hostNetwork to be false: with host networking the pod shares the node's network namespace, so it is not a separate tunnel endpoint and its traffic cannot be told apart from the node's" -}}
{{- end -}}

{{- if (.Values.o1).enable_ocudu_o1 -}}
{{- fail "ipsec.enabled cannot be combined with o1.enable_ocudu_o1: in O1 mode the application config is written at runtime, so the chart cannot check that the application binds to the protected addresses, and the O1 interface can move it off them later" -}}
{{- end -}}

{{- if not (semverCompare ">=1.29.0-0" .Capabilities.KubeVersion.Version) -}}
{{- fail (printf "ipsec.enabled needs Kubernetes 1.29 or newer, and this cluster reports %s: the sidecar has to start before the application and stop after it, which only a sidecar init container guarantees" .Capabilities.KubeVersion.Version) -}}
{{- end -}}

{{- if and (not .Values.networkPolicy.enabled) (not .Values.ipsec.allowWithoutNetworkPolicy) -}}
{{- fail "ipsec.enabled needs networkPolicy.enabled to be true: without a policy the application can still address the peer directly and send in clear, and nothing inside the pod can stop it. Set ipsec.allowWithoutNetworkPolicy to true only where unprotected traffic is blocked some other way" -}}
{{- end -}}

{{- if not .Values.ipsec.certSecret -}}
{{- fail "ipsec.certSecret is required: it holds tls.crt, tls.key and ca.crt, and without them the peer cannot be authenticated" -}}
{{- end -}}
{{- if and .Values.ipsec.certManager.enabled (not .Values.ipsec.certManager.issuerRef.name) -}}
{{- fail "ipsec.certManager.issuerRef.name is required when ipsec.certManager.enabled is true: without an issuer the certificate is never signed and the secret is never written" -}}
{{- end -}}
{{- if not .Values.ipsec.localId -}}
{{- fail "ipsec.localId is required: it is the identity this pod presents, and it has to match the certificate in ipsec.certSecret" -}}
{{- end -}}
{{- if not .Values.ipsec.peers -}}
{{- fail "ipsec.peers is empty: there is no one to build an association with, so the sidecar would run and protect nothing" -}}
{{- end -}}
{{- range $peerName, $peer := .Values.ipsec.peers -}}
{{- if not $peer.id -}}
{{- fail (printf "ipsec.peers.%s.id is required: without it any certificate signed by the CA would be accepted, from any peer" $peerName) -}}
{{- end -}}
{{- end -}}
{{- if not (has .Values.ipsec.encapsulation (list "udp" "native")) -}}
{{- fail (printf "ipsec.encapsulation is %q, and the only values are \"udp\" and \"native\"" .Values.ipsec.encapsulation) -}}
{{- end -}}

{{- if eq (int .Values.ipsec.ike.replayWindow) 0 -}}
{{- fail "ipsec.ike.replayWindow is 0, which switches replay protection off: a captured packet could then be replayed and accepted. Give it a width instead" -}}
{{- end -}}
{{/*
A window wider than 32 needs extended sequence numbers. Without them the kernel cannot hold
a bitmap that size and ends up with a window of 1 — narrower than the 32 it would have used
had nobody asked for anything. The configuration loads either way and nothing reports it,
so this is refused at render time rather than discovered on a capture.
*/}}
{{- if gt (int .Values.ipsec.ike.replayWindow) 32 -}}
{{- $esp := .Values.ipsec.ike.espProposal -}}
{{- range $child, $conn := .Values.ipsec.connections -}}
{{- $esp = printf "%s %s" $esp (toString ($conn.espProposal | default "")) -}}
{{- end -}}
{{- if not (contains "esn" $esp) -}}
{{- fail (printf "ipsec.ike.replayWindow is %d, and a window wider than 32 needs extended sequence numbers: add esn to espProposal, or the kernel silently falls back to a window of 1" (int .Values.ipsec.ike.replayWindow)) -}}
{{- end -}}
{{- end -}}
{{- if not .Values.ipsec.connections -}}
{{- fail "ipsec.connections is empty: the sidecar would run and protect nothing" -}}
{{- end -}}

{{- $peerKeys := keys .Values.ipsec.peers | sortAlpha -}}
{{- $carried := list -}}
{{- $names := list -}}
{{- $ids := list -}}
{{- range $child, $conn := .Values.ipsec.connections -}}
  {{- $ifName := include "ocudu-gnb.ipsec.ifName" (dict "name" $child "conn" $conn) -}}
  {{- if gt (len $ifName) 15 -}}
  {{- fail (printf "ipsec.connections.%s.ifName is %q, which is longer than the 15 characters an interface name can hold" $child $ifName) -}}
  {{- end -}}
  {{- if has $ifName $names -}}
  {{- fail (printf "ipsec.connections.%s.ifName is %q, and another connection already uses that name" $child $ifName) -}}
  {{- end -}}
  {{- $names = append $names $ifName -}}
  {{- $id := int (include "ocudu-gnb.ipsec.ifId" (dict "name" $child "conn" $conn)) -}}
  {{- if eq $id 0 -}}
  {{- fail (printf "ipsec.connections.%s.ifId is 0, and interface id 0 selects no tunnel at all" $child) -}}
  {{- end -}}
  {{- if has $id $ids -}}
  {{- fail (printf "ipsec.connections.%s.ifId is %d, and another connection already uses that id, so the two would share one tunnel" $child $id) -}}
  {{- end -}}
  {{- $ids = append $ids $id -}}
  {{- if not $conn.local -}}
  {{- fail (printf "ipsec.connections.%s.local is required: it is the protected address this pod binds to" $child) -}}
  {{- end -}}
  {{- if and $conn.protocol (not (has (toString $conn.protocol) (list "sctp" "udp" "tcp"))) -}}
  {{- fail (printf "ipsec.connections.%s.protocol is %q, and the only values are \"sctp\", \"udp\" and \"tcp\". Leave it out to admit any protocol between the two protected addresses" $child $conn.protocol) -}}
  {{- end -}}
  {{- if hasKey $conn "replayWindow" -}}
  {{- fail (printf "ipsec.connections.%s.replayWindow is set, and the replay window is not a per-connection setting: the daemon takes one width for all of them. Set ipsec.ike.replayWindow instead" $child) -}}
  {{- end -}}
  {{- if not $conn.remote -}}
  {{- fail (printf "ipsec.connections.%s.remote is required: it is the peer's protected address" $child) -}}
  {{- end -}}
  {{/*
  Which association carries this interface. With one peer there is nothing to choose, so
  the key may be left out. With two there is, and guessing would silently put an interface
  on the wrong association, where the peer identity checked is not the one that owns it.
  */}}
  {{- $peerName := "" -}}
  {{- if $conn.peer -}}
    {{- $peerName = toString $conn.peer -}}
  {{- else if eq (len $peerKeys) 1 -}}
    {{- $peerName = first $peerKeys -}}
  {{- else -}}
    {{- fail (printf "ipsec.connections.%s.peer is required: there is more than one entry in ipsec.peers, so which association carries this interface cannot be guessed" $child) -}}
  {{- end -}}
  {{- if not (has $peerName $peerKeys) -}}
  {{- fail (printf "ipsec.connections.%s.peer is %q, and ipsec.peers has no entry by that name" $child $peerName) -}}
  {{- end -}}
  {{- $carried = append $carried $peerName -}}
{{- end -}}

{{/*
A peer nothing names would render an association that protects no traffic. The daemon
would establish it, the readiness probe would see an established association, and the
interface it was meant to protect would be somewhere else entirely, in clear.
*/}}
{{- range $peerName, $peer := .Values.ipsec.peers -}}
{{- if not (has $peerName $carried) -}}
{{- fail (printf "ipsec.peers.%s carries no connection: the daemon would hold an association that protects nothing, and report itself ready for it" $peerName) -}}
{{- end -}}
{{- end -}}

{{- $blob := include "ocudu-gnb.ipsec.configBlob" . -}}
{{- $protected := "" -}}
{{/*
F1-C, F1-U and E1 are in-process connectors in the monolithic gNB, with no sockets at all,
so there is nothing there to protect and nothing to check. Xn is what it puts on the wire
and can reach a peer that speaks IKE.
*/}}
{{- range $key := (list "xnap" "xnu") -}}
{{- $protected = printf "%s\n%s" $protected (include "ocudu-gnb.ipsec.section" (dict "blob" $blob "key" $key)) -}}
{{- end -}}
{{/*
E2 runs to the RIC, which is not a pod this chart controls, so it is checked only when
ipsec.protectE2 says the RIC side terminates IKEv2. Without a bind address the application
binds its default of 127.0.0.1, and E2 to the RIC never comes up.
*/}}
{{- if .Values.ipsec.protectE2 -}}
{{- $e2 := include "ocudu-gnb.ipsec.section" (dict "blob" $blob "key" "e2") -}}
{{- if not (regexMatch "(?m)^(- )?bind_addrs?:" $e2) -}}
{{- fail "ipsec.protectE2 needs e2.bind_addrs: without it the application binds 127.0.0.1 and E2 to the RIC never comes up" -}}
{{- end -}}
{{- $protected = printf "%s\n%s" $protected $e2 -}}
{{- end -}}
{{/*
Every address the protected sections name has to be one this chart knows about. A wildcard
leaves the application listening on the pod address as well, and a service name sends it
straight out of the tunnel. Both look like a working configuration and neither is protected.
*/}}
{{- $allowed := list "auto" -}}
{{- range $child, $conn := .Values.ipsec.connections -}}
{{- $allowed = append $allowed (toString $conn.local) -}}
{{- $allowed = append $allowed (toString $conn.remote) -}}
{{- end -}}
{{- $addrKeys := list "addr" "addrs" "bind_addr" "bind_addrs" "ext_addr" "ext_bind_addr" "peer_addrs" -}}
{{/*
Every one of these keys takes a list as readily as a scalar, and a list writes its values on
their own lines with no key beside them. Reading the key alone would see `bind_addrs:` with
nothing after it, then a bare `- 0.0.0.0` that looks like no address at all, and let both
through. So a line that is only a list item is measured against the key that opened the
list, and any other line closes it.
*/}}
{{- $pending := false -}}
{{- range $line := splitList "\n" $protected -}}
{{- $text := trim $line -}}
{{- $item := hasPrefix "- " $text -}}
{{- $body := trim (trimPrefix "- " $text) -}}
{{- $parts := splitn ":" 2 $body -}}
{{- $k := trim $parts._0 -}}
{{- $v := trimAll "\"'" (trim (default "" $parts._1)) -}}
{{- $addr := "" -}}
{{- if has $k $addrKeys -}}
  {{- $pending = true -}}
  {{- if ne $v "" -}}
    {{- $addr = $v -}}
    {{- $pending = false -}}
  {{- end -}}
{{- else if and $item $pending -}}
  {{- $addr = trimAll "\"'" $body -}}
{{- else -}}
  {{- $pending = false -}}
{{- end -}}
{{- if and (ne $addr "") (not (has $addr $allowed)) -}}
{{- if or (eq $addr "0.0.0.0") (eq $addr "::") -}}
{{- fail (printf "the application config still binds a protected interface to the wildcard address %s. With IPsec on, the application listens on the pod address as well as the protected one, so the tunnel can be walked around. Bind it to its address from ipsec.connections instead" $addr) -}}
{{- end -}}
{{- fail (printf "the application config points a protected interface at %q, which is not one of the addresses in ipsec.connections. Traffic to or from it would not enter the tunnel" $addr) -}}
{{- end -}}
{{- end -}}
{{- range $child, $conn := .Values.ipsec.connections -}}
{{- if not (contains $conn.local $protected) -}}
{{- fail (printf "ipsec.connections.%s.local is %s, and no protected section of the application config mentions it. The application would keep its old addresses and its traffic would not enter the tunnel" $child $conn.local) -}}
{{- end -}}
{{- end -}}

{{/*
A protected user-plane interface must not sit on the port the policy has to leave open for
the core.

The policy allows GTP-U to the core on UDP 2152 for N3, and a NetworkPolicy rule names a
port and an address range, never a peer. The peer's pod address is inside that range, so
while a protected interface uses that same port, the one rule opened for the core also
permits plaintext traffic straight to the peer, around the tunnel. The core's port is fixed
in the application and cannot move; Xn-U's is configurable, so Xn-U is what moves.

An absent bind_port is the same as 2152, because that is what the application defaults to.
A section the config does not carry at all is not checked, because that interface is not in
use.
*/}}
{{- $corePort := 2152 -}}
{{- $planes := list
      (dict "key" "xnu" "name" "Xn-U" "flag" "allowXnuOnCorePort" "allow" .Values.ipsec.allowXnuOnCorePort) -}}
{{- range $plane := $planes -}}
{{- $section := include "ocudu-gnb.ipsec.section" (dict "blob" $blob "key" $plane.key) -}}
{{- if ne (trim $section) "" -}}
{{- $port := $corePort -}}
{{- range $line := splitList "\n" $section -}}
  {{- $parts := splitn ":" 2 $line -}}
  {{- if eq (trimPrefix "- " (trim $parts._0)) "bind_port" -}}
    {{- $port = int (trimAll "\"'" (trim (default "" $parts._1))) -}}
  {{- end -}}
{{- end -}}
{{- if and (eq $port $corePort) (not $plane.allow) -}}
{{- fail (printf "the application config leaves %s on UDP %d, which is the port the policy has to open for the core. That one rule then also permits plaintext %s to the peer's pod address, around the tunnel. Set %s.bind_port to another port on both ends, or set ipsec.%s to true if there is no core to reach" $plane.name $corePort $plane.name $plane.key $plane.flag) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- end -}}
{{- end -}}

{{/*
The tunnel interface for a connection. Defaults to `ipsec-<name>`, which is what it always
was in practice, so it is only worth setting where a specific name is required.

Call with: dict "name" <string> "conn" <map>
*/}}
{{- define "ocudu-gnb.ipsec.ifName" -}}
{{- default (printf "ipsec-%s" .name) .conn.ifName -}}
{{- end -}}

{{/*
The interface id for a connection. Purely local — nothing about it is negotiated or sent —
so the two ends need not agree on it and there is nothing to coordinate. Derived from the
connection name so it is stable across renders and unique without anyone counting. The
uniqueness guard still runs, because an override can collide with a derived one.

Call with: dict "name" <string> "conn" <map>
*/}}
{{- define "ocudu-gnb.ipsec.ifId" -}}
{{- if .conn.ifId -}}
{{- .conn.ifId -}}
{{- else -}}
{{- add (mod (int (adler32sum .name)) 65535) 1 -}}
{{- end -}}
{{- end -}}

{{/*
The peer that carries a connection. With exactly one peer the key may be left out, which
keeps a single-peer deployment reading the way it always did. The validation helper
refuses to render the moment that shortcut becomes ambiguous.
*/}}
{{- define "ocudu-gnb.ipsec.peerOf" -}}
{{- if .conn.peer -}}
{{- toString .conn.peer -}}
{{- else -}}
{{- first (keys .peers | sortAlpha) -}}
{{- end -}}
{{- end -}}

{{/*
The sidecar's security context, with NET_BIND_SERVICE removed when IKE no longer binds a
privileged port. The capability is only there for that bind: the socket plugin refuses to
open a privileged port without it however permissive the runtime is, and needs nothing once
the port is not privileged.
*/}}
{{- define "ocudu-gnb.ipsec.securityContext" -}}
{{- $ctx := deepCopy .Values.ipsec.securityContext -}}
{{- if .Values.ipsec.ikeOnNatTPortOnly -}}
{{- $_ := set $ctx.capabilities "add" (without $ctx.capabilities.add "NET_BIND_SERVICE") -}}
{{- end -}}
{{- toYaml $ctx -}}
{{- end -}}
