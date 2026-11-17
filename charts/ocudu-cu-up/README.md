# ocudu-cu-up

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-up%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-up-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

A Helm chart for deploying the OCUDU 5G CU-UP (Central Unit - User Plane)

## Overview

CU-UP terminates N3 (GTP-U, toward the UPF), E1AP (toward CU-CP), and F1-U (GTP-U, toward the DU). It was split out from the combined `ocudu-cu` chart.

## Installing the Chart

```bash
helm install ocudu-cu-up oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-up --version 1.4.0 -f my-values.yaml
```

The default `resources` request and limit 2 CPUs and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.

**Local installation**:
```bash
cd charts/ocudu-cu-up
helm install ocudu-cu-up ./ -f my-values.yaml
```

## Verifying Installation

```bash
# Check pod status
kubectl get pod -l app.kubernetes.io/name=ocudu-cu-up

# View logs
kubectl logs -l app.kubernetes.io/name=ocudu-cu-up -f
```

A successful start logs `E1: Connection to CU-CP completed` and
`==== CU-UP started ===`.

## Uninstalling the Chart

```bash
helm uninstall ocudu-cu-up
```

This removes all Kubernetes resources associated with the chart.

## Upgrading

```bash
helm upgrade ocudu-cu-up oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-up --version 1.4.0 -f my-values.yaml
```

