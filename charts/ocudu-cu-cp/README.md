# ocudu-cu-cp

A Helm chart for deploying the OCUDU 5G CU-CP (Central Unit - Control Plane).

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-cp%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-cp-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

## Overview

The CU-CP runs the `ocucp` binary. It terminates:

- **N2** (NGAP, SCTP 38412) to the AMF
- **E1** (E1AP, SCTP 38462) to the CU-UP
- **F1-C** (F1AP, SCTP 38472) to the DU
- **Xn-C** (XnAP, SCTP 38422) to another gNB, when configured. It has no Service of its own,
  only an optional NetworkPolicy peer
- **E2** to the near-RT RIC, when enabled in the config
- **O1** (NETCONF) for management, when enabled

The user plane (N3, F1-U, Xn-U) is in the CU-UP. Use the CU-CP together with `ocudu-cu-up` and
`ocudu-du`. To run CU-CP and CU-UP in one pod, use `ocudu-cu`. To run CU and DU in one pod, use
`ocudu-gnb`. See
[Which chart do I need?](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/README.md#which-chart-do-i-need)
in the root README.

## Prerequisites

- Kubernetes >= 1.24.0 (1.29 or newer with [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md)) and [Helm](https://helm.sh) 3.x
- A 5G core to connect to. Set `cu_cp.amf.addrs` in the CU-CP config to the AMF
- A CU-UP to connect to, from `ocudu-cu-up`. It sets `cu_up.e1ap.addrs` to this CU-CP's E1 Service, which is off by default: set `e1Service.enabled: true`
- A DU to connect to, from `ocudu-du`. It sets its `f1ap.addrs` to this CU-CP's F1-C Service
- A namespace that enforces the Privileged Pod Security level, and an image with file capabilities on `ocucp`, see [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)
- No SR-IOV, hugepages or CPU pinning: the CU-CP has no fronthaul and no DPDK datapath

## Installing the Chart

```bash
# From the OCI registry
helm install <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-cp \
  -f my-values.yaml --namespace <namespace> --create-namespace

# From a local checkout
helm install <release> charts/ocudu-cu-cp -f my-values.yaml --namespace <namespace>
```

The default `resources` request and limit 1 CPU and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.
Equal requests and limits give the pod Guaranteed QoS.

The default image is `registry.gitlab.com/ocudu/ocudu/images/cu-cp`, tagged
`ubuntu-24.04-<avx512|avx2|neon>-latest` (`avx2` by default), which moves to the newest nightly
build. Pick the variant your CPU supports and pin a `-<date>_<commit>` or
`-<date>_<commit>-stable` tag in production. Images are in the
[OCUDU container registry](https://gitlab.com/ocudu/ocudu/container_registry/).

## Verifying Installation

```bash
kubectl get pod -l app.kubernetes.io/name=ocudu-cu-cp -n <namespace>
kubectl logs -l app.kubernetes.io/name=ocudu-cu-cp -c ocudu-cu-cp -n <namespace> -f
```

A successful start logs `N2: Connection to AMF on <addr>:38412 completed` and
`==== CU-CP started ===`. The container has a TTY, so the console output appears in
`kubectl logs` as it is written.

## Upgrading

```bash
helm upgrade <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-cp \
  -f my-values.yaml --namespace <namespace>
```

Pass the values file used for the install. An upgrade is a short outage: the strategy is
`Recreate`, so the old pod is fully terminated before the new one starts, see
[Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#upgrades-and-the-recreate-strategy).

- ConfigMaps are immutable and named after a hash of their data, so a config change rolls the
  pod and a live `kubectl edit` is rejected. Roll back with `helm rollback`.
- If your values override `config.cu-cp-config.yml`, new defaults in the chart's config do not
  reach you. Compare it with the chart's `values.yaml` and copy over the settings you want.
- `persistence.enabled` defaults to `false`, so logs go to an `emptyDir`. With the read-only
  root, every log, trace and pcap path in the config must be under `/tmp`, `/run/ocudu` or
  `persistence.mountPath`, or the chart does not render. With
  [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md)
  (`o1.enable_ocudu_o1`) the check is skipped, and a wrong path fails when ocucp starts.

## Uninstalling the Chart

```bash
helm uninstall <release> --namespace <namespace>
```

This removes all Kubernetes resources the chart created.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `replicaCount` | int | `1` | Number of pod replicas; the CU-CP is stateful and instances do not coordinate, so keep it at 1 |
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/cu-cp"` | Container image repository |
| `image.tag` | string | `"ubuntu-24.04-avx2-latest"` | Image tag; pick the CPU variant (`avx512`, `avx2`, `neon`) the node supports |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `initCommand` | list | `["/usr/bin/catatonit", "-g", "--"]` | Init process command used as container PID 1 |
| `configmap.*.nameOverride` | string | `""` | Fixed, mutable ConfigMap name; by default ConfigMaps are immutable and named after a hash of their data |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `ocucp` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| `network.hostNetwork` | bool | `false` | Enable host network mode (bypasses NetworkPolicy) |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `serviceAccount.annotations` | object | `{}` | Annotations on the CU-CP pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `ocucp` is running |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `"AlwaysAllow"` | Pod eviction policy |
| `deploymentStrategy.type` | string | `"Recreate"` | Deployment update strategy |
| `n2Service.enabled` | bool | `true` | Enable the N2 (NGAP) Service |
| `n2Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `n2Service.port` | int | `38412` | N2 port (SCTP) |
| `e1Service.enabled` | bool | `false` | Enable the E1 (E1AP) Service; needed when the CU-UP runs in another pod |
| `e1Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `e1Service.port` | int | `38462` | E1 port (SCTP) |
| `f1cService.enabled` | bool | `true` | Enable the F1-C (F1AP) Service |
| `f1cService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1cService.port` | int | `38472` | F1-C port (SCTP) |
| `metricsService.enabled` | bool | `false` | Enable the metrics / remote control WebSocket Service |
| `metricsService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `metricsService.port` | int | `8001` | Service port; must match `remote_control.port` in the config |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only works with `hostNetwork: false`) |
| `networkPolicy.ingress.fiveGCore.from` / `networkPolicy.egress.fiveGCore.to` | list | `10.0.0.0/8` | The core peers of N2; adjust the CIDR |
| `networkPolicy.ingress.cuUp.from` / `networkPolicy.egress.cuUp.to` | list | `ocudu-cu-up` pods | The CU-UP peers of E1 |
| `networkPolicy.ingress.du.from` / `networkPolicy.egress.du.to` | list | `ocudu-du` pods | The DU peers of F1-C |
| `networkPolicy.ingress.xn` / `networkPolicy.egress.xn` | object | off | Xn-C peer rules (SCTP 38422); the default peers are `ocudu-gnb` and `ocudu-cu-cp` pods |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `networkPolicy.egress.dnsTo` | list | cluster DNS pods | Where DNS lives; set `[]` to allow port 53 to any destination |
| `ipsec.enabled` | bool | `false` | Protect F1-C and E1 (and Xn-C) with IKEv2 and tunnel-mode ESP |
| `ipsec.protectN2` | bool | `false` | Also protect N2 to the AMF |
| `ipsec.protectE2` | bool | `false` | Also protect E2 to the RIC |
| `ipsec.localId` | string | `""` | IKE identity this pod presents; must match the certificate |
| `ipsec.peers` | map | `{}` | One entry per peer: `id`, plus `address` on the side that dials |
| `ipsec.connections` | map | `{}` | One entry per protected interface: `peer`, `protocol`, `local`, `remote` |
| `ipsec.certSecret` | string | `""` | Secret holding this pod's identity (`tls.crt`, `tls.key`, `ca.crt`) |
| `ipsec.certManager.enabled` | bool | `false` | Have cert-manager issue `certSecret` instead of bringing your own |
| `o1.enable_ocudu_o1` | bool | off | Enable O1 interface (NETCONF management); absent from `values.yaml`, `true` in `values-o1.yaml` |
| `o1.log_level` | string | `"INFO"` | O1 adapter log level. `DEBUG` logs the full NETCONF config and every config diff; set it only to troubleshoot |
| `o1.registration` | bool | `false` | Send a PNF registration to the VES collector when the o1 adapter starts, so the SMO mounts the NETCONF server at `o1.oamIpv4Address` and `o1.oamPort`; carries the NETCONF password. See [Registering with an SMO](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md#registering-with-an-smo) |
| `o1.oamPort` | int | `o1.o1Port` | Port the PNF registration announces: where the SMO reaches the NETCONF SSH endpoint, e.g. the NodePort. Always the SSH port, also with TLS. Used only with `o1.registration`; an integer from 1 to 65535 |
| `o1.sourceName` | string | release full name | Name the SMO mounts the NETCONF server under, also the `sourceName` of the adapter's alarms; unique per SMO. Passed whenever O1 is enabled |
| `o1.netconfServer.service.type` | string | `"NodePort"` | O1 service type: `NodePort`, `LoadBalancer` or `ClusterIP` |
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
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs (otherwise `emptyDir`); `true` in `values-o1.yaml` |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath`; `hostPath` in `values-o1.yaml` |
| `persistence.pvc.storageClassName` | string | `""` | StorageClass for PVC (empty = default) |
| `persistence.pvc.size` | string | `"10Gi"` | PVC storage size |
| `persistence.hostPath.path` | string | `"/mnt/debugging-logs"` | Host path for logs |
| `persistence.preserveOldLogs` | bool | `false` | Give each run's log files a timestamped directory and link the newest as `current`; off, each run overwrites the last |
| `resources.limits` | object | 1 CPU, 4Gi | Resource limits; `cpu` and `memory` are required |
| `resources.requests` | object | 1 CPU, 4Gi | Resource requests; `cpu` and `memory` are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | object | `{}` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `config.cu-cp-config.yml` | string | See `values.yaml` | CU-CP configuration file |
| `o1Config.o1-config.xml` | string | See `values-o1.yaml` | ManagedElement template served by the netconf-server (replaces `config` in O1 mode) |

[`values.yaml`](values.yaml) lists every parameter, and [`values-o1.yaml`](values-o1.yaml) the O1 ones. The `o1.*` keys and `o1Config` are absent from
`values.yaml`: O1 is off unless you install with `-f values-o1.yaml`, whose defaults the `o1.*`
rows give.

### CU-CP Configuration

The CU-CP configuration file is `config.cu-cp-config.yml` in `values.yaml`. All its options are in
the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

The default config is a starting point, not a working deployment: the AMF is `127.0.1.100`, the
PLMN is `00101` with TAC 7, and E1 and F1-C bind `127.0.20.1` and `127.0.10.1`, which a CU-UP
or DU in another pod cannot reach. Set `cu_cp.amf.addrs` to your AMF and bind E1 and F1-C to an
address the peers can reach, as in the first example below.

With `hostNetwork: false` the entrypoint puts `cu_cp.amf.bind_addr: <pod IP>` ahead of your
config. It is the same option as `cu_cp.amf.bind_addrs`, and the first value wins, so N2 binds
the pod IP and the config's `bind_addrs` is ignored. With `hostNetwork: true` or
`ipsec.protectN2` nothing is injected and the config's `bind_addrs` applies; the default
`127.0.0.1` cannot be reached from outside the node, so set it there.

## Features

The guides are in the [documentation index](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md).

| Feature | Supported | CU-CP specifics |
|---------|:---------:|-----------------|
| [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md) | yes | Protects F1-C and E1, and Xn-C where configured. N2 and E2 only with `ipsec.protectN2` and `protectE2`, against peers that terminate IKEv2. Config key `config.cu-cp-config.yml`, sections `cu_cp.f1ap`, `cu_cp.e1ap` and `cu_cp.xnap`, plus `cu_cp.amf` with `protectN2` and `e2` with `protectE2`. Turn `f1cService` and `e1Service` off (and `n2Service` with `protectN2`). The peers dial `<CU-CP fullname>-ipsec`, which is `<release>-ocudu-cu-cp-ipsec`, or `ocudu-cu-cp-ipsec` when the release name contains `ocudu-cu-cp`; `fullnameOverride` replaces it. Needs `networkPolicy.enabled`. Not with O1 or `hostNetwork` |
| [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) | yes | Serves `GNBCUCPFunction`; config file `cu-cp-config.yml`. Off in `values.yaml`; install with `-f values-o1.yaml`. The running config is kept in a PersistentVolumeClaim, see [Keeping the running config](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md#keeping-the-running-config) |
| [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md) | yes | Non-root, `SYS_NICE` only on `ocucp`; needs the Privileged level. No `IPC_LOCK` (no DPDK) and no `PERFMON` by default. An older image whose `ocucp` has the effective bit set (`getcap /usr/local/bin/ocucp` shows `=ep`, with `IPC_LOCK`) refuses to start unless `IPC_LOCK` is in `capabilities.add`. Read-only root: `ocucp` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md) | yes | Default 1 CPU / 4Gi, `Recreate` strategy, startup probe with a 180s budget, PodDisruptionBudget with `minAvailable: 0`, init process `catatonit`. Nothing pins the pod to a node, so `kubectl drain --delete-emptydir-data` works, see [Surviving a node drain](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#surviving-a-node-drain) |
| [Storage](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/storage.md) | yes | Persistence off by default. `preserveOldLogs` is off by default and applied with or without persistence. `values-o1.yaml` turns persistence on with type `hostPath`; with a `hostPath`, its directory must be owned by uid 1000 on the node |
| [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md) | yes | CNI by default. `hostNetwork: true` needs no privileged container, but does not render the NetworkPolicy, and refuses IPsec. With O1 it also needs `podSecurityContext.sysctls: []` and a node that lets a non-root process bind port 830. No SR-IOV |
| [NetworkPolicy](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/networkpolicy.md) | yes | Keys `fiveGCore`, `cuUp`, `du`, `xn`, `ric`, `monitoring`, `custom`. `cuUp` names `ocudu-cu-up` pods and `du` names `ocudu-du` pods; `xn` is off by default and names `ocudu-gnb` and `ocudu-cu-cp` pods. Xn-C only: no `xnuPort`. No `management` key: reach O1 through `custom` |
| [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md) | no | The CU-CP has no `sriovConfig` and no fronthaul |
| [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md) | no | The CU-CP runs no DPDK datapath |

## Common Configuration Examples

### CNI + ClusterIP with E1 and F1-C

```yaml
# chart: ocudu-cu-cp
network:
  hostNetwork: false

e1Service:
  enabled: true
f1cService:
  enabled: true

config:
  cu-cp-config.yml: |-
    cu_cp:
      amf:
        addrs: open5gs-sample-amf-ngap.default
        # ...supported_tracking_areas...
      e1ap:
        bind_addrs: 0.0.0.0
      f1ap:
        bind_addrs: 0.0.0.0
    # ...log, pcap...
```

The CU-UP and the DU reach the CU-CP through the E1 and F1-C Services, which map ports 38462
and 38472 to the pod. With `hostNetwork: false` the entrypoint adds the pod IP as the N2 bind
address ahead of these.

### Metrics for the grafana-ocudu chart

The CU-CP sends its metrics to the `grafana-ocudu` chart like the gNB does. Enable
`metricsService`, JSON metrics and the remote control server, and add `PERFMON` for the power
metric:

```yaml
# chart: ocudu-cu-cp
metricsService:
  enabled: true
securityContext:
  capabilities:
    add: [SYS_NICE, PERFMON]   # list replaces the default: keep SYS_NICE
config:
  cu-cp-config.yml: |-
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
