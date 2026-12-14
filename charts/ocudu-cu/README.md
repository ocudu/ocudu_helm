# ocudu-cu

A Helm chart for deploying the OCUDU 5G CU (Central Unit).

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

## Overview

The CU runs CU-CP and CU-UP in one pod, as the `ocu` binary. It terminates:

- **N2** (NGAP, SCTP 38412) to the AMF and **N3** (GTP-U, UDP 2152) to the UPF
- **F1-C** (F1AP, SCTP 38472) and **F1-U** (GTP-U, UDP 2152) to the DU
- **Xn** to another gNB, when configured. It has no Service of its own, only an optional
  NetworkPolicy peer
- **E2** to the near-RT RIC, when enabled in the config
- **O1** (NETCONF) for management, when enabled

E1 between CU-CP and CU-UP stays inside the process, so it has no Service. Use the CU together
with `ocudu-du`. To run CU-CP and CU-UP as separate pods, use `ocudu-cu-cp` and `ocudu-cu-up`.
To run CU and DU in one pod, use `ocudu-gnb`. See
[Which chart do I need?](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/README.md#which-chart-do-i-need)
in the root README.

## Prerequisites

- Kubernetes >= 1.24.0 (1.29 or newer with [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md)) and [Helm](https://helm.sh) 3.x
- A 5G core to connect to. Set `cu_cp.amf.addrs` in the CU config to the AMF, and let the core reach the N3 Service
- A DU to connect to, from `ocudu-du`. It sets its `f1ap.addrs` to this CU's F1-C Service
- A namespace that enforces the Privileged Pod Security level, and an image with file capabilities on `ocu`, see [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)
- No SR-IOV, hugepages or CPU pinning: the CU has no fronthaul and no DPDK datapath

## Installing the Chart

```bash
# From the OCI registry
helm install <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu \
  -f my-values.yaml --namespace <namespace> --create-namespace

# From a local checkout
helm install <release> charts/ocudu-cu -f my-values.yaml --namespace <namespace>
```

The default `resources` request and limit 2 CPUs and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.
Equal requests and limits give the pod Guaranteed QoS.

The default image is `registry.gitlab.com/ocudu/ocudu/images/cu`, tagged
`ubuntu-24.04-<avx512|avx2|neon>-latest` (`avx2` by default), which moves to the newest nightly
build. Pick the variant your CPU supports and pin a `-<date>_<commit>` or
`-<date>_<commit>-stable` tag in production. Images are in the
[OCUDU container registry](https://gitlab.com/ocudu/ocudu/container_registry/).

## Verifying Installation

```bash
kubectl get pod -l app.kubernetes.io/name=ocudu-cu -n <namespace>
kubectl logs -l app.kubernetes.io/name=ocudu-cu -c ocudu-cu -n <namespace> -f
```

A successful start logs `==== CU started ===`. The container has a TTY, so the console output
appears in `kubectl logs` as it is written.

## Upgrading

```bash
helm upgrade <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu \
  -f my-values.yaml --namespace <namespace>
```

Pass the values file used for the install. An upgrade is a short outage: the strategy is
`Recreate`, see [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#upgrades-and-the-recreate-strategy).

- ConfigMaps are immutable and named after a hash of their data, so a config change rolls the
  pod and a live `kubectl edit` is rejected. Roll back with `helm rollback`.
- If your values override `config.cu-config.yml`, new defaults in the chart's config do not
  reach you. Compare it with the chart's `values.yaml` and copy over the settings you want.
- `persistence.enabled` defaults to `false`, so logs go to an `emptyDir`. With the read-only
  root, every log, trace and pcap path in the config must be under `/tmp`, `/run/ocudu` or
  `persistence.mountPath`, or the chart does not render. With
  [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md)
  (`o1.enable_ocudu_o1`) the check is skipped, and a wrong path fails when `ocu` starts.

## Uninstalling the Chart

```bash
helm uninstall <release> --namespace <namespace>
```

This removes all Kubernetes resources the chart created.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `replicaCount` | int | `1` | Number of pod replicas; the CU is stateful and instances do not coordinate, so keep it at 1 |
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/cu"` | Container image repository |
| `image.tag` | string | `"ubuntu-24.04-avx2-latest"` | Image tag; pick the CPU variant (`avx512`, `avx2`, `neon`) the node supports |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `initCommand` | list | `["/usr/bin/catatonit", "-g", "--"]` | Init process command used as container PID 1 |
| `configmap.*.nameOverride` | string | `""` | Fixed, mutable ConfigMap name; by default ConfigMaps are immutable and named after a hash of their data |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `ocu` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| `network.hostNetwork` | bool | `false` | Enable host network mode (bypasses NetworkPolicy) |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `serviceAccount.annotations` | object | `{}` | Annotations on the CU pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `ocu` is running |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `"AlwaysAllow"` | Pod eviction policy |
| `deploymentStrategy.type` | string | `"Recreate"` | Deployment update strategy |
| `n2Service.enabled` | bool | `true` | Enable the N2 (NGAP) Service |
| `n2Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `n2Service.port` | int | `38412` | N2 port (SCTP) |
| `n3Service.enabled` | bool | `true` | Enable the N3 (GTP-U) Service |
| `n3Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `n3Service.port` | int | `2152` | N3 port (UDP) |
| `n3Service.externalIPs` | list | `[]` | Addresses routed to the N3 Service by the surrounding network |
| `n3Service.advertisedAddress` | string | `""` | N3 address advertised to the core while the CU binds to its pod IP |
| `f1cService.enabled` | bool | `true` | Enable the F1-C (F1AP) Service |
| `f1cService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1cService.port` | int | `38472` | F1-C port (SCTP) |
| `f1uService.enabled` | bool | `true` | Enable the F1-U (GTP-U) Service; not rendered with `hostNetwork: true` |
| `f1uService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1uService.port` | int | `2152` | F1-U port (UDP), what the DU connects to |
| `f1uService.targetPort` | int | `2151` | F1-U port in the pod; must match `cu_up.f1u.bind_port` in the config |
| `metricsService.enabled` | bool | `false` | Enable the metrics / remote control WebSocket Service |
| `metricsService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `metricsService.port` | int | `8001` | Service port; must match `remote_control.port` in the config |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only works with `hostNetwork: false`) |
| `networkPolicy.ingress.fiveGCore.from` / `networkPolicy.egress.fiveGCore.to` | list | `10.0.0.0/8` | The core peers of N2 and N3; adjust the CIDR |
| `networkPolicy.ingress.du.from` / `networkPolicy.egress.du.to` | list | `ocudu-du` pods | The DU peers of F1 |
| `networkPolicy.ingress.xn` / `networkPolicy.egress.xn` | object | off | Xn peer rules (Xn-C, Xn-U on `xnuPort`); the default peers are `ocudu-gnb` and `ocudu-cu` pods |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `networkPolicy.egress.dnsTo` | list | cluster DNS pods | Where DNS lives; set `[]` to allow port 53 to any destination |
| `ipsec.enabled` | bool | `false` | Protect F1-C and F1-U (and Xn) with IKEv2 and tunnel-mode ESP |
| `ipsec.protectN2` | bool | `false` | Also protect N2 to the AMF |
| `ipsec.protectN3` | bool | `false` | Also protect N3 to the UPF |
| `ipsec.protectE2` | bool | `false` | Also protect E2 to the RIC |
| `ipsec.peers` | map | `{}` | One entry per peer: `id`, plus `address` on the side that dials |
| `ipsec.connections` | map | `{}` | One entry per protected interface: `peer`, `protocol`, `local`, `remote` |
| `ipsec.certSecret` | string | `""` | Secret holding this pod's identity (`tls.crt`, `tls.key`, `ca.crt`) |
| `ipsec.certManager.enabled` | bool | `false` | Have cert-manager issue `certSecret` instead of bringing your own |
| `ipsec.allowF1uOnCorePort` | bool | `false` | Allow F1-U on UDP 2152 with IPsec; only where there is no core to reach |
| `ipsec.allowXnuOnCorePort` | bool | `false` | Allow Xn-U on UDP 2152 with IPsec; only where there is no core to reach |
| `o1.enable_ocudu_o1` | bool | off | Enable O1 interface (NETCONF management); absent from `values.yaml`, `true` in `values-o1.yaml` |
| `o1.log_level` | string | `"INFO"` | O1 adapter log level. `DEBUG` logs the full NETCONF config and every config diff; set it only to troubleshoot |
| `o1.registration` | bool | `false` | Send a PNF registration to the VES collector when the o1 adapter starts, so the SMO mounts the NETCONF server at `o1.oamIpv4Address` and `o1.oamPort`; carries the NETCONF password. See [Registering with an SMO](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md#registering-with-an-smo) |
| `o1.oamPort` | int | `o1.o1Port` | Port the PNF registration announces: where the SMO reaches the NETCONF SSH endpoint, e.g. the NodePort. Always the SSH port, also with TLS. Used only with `o1.registration`; an integer from 1 to 65535 |
| `o1.sourceName` | string | release full name | Name the SMO mounts the NETCONF server under, also the `sourceName` of the adapter's alarms; unique per SMO. Passed whenever O1 is enabled |
| `o1.netconfServer.service.type` | string | `"NodePort"` | O1 service type |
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
| `o1.o1Adapter.fileLog.enabled` | bool | `false` | Persist the o1 adapter output to a file under `persistence.mountPath` |
| `o1.netconfServer.fileLog.enabled` | bool | `false` | Persist the netconf-server output to a timestamped file under `persistence.mountPath` |
| `o1.netconfServer.persistence.enabled` | bool | `true` | Keep the running config set over NETCONF across pod restarts in a PersistentVolumeClaim; every helm upgrade starts from `o1Config` again |
| `o1.netconfServer.persistence.storageClassName` | string | `""` | StorageClass of the claim; empty uses the cluster default |
| `o1.netconfServer.persistence.size` | string | `"10Mi"` | Size of the claim |
| `o1.netconfServer.persistence.existingClaim` | string | `""` | Existing PersistentVolumeClaim to use instead of creating one |
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs (otherwise `emptyDir`) |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath`; `values-o1.yaml` sets `hostPath` but leaves persistence off |
| `persistence.pvc.storageClassName` | string | `""` | StorageClass for PVC (empty = default) |
| `persistence.pvc.size` | string | `"10Gi"` | PVC storage size |
| `persistence.hostPath.path` | string | `"/mnt/debugging-logs"` | Host path for logs |
| `persistence.preserveOldLogs` | bool | `false` | Give each run's log files a timestamped directory and link the newest as `current`; off, each run overwrites the last |
| `resources.limits` | object | 2 CPUs, 4Gi | Resource limits; `cpu` and `memory` are required |
| `resources.requests` | object | 2 CPUs, 4Gi | Resource requests; `cpu` and `memory` are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | object | `{}` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `config.cu-config.yml` | string | See `values.yaml` | CU configuration file |
| `o1Config.o1-config.xml` | string | See `values-o1.yaml` | ManagedElement template served by the netconf-server (replaces `config` in O1 mode) |

[`values.yaml`](values.yaml) lists every parameter, and [`values-o1.yaml`](values-o1.yaml) the O1 ones. The `o1.*` keys and `o1Config` are absent from
`values.yaml`: O1 is off unless you install with `-f values-o1.yaml`, whose defaults the `o1.*`
rows give.

### CU Configuration

The CU configuration file is `config.cu-config.yml` in `values.yaml`. All its options are in
the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

The default config is a starting point, not a working deployment: the AMF is `127.0.1.100`, the
PLMN is `00101` with TAC 7, and F1-C and F1-U bind `127.0.10.1`, which a DU in another pod
cannot reach. Set `cu_cp.amf.addrs` to your AMF and bind F1 to an address the DU can reach, as
in the first example below.

With `hostNetwork: false` the entrypoint puts the pod IP ahead of your config as the N2 and N3 bind
address, so the config does not need those addresses. The prepended `cu_up.ngu.socket` replaces
the config's whole socket list, not only `bind_addr`: per-slice sockets, `ext_addr` and the UDP
settings under `cu_up.ngu.socket` are ignored on CNI unless `protectN3` is on, see
[#100](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/issues/100). To reach an external UPF
through `n3Service.externalIPs`, set `n3Service.advertisedAddress` to the same address and the CU
signals it to the core while it keeps the pod IP. With IPsec, `protectN2` and `protectN3` make the
config's own bind addresses apply instead.

## Features

The guides are in the [documentation index](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md).

| Feature | Supported | CU specifics |
|---------|:---------:|--------------|
| [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md) | yes | Protects F1-C and F1-U, and Xn-C and Xn-U where configured. N2, N3 and E2 only with `ipsec.protectN2`, `protectN3` and `protectE2`, against peers that terminate IKEv2. Config key `config.cu-config.yml`, sections `cu_cp.f1ap` and `cu_up.f1u`, plus `cu_cp.xnap`, `cu_up.xnu`, `cu_cp.amf` and `cu_up.ngu`. Turn `f1cService` and `f1uService` off (`n2Service` and `n3Service` with `protectN2` and `protectN3`) and move F1-U off UDP 2152 unless `protectN3` is on. The DU dials `<CU fullname>-ipsec`, which is `<release>-ocudu-cu-ipsec`, or `<release>-ipsec` when the release name contains `ocudu-cu`; `fullnameOverride` replaces it. Not with O1 |
| [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) | yes | Serves `GNBCUCPFunction` and `GNBCUUPFunction`; config file `cu-config.yml`. Off in `values.yaml`; install with `-f values-o1.yaml` |
| [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md) | yes | Non-root, `SYS_NICE` only on `ocu`; needs the Privileged level. No `IPC_LOCK` (no DPDK) and no `PERFMON` by default. An older image whose `ocu` has the effective bit set (`getcap /usr/local/bin/ocu` shows `=ep`, with `IPC_LOCK`) refuses to start unless `IPC_LOCK` is in `capabilities.add`. Read-only root: `ocu` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md) | yes | Default 2 CPU / 4Gi, `Recreate` strategy, startup probe with a 180s budget, PodDisruptionBudget with `minAvailable: 0`, init process `catatonit`. Nothing pins the pod to a node, so `kubectl drain --delete-emptydir-data` works, see [Surviving a node drain](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#surviving-a-node-drain) |
| [Storage](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/storage.md) | yes | Persistence off by default. `preserveOldLogs` is off by default and applied with or without persistence. `values-o1.yaml` sets the type to `hostPath` but leaves persistence off; with a `hostPath`, its directory must be owned by uid 1000 on the node |
| [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md) | yes | CNI by default. `hostNetwork: true` needs no privileged container, but does not render the F1-U Service or the NetworkPolicy, and refuses IPsec. With O1 it also needs `podSecurityContext.sysctls: []` and a node that lets a non-root process bind port 830. No SR-IOV |
| [NetworkPolicy](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/networkpolicy.md) | yes | Keys `fiveGCore`, `du`, `xn`, `ric`, `monitoring`, `custom`. `du` names `ocudu-du` pods; `xn` is off by default and names `ocudu-gnb` and `ocudu-cu` pods. No `management` key: reach O1 through `custom` |
| [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md) | no | The CU has no `sriovConfig` and no fronthaul |
| [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md) | no | The CU runs no DPDK datapath |

## Common Configuration Examples

### CNI + ClusterIP

```yaml
# chart: ocudu-cu
network:
  hostNetwork: false

config:
  cu-config.yml: |-
    cu_cp:
      amf:
        addrs: open5gs-sample-amf-ngap.default
        bind_addrs: 0.0.0.0
        # ...supported_tracking_areas...
      f1ap:
        bind_addrs: 0.0.0.0
    cu_up:
      ngu:
        socket:
          - bind_addr: 0.0.0.0
      f1u:
        bind_port: 2151
        socket:
          - bind_addr: 0.0.0.0
    # ...log, pcap...
```

N3 and F1-U are both GTP-U on UDP 2152. To share the pod IP, F1-U binds port 2151 in the
pod, and the F1-U Service maps port 2152 to it. Keep `cu_up.f1u.bind_port` and
`f1uService.targetPort` the same. With `hostNetwork: false` the entrypoint adds the pod IP as the N2
and N3 bind address ahead of these.

### N3 to an external UPF

```yaml
# chart: ocudu-cu
n3Service:
  externalIPs:
    - 192.0.2.10          # an address the surrounding network routes to the pod
  advertisedAddress: 192.0.2.10
```

The Service publishes UDP 2152 on `externalIPs` and applies `externalTrafficPolicy` to it. The
CU keeps its socket on the pod IP and signals `advertisedAddress` to the core.

### Metrics for the grafana-ocudu chart

The CU sends its metrics to the `grafana-ocudu` chart like the gNB does. Enable
`metricsService`, JSON metrics and the remote control server, and add `PERFMON` for the power
metric:

```yaml
# chart: ocudu-cu
metricsService:
  enabled: true
securityContext:
  capabilities:
    add: [SYS_NICE, PERFMON]   # list replaces the default: keep SYS_NICE
config:
  cu-config.yml: |-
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

Add an entry to the `grafana-ocudu` chart's `gnbs[]` list with `wsUrl` pointing at this chart's
`-metrics` Service on port 8001. The power reading needs `PERFMON`, which the chart does not
grant by default (see
[Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)),
and a CPU with RAPL energy counters (Intel, recent AMD). Without them the power panels show 0 W.

## Support

- **Documentation**: [OCUDU Helm documentation](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md)
- **Issues**: [GitLab Issues](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/issues)
- **OCUDU issues**: [OCUDU on GitLab](https://gitlab.com/ocudu/ocudu/-/issues)

## License

BSD-3-Clause-Open-MPI. See the LICENSE file for details.