The chart sets `deploymentStrategy.type: Recreate` by default — the old pod
is fully terminated before the new one starts, since this is a stateful
workload that should not run overlapping old/new pods.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `network.hostNetwork` | bool | `false` | Enable host network mode |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `n3Service.enabled` | bool | `true` | Enable N3 (GTP-U) Service |
| `n3Service.externalIPs` | list | `[]` | Addresses routed to the N3 Service by the surrounding network |
| `n3Service.advertisedAddress` | string | `""` | N3 address advertised to the core while CU-UP binds to its pod IP |
| `e1Service.enabled` | bool | `false` | Enable E1 (E1AP) Service |
| `f1uService.enabled` | bool | `true` | Enable F1-U (GTP-U) Service |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only effective when `hostNetwork: false`) |
| `ipsec.enabled` | bool | `false` | Protect F1-U and E1 with IKEv2 and tunnel-mode ESP — see [`docs/ipsec.md`](docs/ipsec.md) |
| `ipsec.peers` | map | `{{}}` | One entry per peer: `id`, plus `address` on the side that dials |
| `ipsec.connections` | map | `{{}}` | One entry per protected interface: `peer`, `protocol`, `local`, `remote` |
| `ipsec.certSecret` | string | `""` | Secret holding this pod's identity (`tls.crt`, `tls.key`, `ca.crt`) |
| `ipsec.certManager.enabled` | bool | `false` | Have cert-manager issue `certSecret` instead of bringing your own |
| `networkPolicy.egress.dnsTo` | list | cluster DNS pods | Where DNS lives; set `[]` to allow port 53 to any destination |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `metricsService.enabled` | bool | `false` | Enable the metrics/remote-control WebSocket endpoint. For Grafana and the power metric, see [Metrics with Grafana](#metrics-with-grafana-grafana-ocudu-chart) |
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs (otherwise `emptyDir`) |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath` |
| `resources` | object | 2 CPUs, 4Gi | Requests and limits; `cpu` and `memory` are required in both |
| `replicaCount` | int | `1` | Number of CU-UP replicas |
| `serviceAccount.annotations` | object | `{}` | Annotations on the CU-UP pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `ocuup` is running |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `deploymentStrategy.type` | string | `"Recreate"` | Deployment update strategy |
| `o1.enable_ocudu_o1` | bool | `false` | Enable the O1 interface (NETCONF management) |
| `o1.log_level` | string | `"INFO"` | O1 adapter log level. `DEBUG` logs the full NETCONF config and every config diff; set it only to troubleshoot |
| `o1.o1Port` | int | `830` | NETCONF SSH port — image-coupled, see note below |
| `o1.netconfServer.service.type` | string | `"NodePort"` | O1 service type: `NodePort`, `LoadBalancer`, or `ClusterIP` |
| `o1.netconfServer.tls.enabled` | bool | `false` | Enable the NETCONF-over-TLS endpoint on port 6513 |
| `o1.netconfServer.tls.certSecret` | string | `""` | Secret with the server identity (`ca.crt`, `server.crt`, `server.key`); omit for auto-generated self-signed certs |
| `o1.netconfServer.tls.clientCertSecret` | string | `""` | Secret with the adapter's client identity (`ca.crt`, `client.crt`, `client.key`); required when `certSecret` is set |
| `o1.netconfServer.ssh.username` | string | `"netconf"` | NETCONF SSH user with password authentication (RFC 9644 local user); the o1 adapter logs in as it. Required unless `o1.netconfServer.tls.enabled` is true |
| `o1.netconfServer.ssh.passwordSecret` | string | `""` | Existing Secret with key `password` holding the NETCONF user's cleartext password (production); not a crypt hash, because the o1 adapter logs in with it, and not starting with `$`, which the netconf-server image takes as a crypt hash |
| `o1.netconfServer.ssh.password` | string | `""` | Password the chart renders into its own Secret when `passwordSecret` is empty; empty = a random password, generated on install and kept on upgrade. Must not start with `$` |
| `o1.o1Adapter.fileLog.enabled` | bool | `false` | Persist the o1 adapter output to a log file |
| `o1.netconfServer.fileLog.enabled` | bool | `false` | Persist the netconf-server output to a timestamped log file |
| `o1.netconfServer.persistence.enabled` | bool | `true` | Keep the running config set over NETCONF across pod restarts in a PersistentVolumeClaim; every helm upgrade starts from `o1Config` again |
| `o1.netconfServer.persistence.storageClassName` | string | `""` | StorageClass of the claim; empty uses the cluster default |
| `o1.netconfServer.persistence.size` | string | `"10Mi"` | Size of the claim |
| `o1.netconfServer.persistence.existingClaim` | string | `""` | Existing PersistentVolumeClaim to use instead of creating one |
| `config.cu-up-config.yml` | string | See `values.yaml` | CU-UP application configuration file |
| `o1Config.o1-config.xml` | string | See `values-o1.yaml` | ManagedElement template served by the netconf-server (replaces `config` in O1 mode) |

The `o1.*` and `o1Config` keys are absent from `values.yaml` — O1 is off unless
they are supplied. The defaults listed above are the ones shipped in
[`values-o1.yaml`](values-o1.yaml).

### Complete Parameter List

For the full list of available parameters, see [`values.yaml`](values.yaml), or
[`values-o1.yaml`](values-o1.yaml) for the O1-enabled variant.

## Common Configuration Examples

### CNI + ClusterIP with E1/F1-U enabled

```yaml
network:
  hostNetwork: false

e1Service:
  enabled: true
f1uService:
  enabled: true

config:
  cu-up-config.yml: |-
    cu_up:
      e1ap:
        gateways:
          - addrs: ocudu-cu-cp-e1
            bind_addrs: 0.0.0.0
      ngu:
        socket:
          - bind_addr: 0.0.0.0
      f1u:
        socket:
          - bind_addr: 0.0.0.0
```

### hostPath persistence with log rotation

```yaml
persistence:
  enabled: true
  type: hostPath
  hostPath:
    path: "/mnt/debugging-logs"
    type: DirectoryOrCreate
  preserveOldLogs: true
```

The target directory must exist and be owned by uid 1000 on the node before
deploying — `fsGroup` does not apply to hostPath volumes.

A hostPath volume ties the pod to whichever node holds that directory, so it can
only ever be rescheduled there. Treat this as a local-debugging configuration,
not a production one. Logs default to an `emptyDir` for that reason.

### Metrics with Grafana (`grafana-ocudu` chart)

The CU-UP sends its metrics to the `grafana-ocudu` chart like the gNB does. Enable
`metricsService`, JSON metrics and the remote control server, and add `PERFMON` for the
power metric:

```yaml
metricsService:
  enabled: true
securityContext:
  capabilities:
    add: [SYS_NICE, PERFMON]   # list replaces the default: keep SYS_NICE
config:
  cu-up-config.yml: |-
    # ...rest of the config...
    metrics:
      enable_json: true
      layers:
        enable_app_usage: true   # CPU, memory, power and buffer pool
    remote_control:
      enabled: true
      bind_addr: 0.0.0.0
      port: 8001
```

Add an entry to the `grafana-ocudu` chart's `gnbs[]` list with `wsUrl` pointing at this
chart's `-metrics` Service on port 8001. Without `PERFMON` the power panels show 0 W.

## IPsec

F1-U and E1 can be carried over IKEv2 with tunnel-mode ESP, by a strongSwan sidecar that runs in
this pod. Off by default, and nothing renders until `ipsec.enabled` is set.

The pod becomes its own IPsec endpoint: one daemon, one IKE association per peer, and one
child association per protected interface, each on its own tunnel interface and protected
address. Every pod has its own network namespace, so two pods on the same node are still
two endpoints and the traffic between them is still encrypted.

A protected interface is four keys — the peer that carries it, the protocol it speaks, and
the two protected addresses:

```yaml
ipsec:
  enabled: true
  certManager:
    enabled: true
    issuerRef:
      name: <your issuer>
  localId: cu-up
  peers:
    cucp:
      id: cu-cp
      address: <release>-ocudu-cu-cp-ipsec
    du:
      id: du
  connections:
    e1:  {peer: cucp, protocol: sctp, local: 100.64.20.2, remote: 100.64.20.1}
    f1u: {peer: du, protocol: udp, local: 100.64.30.1, remote: 100.64.30.2}
```

The interface name and interface id are derived from the connection name, so they are only
worth setting where a specific value is required.

**N3 is protected only with `ipsec.protectN3`**, against a core-side peer (UPF) that
terminates IKEv2. Without it the policy keeps its plaintext rule for the core and the chart
claims nothing about N3.

**F1-U must not use the core's GTP-U port.** The policy has to leave UDP 2152 open for the
core, and that rule names a port and an address range rather than a peer, so while F1-U
shares the port it also permits plaintext F1-U to the peer. Set `f1u.bind_port` and
`peer_port` to another port on both ends; the chart refuses to render otherwise. With
`ipsec.protectN3` the policy opens no plaintext port to the core, so F1-U may stay on 2152.

**E2 is protected only with `ipsec.protectE2`**, against a RIC-side peer that terminates
IKEv2. Without it E2 stays in the clear, and `networkPolicy.egress.ric` opens plaintext SCTP.

The application has to bind the protected addresses, and the chart refuses to render if it
does not — along with a dozen other configurations that would leave traffic unprotected.
[`docs/ipsec.md`](docs/ipsec.md) has the worked example, the requirements this places on the
cluster, and the full list of what the chart refuses.

## Security Context and Capabilities

The chart defaults are otherwise restrictive — non-root pod, read-only root
filesystem, every capability dropped except `SYS_NICE`, no service account
token, no RBAC, no hostPath, no privileged container — but two settings are
deliberately not at their most restrictive value:

```yaml
securityContext:
  allowPrivilegeEscalation: true
  capabilities:
    add: [SYS_NICE]
```

`ocuup` needs `SYS_NICE` to run its worker pool and its I/O thread at `SCHED_FIFO`
priority. Without it, `ocuup` prints `Scheduling priority of thread "..." not changed`
and runs those threads at normal priority. It uses `PERFMON` only to read the RAPL
power metric, which it reports with `metrics.layers.enable_app_usage: true`. The chart
leaves `PERFMON` out; to read the power metric, for example in Grafana (see
[Metrics with Grafana](#metrics-with-grafana-grafana-ocudu-chart)), add it back:

```yaml
securityContext:
  capabilities:
    add: [SYS_NICE, PERFMON]   # list replaces the default: keep SYS_NICE
```

The image bakes both into the binary as permitted-only *file* capabilities
(`setcap cap_sys_nice,cap_perfmon+p`). Two kernel rules apply:

- without the effective bit, `execve()` succeeds with whichever of the file's
  capabilities the container grants, and `ocuup` raises them at startup, so
  leaving one out of `capabilities.add` only disables what depends on it;
- `allowPrivilegeEscalation: false` sets `NO_NEW_PRIVS`, under which the kernel
  ignores file capabilities entirely, so the process would start without any of
  them.

Older OCUDU images also carry `IPC_LOCK` and set the effective bit
(`getcap /usr/local/bin/ocuup` shows `=ep`). They refuse to start (`EPERM`) unless
the container grants all three, so add `IPC_LOCK` back when running one.

`PERFMON` is on kubescape's insecure-capability list (C-0046), so the CNTI
`insecure_capabilities` check fails while it is granted; this is why the chart
leaves it out. The `privilege_escalation` check fails regardless,
because file capabilities need `allowPrivilegeEscalation: true`.

With the read-only root filesystem, `ocuup` writes only to `/tmp`, `/run/ocudu`
and `persistence.mountPath`, which are volumes. Point logs and pcaps at
`persistence.mountPath`.

In O1 mode ([`values-o1.yaml`](values-o1.yaml)) the pod also sets the sysctl
`net.ipv4.ip_unprivileged_port_start: "0"` under `podSecurityContext`, so the
non-root netconf-server (uid 1000) can bind `o1.o1Port` (830). It is a safe
sysctl on the kubelet's default allow-list, so no `allowedUnsafeSysctls` change
is needed. Kubernetes rejects `net.*` sysctls when `network.hostNetwork: true`,
so that combination is not supported.

The O1 sidecars carry their own `securityContext` values under
`o1.o1Adapter` / `o1.netconfServer` and are unaffected by the above.

## Surviving a Node Drain

Nothing in the chart defaults pins the pod to a node. Keep it that way if
`kubectl drain` has to work:

- leave `persistence.enabled: false`, or use a StorageClass that is not
  node-bound — both `hostPath` and a local-path style provisioner pin the pod;
- select nodes by capability label rather than `kubernetes.io/hostname`;
- `podDisruptionBudget.minAvailable: 0` (the default) permits the eviction, but
  it does not make the pod come back — rescheduling does.

## O1 / NETCONF Interface

Enable the O1 interface by setting `o1.enable_ocudu_o1: true` and using
[`values-o1.yaml`](values-o1.yaml) as a base:

```bash
helm install ocudu-cu-up ./ -f values-o1.yaml
```

In O1 mode the pod gains two sidecars — `ocudu-o1-adapter` and `netconf-server`.
The `config` ConfigMap is replaced by `o1Config` (an `o1-config.xml`
ManagedElement template with a `GNBCUUPFunction`): the adapter renders
`cu-up-config.yml` from the NETCONF running config into a shared `emptyDir`, and
the entrypoint waits for that file (up to `CONFIG_CREATE_TIMEOUT`, 30s) before
starting `ocuup`. Liveness therefore tracks the adapter's `/config-healthy`
endpoint instead of `pgrep ocuup`.

The NETCONF server always listens on SSH (`o1.o1Port`, 830 by default), exposed
by `service-o1.yaml` as a NodePort. TLS (port 6513) is optional.

### Ports are coupled to the container images

`o1.o1Port` (830), `o1.healthcheckPort` (5000) and the TLS port (6513, hardcoded
in the templates) are **not freely configurable**, despite two of them being
values. Neither sidecar is passed a port flag: the netconf-server's listen ports
and the adapter's HTTP port are built into their images, and the chart values
only tell the *other* side of each pair where to connect.

Changing `o1.o1Port` therefore moves the Service, the `containerPort` and the
adapter's `--netconf_port`, while the server keeps listening on its built-in
port. The adapter cannot connect, `/config-healthy` never returns 200, and the
pod dies on `CONFIG_CREATE_TIMEOUT` — with nothing in the logs pointing at the
port. Changing `o1.healthcheckPort` aims the liveness probe and the postStart
hook at a closed port instead.

Treat all three as fixed unless you are also changing
`o1.o1Adapter.image` / `o1.netconfServer.image` to images that listen elsewhere.
`o1.netconfServer.tls.tlsNodePort` *is* genuinely configurable — it is the
external NodePort, not the port inside the pod.

### Enabling TLS

```yaml
o1:
  enable_ocudu_o1: true
  netconfServer:
    tls:
      enabled: true
      certSecret: ""  # see below
```

The o1 adapter connects to the netconf-server over **mutual TLS**, so two
identities are involved: the server's (used on port 6513) and the adapter's
client identity (its cert CN maps to the NETCONF username via `cert-to-name`).

**Option 1 — Auto-generated self-signed certs (dev/test).** Leave both
`certSecret` and `clientCertSecret` empty. The netconf-server generates a
self-signed CA + server cert + client cert at startup into a shared `emptyDir`;
the adapter reads its client cert back from it. No secrets to manage.

**Option 2 — Operator-provided certs (production).** Provide **two** secrets, so
neither container holds the other's private key. The server secret is mounted
read-only at `/etc/netconf-tls`, the client secret at `/etc/netconf-tls-client`.

```bash
# server identity
kubectl create secret generic netconf-tls-certs -n <namespace> \
  --from-file=ca.crt=./ca.crt \
  --from-file=server.crt=./server.crt \
  --from-file=server.key=./server.key

# client identity (adapter). Its client.key is a privileged credential — restrict RBAC and rotate.
kubectl create secret generic netconf-tls-client-certs -n <namespace> \
  --from-file=ca.crt=./ca.crt \
  --from-file=client.crt=./client.crt \
  --from-file=client.key=./client.key
```

Then reference both in values:

```yaml
o1:
  netconfServer:
    tls:
      enabled: true
      certSecret: netconf-tls-certs
      clientCertSecret: netconf-tls-client-certs
```

`clientCertSecret` is required whenever `certSecret` is set — rendering fails
with a clear message otherwise. The server uses its secret as-is without
generating new certs.

### Keeping the running config

The netconf-server starts from `o1Config`, and the SMO changes its running config over NETCONF.
The server saves the running config when it stops and loads it on the next start, so the
config survives a pod restart (drain, eviction, crash) when it is kept in a PersistentVolumeClaim:

```yaml
o1:
  netconfServer:
    persistence:
      enabled: true          # on in values-o1.yaml
      storageClassName: ""   # empty = the cluster's default StorageClass
      size: 10Mi
      existingClaim: ""
```

- Every `helm upgrade` and `helm rollback` starts from `o1Config` again: the chart passes the
  release revision to the server, which drops a config saved under another revision. So every
  upgrade also restarts the pod.
- A container killed without SIGTERM (out of memory, hard eviction, node loss) cannot save:
  the next start loads the config saved before.
- A saved config that does not load stops the netconf-server; it never falls back to `o1Config`.
- The claim is deleted with the release. With `enabled: false` the config is lost with the pod.

### Persistent sidecar logs

Both sidecars can tee their output to a file under `persistence.mountPath` (the
same volume as the `ocuup` logs) while still reaching pod stdout, so
`kubectl logs` keeps working. All three containers mount the shared `ocudu-logs`
volume. The files are appended to, are not rotated, and only survive pod
restarts when `persistence.enabled` is true.

```yaml
o1:
  o1Adapter:
    fileLog:
      enabled: true
      filename: o1-adapter.log
  netconfServer:
    fileLog:
      enabled: true
      filename: netconf.log
```

The adapter timestamps its own lines, so they are copied verbatim — including
the ANSI colour codes around the log level, so read that file with `less -R`.
The netconf-server emits no timestamps, so its lines are prefixed with
`[YYYY-MM-DD HH:MM:SS]` on the way to the file.

## Support

- **Documentation**: [OCUDU Docs](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm)
- **Issues**: [GitLab Issues](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/issues)

## License

BSD-3-Clause-Open-MPI - See LICENSE file for details
