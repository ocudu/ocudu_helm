# ocudu-gnb

A Helm chart for deploying the OCUDU 5G gNB: CU and DU combined in a single pod.

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-gnb%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-gnb-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

## Overview

The gNB runs the CU-CP, CU-UP and DU in one process, so F1 and E1 are internal and need no
Services. It terminates:

- **N2** (NGAP, SCTP 38412) to the AMF and **N3** (GTP-U, UDP 2152) to the UPF
- **Xn** (Xn-C and Xn-U) to another gNB
- **E2** to the near-RT RIC
- **O1** (NETCONF) for management, when enabled
- the Open Fronthaul to the O-RU, over a DPDK datapath on an SR-IOV virtual function

It is the simplest way to deploy a gNB: start here unless you need to split the CU from the
DU. To split, see [Which chart do I need?](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/README.md#which-chart-do-i-need)
in the root README.

## Prerequisites

- Kubernetes >= 1.24.0 (1.29 or newer with [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md)) and [Helm](https://helm.sh) 3.x
- PTP synchronization on the node, for example with the [linuxptp](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/tree/main/charts/linuxptp) chart
- For the default CNI mode: an SR-IOV device plugin and VFs bound to `vfio-pci`, see [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md). Without SR-IOV, use host networking, see [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md)
- Hugepages on the node, see [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md)
- The kubelet `static` CPU manager policy and a Guaranteed pod: the chart's entrypoint refuses to start when the pod's CPU set does not match its CPU request (when the config has `hal.eal_args`), see [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#resources-and-qos)
- A namespace that enforces the Privileged Pod Security level, an image with file capabilities on `gnb`, and `device_ownership_from_security_context = true` in the node's containerd, see [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)

## Installing the Chart

```bash
# From the OCI registry
helm install <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-gnb \
  -f my-values.yaml --namespace <namespace> --create-namespace

# From a local checkout
helm install <release> charts/ocudu-gnb -f my-values.yaml --namespace <namespace>
```

The default `resources` request and limit 4 CPUs and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.
Equal requests and limits give the pod Guaranteed QoS.

The default image is `registry.gitlab.com/ocudu/ocudu/images/gnb-dpdk`, tagged
`ubuntu-24.04-<avx512|avx2|neon>-latest`, which moves to the newest nightly build. Pick the
variant your CPU supports and pin a `-<date>_<commit>` or `-<date>_<commit>-stable` tag in
production. Images are in the
[OCUDU container registry](https://gitlab.com/ocudu/ocudu/container_registry/).

## Verifying Installation

```bash
kubectl get pod -l app.kubernetes.io/name=ocudu-gnb -n <namespace>
kubectl logs -l app.kubernetes.io/name=ocudu-gnb -c ocudu-gnb -n <namespace> -f
```

A successful start logs `==== gNB started ===`. The container has a TTY, so the console
output appears in `kubectl logs` as it is written.

## Upgrading

```bash
helm upgrade <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-gnb \
  -f my-values.yaml --namespace <namespace>
```

Pass the values file used for the install. An upgrade is a short outage: the strategy is
`Recreate`, see [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#upgrades-and-the-recreate-strategy).

- ConfigMaps are immutable and named after a hash of their data, so a config change rolls the
  pod and a live `kubectl edit` is rejected. Roll back with `helm rollback`.
- If your values override `config.gnb-config.yml`, new defaults in the chart's config (for
  example in `metrics.layers`) do not reach you. Compare it with the chart's `values.yaml` and
  copy over the settings you want.
- `persistence.enabled` defaults to `false`, so logs go to an `emptyDir`. With the read-only
  root, every log, trace and pcap path in the config must be under `/tmp`, `/run/ocudu` or
  `persistence.mountPath`, or the chart does not render. With
  [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) the check
  is skipped, and a wrong path fails when `gnb` starts.

## Uninstalling the Chart

```bash
helm uninstall <release> --namespace <namespace>
```

This removes all Kubernetes resources the chart created.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `replicaCount` | int | `1` | Number of pod replicas (must be 1 for stateful gNB) |
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/gnb-dpdk"` | Container image repository |
| `image.tag` | string | `"ubuntu-24.04-avx512-latest"` | Image tag |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `initCommand` | list | `["/usr/bin/catatonit", "-g", "--"]` | Init process command used as container PID 1 |
| `runtimeClassName` | string | `""` | RuntimeClass of the pod, e.g. one from an OpenShift PerformanceProfile |
| `configmap.*.nameOverride` | string | `""` | Fixed, mutable ConfigMap name; by default ConfigMaps are immutable and named after a hash of their data |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `gnb` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| `network.hostNetwork` | bool | `false` | Enable host network mode (bypasses NetworkPolicy) |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `sriovConfig.enabled` | bool | `true` | Request an SR-IOV VF from the device plugin |
| `sriovConfig.extendedResourceName` | string | `"intel.com/intel_sriov_netdevice"` | SR-IOV resource name; the chart adds a request for one VF of it |
| `serviceAccount.annotations` | object | `{}` | Annotations on the gNB pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `gnb` is running |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `"AlwaysAllow"` | Pod eviction policy |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only works with hostNetwork: false) |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `ipsec.enabled` | bool | `false` | Protect Xn with IKEv2 and tunnel-mode ESP |
| `ipsec.protectE2` | bool | `false` | Also protect E2 to the RIC |
| `service.enabled` | bool | `false` | Enable the Service for N2/N3 interfaces |
| `service.type` | string | `"LoadBalancer"` | Service type: `LoadBalancer`, `NodePort`, or `ClusterIP` |
| `service.externalIPs` | list | `[]` | IP addresses routed to the N2/N3 Service by the surrounding network |
| `service.advertisedAddress` | string | `""` | N3 address advertised to the core; defaults to `loadBalancerIP` |
| `service.loadBalancerIP` | string | `""` | LoadBalancer IP address (optional, cluster-dependent) |
| `service.loadBalancerClass` | string | `""` | LoadBalancer class (optional, for multiple LB providers) |
| `service.externalTrafficPolicy` | string | `"Cluster"` | External traffic policy: `Cluster` or `Local` |
| `service.sessionAffinity` | string | `"None"` | Session affinity: `None` or `ClientIP` |
| `metricsService.enabled` | bool | `false` | Enable metrics service |
| `metricsService.type` | string | `"ClusterIP"` | Service type: `LoadBalancer`, `NodePort`, or `ClusterIP` |
| `metricsService.loadBalancerIP` | string | `""` | LoadBalancer IP (when type is LoadBalancer) |
| `metricsService.loadBalancerClass` | string | `""` | LoadBalancer class (optional) |
| `metricsService.externalTrafficPolicy` | string | `"Cluster"` | External traffic policy |
| `o1.enable_ocudu_o1` | bool | `false` | Enable O1 interface (NETCONF management) |
| `o1.log_level` | string | `"INFO"` | O1 adapter log level. `DEBUG` logs the full NETCONF config and every config diff; set it only to troubleshoot |
| `o1.registration` | bool | `false` | Send a PNF registration to the VES collector when the o1 adapter starts, so the SMO mounts the NETCONF server at `o1.oamIpv4Address` and `o1.oamPort`; carries the NETCONF password. See [Registering with an SMO](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md#registering-with-an-smo) |
| `o1.oamPort` | int | `o1.o1Port` | Port the PNF registration announces: where the SMO reaches the NETCONF SSH endpoint, e.g. the NodePort. Always the SSH port, also with TLS. Used only with `o1.registration`; an integer from 1 to 65535 |
| `o1.sourceName` | string | release full name | Name the SMO mounts the NETCONF server under, also the `sourceName` of the adapter's alarms; unique per SMO. Passed whenever O1 is enabled |
| `o1.netconfServer.service.type` | string | `"NodePort"` | O1 service type |
| `o1.netconfServer.service.loadBalancerIP` | string | `""` | LoadBalancer IP (when type is LoadBalancer) |
| `o1.netconfServer.service.loadBalancerClass` | string | `""` | LoadBalancer class (optional) |
| `o1.netconfServer.tls.enabled` | bool | `false` | Enable NETCONF-over-TLS endpoint on port 6513 |
| `o1.netconfServer.tls.certSecret` | string | `""` | Secret name with `ca.crt`, `server.crt`, `server.key`; omit for auto-generated self-signed certs |
| `o1.netconfServer.tls.clientCertSecret` | string | `""` | Secret with the adapter's client identity (`ca.crt`, `client.crt`, `client.key`); required when `certSecret` is set |
| `o1.netconfServer.ssh.hostKeySecret` | string | `""` | Secret with `ssh_host_{ed25519,ecdsa,rsa}_key` + `known_hosts`; omit to use the host key generated by the netconf-server and, with TLS off, start the o1 adapter with `--netconf_no_hostkey_verify` |
| `o1.netconfServer.ssh.username` | string | `"netconf"` | NETCONF SSH user with password authentication; the o1 adapter logs in as it. Required unless `o1.netconfServer.tls.enabled` is true |
| `o1.netconfServer.ssh.passwordSecret` | string | `""` | Existing Secret with key `password` holding the cleartext password (production); must not start with `$` |
| `o1.netconfServer.ssh.password` | string | `""` | Password the chart renders into its own Secret when `passwordSecret` is empty; empty = a random password, kept on upgrade. Must not start with `$` |
| `o1.ves.passwordSecret` | string | `""` | Existing Secret with key `password` holding the VES collector password (production); mounted into the o1 adapter and read with `--ves_password_file` |
| `o1.ves.username` | string | `""` | VES collector username; rendering fails with O1 when it is empty |
| `o1.ves.password` | string | `""` | VES collector password the chart renders into its own Secret when `passwordSecret` is empty; rendering fails when both are empty |
| `o1.ves.caSecret` | string | `""` | Existing Secret with key `ca.crt`, the CA that signed the VES collector's certificate; mounted into the o1 adapter and read with `--ves_ca_file`. Empty: the adapter checks the certificate against its image's system CA store. See *Verifying the VES collector* in `docs/o1.md` |
| `o1.ves.insecure` | bool | `false` | Accept any VES collector certificate (`--ves_insecure`, lab use only) |
| `o1.ru.enabled` | bool | `false` | Run an O-RAN M-Plane session from the o1 adapter to the O-RU (`--ru_supervise`). See *O-RU M-Plane session* in `docs/o1.md` |
| `o1.ru.host` | string | `""` | O-RU NETCONF server address; required with `o1.ru.enabled` |
| `o1.ru.port` | int | `830` | O-RU NETCONF server port |
| `o1.ru.username` | string | `""` | O-RU NETCONF user; required with `o1.ru.enabled` |
| `o1.ru.passwordSecret` | string | `""` | Existing Secret with key `password`, the O-RU NETCONF password; required with `o1.ru.enabled` |
| `o1.ru.knownHostsSecret` | string | `""` | Existing Secret with key `known_hosts`, the O-RU's SSH host key; required with `o1.ru.enabled` unless `o1.ru.insecure` is true |
| `o1.ru.insecure` | bool | `false` | Accept any O-RU host key (`--ru_no_hostkey_verify`, lab use only); ignored when `knownHostsSecret` is set |
| `o1.ru.role` | string | `"sudo"` | Account role on the O-RU: `sudo` or `hybrid-odu` |
| `o1.ru.supervisionInterval` | int | `60` | o-ran-supervision notification interval in seconds; set it to the O-RU's |
| `o1.ru.supervisionGuard` | int | `10` | Seconds the O-RU waits past `supervisionInterval` for the next watchdog reset |
| `o1.ru.syncTimeout` | int | `300` | Seconds to wait for sync-state `LOCKED` before leaving the carriers inactive |
| `o1.ru.interfaceTimeout` | int | `300` | With `role: hybrid-odu`, seconds to wait for the management plane to create the O-RU's VLAN interface before provisioning is left to the next connect |
| `o1.ru.pm` | bool | `false` | Configure and activate the O-RU's performance measurements on every connect |
| `o1.ru.provision` | object | `{}` | O-RU configuration applied on every connect, activating the carriers once synchronized; empty supervises only |
| `o1.o1Adapter.fileLog.enabled` | bool | `false` | Persist the o1 adapter output to a file under `persistence.mountPath` |
| `o1.netconfServer.fileLog.enabled` | bool | `false` | Persist the netconf-server output to a timestamped file under `persistence.mountPath` |
| `o1.netconfServer.persistence.enabled` | bool | `true` | Keep the running config set over NETCONF across pod restarts in a PersistentVolumeClaim |
| `o1.netconfServer.persistence.storageClassName` | string | `""` | StorageClass of the claim; empty uses the cluster default |
| `o1.netconfServer.persistence.size` | string | `"10Mi"` | Size of the claim |
| `o1.netconfServer.persistence.existingClaim` | string | `""` | Existing PersistentVolumeClaim to use instead of creating one |
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs (otherwise `emptyDir`) |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath` |
| `persistence.pvc.storageClassName` | string | `""` | StorageClass for PVC (empty = default) |
| `persistence.pvc.size` | string | `"10Gi"` | PVC storage size |
| `persistence.hostPath.path` | string | `"/mnt/debugging-logs"` | Host path for logs |
| `persistence.preserveOldLogs` | bool | `true` | Give each run's log files a timestamped directory and link the newest as `current`; applied only with `persistence.enabled` |
| `resources.limits` | object | 4 CPUs, 4Gi | Resource limits (CPU, memory, hugepages); `cpu` and `memory` are required |
| `resources.requests` | object | 4 CPUs, 4Gi | Resource requests (CPU, memory, hugepages); `cpu` and `memory` are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | list | `[]` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `config.gnb-config.yml` | string | See values.yaml | gNB configuration file |

[`values.yaml`](values.yaml) lists every parameter. The `o1.*` rows other than
`o1.enable_ocudu_o1` give the defaults of [`values-o1.yaml`](values-o1.yaml); install O1 with
`-f values-o1.yaml`.

### gNB Configuration

The gNB configuration file is `config.gnb-config.yml` in `values.yaml`. All its options are
in the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

## Features

The guides are in the [documentation index](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md).

| Feature | Supported | gNB specifics |
|---------|:---------:|---------------|
| [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md) | yes | Protects Xn-C and Xn-U, and E2 with `ipsec.protectE2`. F1 and E1 are internal, and the chart has no `protectN2` / `protectN3`. Config key `config.gnb-config.yml`, sections `cu_cp.xnap` and `cu_up.xnu` |
| [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) | yes | Serves `GNBCUCPFunction`, `GNBCUUPFunction` and `GNBDUFunction`; config file `gnb-config.yml`. `values.yaml` has a small `o1:` block that leaves O1 off |
| [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md) | yes | Non-root, `SYS_NICE` and `IPC_LOCK` on `gnb`; needs the Privileged level. No `PERFMON` by default |
| [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md) | yes | Default 4 CPU / 4Gi, `Recreate` strategy, startup probe with a 180s budget, PodDisruptionBudget with `minAvailable: 0`, init process `catatonit` |
| [Storage](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/storage.md) | yes | Persistence off by default, `preserveOldLogs` on (applies only with persistence on) |
| [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md) | yes | CNI with SR-IOV by default; host networking needs `sriovConfig.enabled: false` and a privileged container |
| [NetworkPolicy](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/networkpolicy.md) | yes | Keys `fiveGCore`, `xn`, `management`, `ric`, `monitoring`, `custom`; `xn` also needs the CU peer named by hand |
| [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md) | yes | Always runs the DPDK fronthaul; the config needs `hal.eal_args` with an `@(...)` CPU list |
| [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md) | yes | Always needs them; name `hugepages-1Gi` or `hugepages-2Mi` under `resources` |

## Common Configuration Examples

### Production with SR-IOV (default)

```yaml
# chart: ocudu-gnb
sriovConfig:
  enabled: true
  extendedResourceName: "intel.com/intel_sriov_netdevice"

resources:
  limits:
    cpu: 12
    memory: 16Gi
    hugepages-1Gi: 2Gi
  requests:
    cpu: 12
    memory: 16Gi
    hugepages-1Gi: 2Gi

config:
  gnb-config.yml: |-
    hal:
      eal_args: "--lcores (0-1)@(0-11)"
    # ...rest of the config...
```

With a VF the config must have `hal.eal_args` with an `@(...)` CPU list; the entrypoint fills
in the pod's CPUs and refuses to start without it. Do not list the SR-IOV resource under
`resources`: the chart adds it.

### External 5G core with a LoadBalancer

```yaml
# chart: ocudu-gnb
# N2/N3 Service: expose the gNB to an external 5G core
service:
  enabled: true
  type: LoadBalancer
  loadBalancerIP: "10.0.0.100"       # optional, cluster-dependent
  advertisedAddress: "10.0.0.100"    # defaults to loadBalancerIP when empty
  loadBalancerClass: "metallb"       # optional, for multiple LB providers
  externalTrafficPolicy: Local       # preserves the source IP
  sessionAffinity: None
  ports:
    n2:
      enabled: true
      port: 38412
      protocol: SCTP
    n3:
      enabled: true
      port: 2152
      protocol: UDP

# Metrics Service: expose the metrics to an external Telegraf
metricsService:
  enabled: true
  type: LoadBalancer
  loadBalancerIP: "10.0.0.102"       # optional
  loadBalancerClass: "metallb"       # optional
  externalTrafficPolicy: Cluster
  port: 8001
```

To expose O1 as well, start from `values-o1.yaml` and set `o1.netconfServer.service.type:
LoadBalancer` with its `loadBalancerIP`. A LoadBalancer Service needs a controller in the
cluster (for example MetalLB); without one it stays `<pending>`. Use `NodePort` there.

### Metrics for the grafana-ocudu chart

The gNB reports metrics per layer. `config.gnb-config.yml` lists every `metrics.layers` switch
with its default; set a switch to `true` to report that layer. For what each one reports, see
the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

To send the metrics to Grafana, enable `metricsService`, JSON metrics and the remote control
server, and add `PERFMON` for the power metric:

```yaml
# chart: ocudu-gnb
metricsService:
  enabled: true
securityContext:
  capabilities:
    add: [SYS_NICE, IPC_LOCK, PERFMON]   # list replaces the default: keep SYS_NICE and IPC_LOCK
config:
  gnb-config.yml: |-
    # ...rest of the config...
    metrics:
      enable_json: true
      layers:
        enable_app_usage: true   # CPU, memory, power and buffer pool
        enable_rlc: true         # example: add a layer that is off by default
    remote_control:
      enabled: true
      bind_addr: 0.0.0.0
      port: 8001
```

Point the `grafana-ocudu` chart's `gnbs[].wsUrl` at the metrics service. The power reading
needs `PERFMON`, which the chart does not grant by default (see
[Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)),
and a CPU with RAPL energy counters (Intel, recent AMD). Without them the power panels show 0 W.

## Support

- **Documentation**: [OCUDU Helm documentation](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md)
- **Issues**: [GitLab Issues](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/issues)
- **OCUDU issues**: [OCUDU on GitLab](https://gitlab.com/ocudu/ocudu/-/issues)

## License

BSD-3-Clause-Open-MPI. See the LICENSE file for details.
