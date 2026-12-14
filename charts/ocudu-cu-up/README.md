# ocudu-cu-up

A Helm chart for deploying the OCUDU 5G CU-UP (Central Unit - User Plane).

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-up%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-cu-up-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

## Overview

The CU-UP runs the `ocuup` binary. It terminates:

- **N3** (GTP-U, UDP 2152) to the UPF
- **E1** (E1AP, SCTP 38462) to the CU-CP
- **F1-U** (GTP-U, UDP 2152 on the Service, 2151 in the pod) to the DU
- **Xn-U** (GTP-U, UDP 2152 by default) to another gNB, when configured. It has no Service of
  its own, only an optional NetworkPolicy peer
- **E2** to the near-RT RIC, when enabled in the config
- **O1** (NETCONF) for management, when enabled

The control plane (N2, F1-C, Xn-C) is in the CU-CP. Use the CU-UP together with `ocudu-cu-cp`
and `ocudu-du`. To run CU-CP and CU-UP in one pod, use `ocudu-cu`. To run CU and DU in one pod,
use `ocudu-gnb`. See
[Which chart do I need?](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/README.md#which-chart-do-i-need)
in the root README.

## Prerequisites

- Kubernetes >= 1.24.0 (1.29 or newer with [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md)) and [Helm](https://helm.sh) 3.x
- A CU-CP to connect to, from `ocudu-cu-cp`. Set `cu_up.e1ap.gateways[].addrs` in the CU-UP config to its E1 Service, which is off by default on the CU-CP: set `e1Service.enabled: true` there
- A 5G core with a UPF to reach on N3
- A DU to connect to, from `ocudu-du`
- A namespace that enforces the Privileged Pod Security level, and an image with file capabilities on `ocuup`, see [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)
- No SR-IOV, hugepages or CPU pinning: the CU-UP has no fronthaul and no DPDK datapath

## Installing the Chart

```bash
# From the OCI registry
helm install <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-up \
  -f my-values.yaml --namespace <namespace> --create-namespace

# From a local checkout
helm install <release> charts/ocudu-cu-up -f my-values.yaml --namespace <namespace>
```

The default `resources` request and limit 2 CPUs and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.
Equal requests and limits give the pod Guaranteed QoS.

The default image is `registry.gitlab.com/ocudu/ocudu/images/cu-up`, tagged
`ubuntu-24.04-<avx512|avx2|neon>-latest` (`avx2` by default), which moves to the newest nightly
build. Pick the variant your CPU supports and pin a `-<date>_<commit>` or
`-<date>_<commit>-stable` tag in production. Images are in the
[OCUDU container registry](https://gitlab.com/ocudu/ocudu/container_registry/).

## Verifying Installation

```bash
kubectl get pod -l app.kubernetes.io/name=ocudu-cu-up -n <namespace>
kubectl logs -l app.kubernetes.io/name=ocudu-cu-up -c ocudu-cu-up -n <namespace> -f
```

A successful start logs `E1: Connection to CU-CP completed` and `==== CU-UP started ===`. The
container has a TTY, so the console output appears in `kubectl logs` as it is written.

## Upgrading

```bash
helm upgrade <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-cu-up \
  -f my-values.yaml --namespace <namespace>
```

Pass the values file used for the install. An upgrade is a short outage: the strategy is
`Recreate`, so the old pod is fully terminated before the new one starts, see
[Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#upgrades-and-the-recreate-strategy).

- ConfigMaps are immutable and named after a hash of their data, so a config change rolls the
  pod and a live `kubectl edit` is rejected. Roll back with `helm rollback`.
- If your values override `config.cu-up-config.yml`, new defaults in the chart's config do not
  reach you. Compare it with the chart's `values.yaml` and copy over the settings you want.
- `persistence.enabled` defaults to `false`, so logs go to an `emptyDir`. With the read-only
  root, every log, trace and pcap path in the config must be under `/tmp`, `/run/ocudu` or
  `persistence.mountPath`, or the chart does not render. With
  [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md)
  (`o1.enable_ocudu_o1`) the check is skipped, and a wrong path fails when ocuup starts.

## Uninstalling the Chart

```bash
helm uninstall <release> --namespace <namespace>
```

This removes all Kubernetes resources the chart created.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `replicaCount` | int | `1` | Number of pod replicas; the CU-UP is stateful and instances do not coordinate, so keep it at 1 |
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/cu-up"` | Container image repository |
| `image.tag` | string | `"ubuntu-24.04-avx2-latest"` | Image tag; pick the CPU variant (`avx512`, `avx2`, `neon`) the node supports |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `imagePullSecrets` | list | `[]` | Image pull secrets for private registries |
| `nameOverride` | string | `""` | Override the name of the chart |
| `fullnameOverride` | string | `""` | Override the name prefix of every resource, including the Service names |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `podAnnotations` | object | `{}` | Additional pod annotations |
| `initCommand` | list | `["/usr/bin/catatonit", "-g", "--"]` | Init process command used as container PID 1 |
| `configmap.*.nameOverride` | string | `""` | Fixed, mutable ConfigMap name; by default ConfigMaps are immutable and named after a hash of their data |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `ocuup` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| `network.hostNetwork` | bool | `false` | Enable host network mode (bypasses NetworkPolicy, and the F1-U Service is not rendered) |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `serviceAccount.annotations` | object | `{}` | Annotations on the CU-UP pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `ocuup` is running |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `"AlwaysAllow"` | Pod eviction policy |
| `deploymentStrategy.type` | string | `"Recreate"` | Deployment update strategy |
| `n3Service.enabled` | bool | `true` | Enable the N3 (GTP-U) Service |
| `n3Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `n3Service.port` | int | `2152` | N3 port (UDP) |
| `n3Service.externalIPs` | list | `[]` | Addresses routed to the N3 Service by the surrounding network |
| `n3Service.advertisedAddress` | string | `""` | N3 address the CU-UP signals to the core while it binds to its pod IP |
| `e1Service.enabled` | bool | `false` | Enable the E1 (E1AP) Service |
| `e1Service.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `e1Service.port` | int | `38462` | E1 port (SCTP) |
| `f1uService.enabled` | bool | `true` | Enable the F1-U (GTP-U) Service; only rendered with `hostNetwork: false` |
| `f1uService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1uService.port` | int | `2152` | F1-U port (UDP) on the Service |
| `f1uService.targetPort` | int | `2151` | F1-U port in the pod; must match `cu_up.f1u.bind_port` in the config |
| `metricsService.enabled` | bool | `false` | Enable the metrics / remote control WebSocket Service |
| `metricsService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `metricsService.port` | int | `8001` | Service port; must match `remote_control.port` in the config |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only works with `hostNetwork: false`) |
| `networkPolicy.ingress.cuCp.from` / `networkPolicy.egress.cuCp.to` | list | `ocudu-cu-cp` pods, `10.0.0.0/8` | The CU-CP peers of E1 |
| `networkPolicy.ingress.fiveGCore.from` / `networkPolicy.egress.fiveGCore.to` | list | `10.0.0.0/8` | The core peers of N3; adjust the CIDR |
| `networkPolicy.ingress.du.from` / `networkPolicy.egress.du.to` | list | `ocudu-du` pods, `10.0.0.0/8` | The DU peers of F1-U |
| `networkPolicy.ingress.xn` / `networkPolicy.egress.xn` | object | off | Xn-U peer rules; the default peers are `ocudu-gnb` and `ocudu-cu-up` pods |
| `networkPolicy.ingress.xn.xnuPort` / `networkPolicy.egress.xn.xnuPort` | int | `2152` | The UDP port Xn-U uses while IPsec is off; match `xnu.bind_port` in the config |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `networkPolicy.egress.dnsTo` | list | cluster DNS pods | Where DNS lives; set `[]` to allow port 53 to any destination |
| `ipsec.enabled` | bool | `false` | Protect F1-U and E1 (and Xn-U) with IKEv2 and tunnel-mode ESP |
| `ipsec.protectN3` | bool | `false` | Also protect N3 to the UPF |
| `ipsec.protectE2` | bool | `false` | Also protect E2 to the RIC |
| `ipsec.allowF1uOnCorePort` | bool | `false` | Let F1-U stay on UDP 2152 while IPsec is on; only where there is no core to reach |
| `ipsec.allowXnuOnCorePort` | bool | `false` | Let Xn-U stay on UDP 2152 while IPsec is on; only where there is no core to reach |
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
| `resources.limits` | object | 2 CPUs, 4Gi | Resource limits; `cpu` and `memory` are required |
| `resources.requests` | object | 2 CPUs, 4Gi | Resource requests; `cpu` and `memory` are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | object | `{}` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `config.cu-up-config.yml` | string | See `values.yaml` | CU-UP configuration file |
| `o1Config.o1-config.xml` | string | See `values-o1.yaml` | ManagedElement template served by the netconf-server (replaces `config` in O1 mode) |

[`values.yaml`](values.yaml) lists every parameter, and [`values-o1.yaml`](values-o1.yaml) the O1 ones. The `o1.*` keys and `o1Config` are absent from
`values.yaml`: O1 is off unless you install with `-f values-o1.yaml`, whose defaults the `o1.*`
rows give.

### CU-UP Configuration

The CU-UP configuration file is `config.cu-up-config.yml` in `values.yaml`. All its options are in
the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

The default config is a starting point, not a working deployment: E1 connects to `127.0.20.1`
from `127.0.20.2`, N3 binds `127.0.0.1` and F1-U binds `127.0.10.1`, which a CU-CP or DU in
another pod cannot reach (with `hostNetwork: true` they are the node's own loopback). Set
`cu_up.e1ap.gateways[].addrs` to the CU-CP's E1 Service and bind the sockets to addresses the
peers can reach, as in the first example below.

The CU-CP's E1 Service is `<CU-CP fullname>-e1`. The fullname is the release name plus the chart
name, unless the release name already contains the chart name, and `fullnameOverride` replaces
it, so a release `my-cp` gives `my-cp-ocudu-cu-cp-e1`, a release `ocudu-cu-cp` gives
`ocudu-cu-cp-e1`. To read the name from the cluster:

```bash
kubectl get svc -n <namespace> -l app.kubernetes.io/instance=<cu-cp-release>,app.kubernetes.io/component=e1
```

With `hostNetwork: false` the entrypoint puts the pod IP ahead of your config as the N3 bind
address (`cu_up.ngu.socket[].bind_addr`), so the config does not need that address. The prepended
`cu_up.ngu.socket` replaces the config's whole socket list, not only `bind_addr`: per-slice
sockets, `ext_addr` and the UDP settings under `cu_up.ngu.socket` are ignored on CNI unless
`protectN3` is on, see
[#100](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/issues/100). To reach an external UPF
through `n3Service.externalIPs`, set `n3Service.advertisedAddress` to the same address and the
CU-UP signals it to the core while it keeps the pod IP. With `ipsec.protectN3` the config's own N3
bind address applies instead.

N3 and F1-U are both GTP-U on UDP 2152. To share the pod IP, F1-U binds port 2151 in the pod, and
the F1-U Service maps port 2152 to it. Keep `cu_up.f1u.bind_port` and `f1uService.targetPort`
the same.

## Features

The guides are in the [documentation index](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md).

| Feature | Supported | CU-UP specifics |
|---------|:---------:|-----------------|
| [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md) | yes | Protects F1-U and E1, and Xn-U where configured. N3 and E2 only with `ipsec.protectN3` and `protectE2`, against peers that terminate IKEv2. Config key `config.cu-up-config.yml`, sections `cu_up.f1u`, `cu_up.e1ap` and `cu_up.xnu`, plus `cu_up.ngu` with `protectN3` and `e2` with `protectE2`. Turn `f1uService` and `e1Service` off (and `n3Service` with `protectN3`). F1-U and Xn-U must move off UDP 2152 unless `protectN3` is on: set `cu_up.f1u.bind_port` and `peer_port` the same on both ends. In the guide's example the CU-UP dials the CU-CP and the DU dials `<CU-UP fullname>-ipsec`, which is `<release>-ocudu-cu-up-ipsec`, or `ocudu-cu-up-ipsec` when the release name contains `ocudu-cu-up`; `fullnameOverride` replaces it. Needs `networkPolicy.enabled`. Not with O1 or `hostNetwork` |
| [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) | yes | Serves `GNBCUUPFunction`; config file `cu-up-config.yml`. Off in `values.yaml`; install with `-f values-o1.yaml`. The running config is kept in a PersistentVolumeClaim, see [Keeping the running config](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md#keeping-the-running-config) |
| [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md) | yes | Non-root, `SYS_NICE` only on `ocuup`; needs the Privileged level. No `IPC_LOCK` (no DPDK) and no `PERFMON` by default. An older image whose `ocuup` has the effective bit set (`getcap /usr/local/bin/ocuup` shows `=ep`, with `IPC_LOCK`) refuses to start unless the container grants every capability the binary declares: add `IPC_LOCK` back to `capabilities.add`. Read-only root: `ocuup` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md) | yes | Default 2 CPUs / 4Gi, `Recreate` strategy, startup probe with a 180s budget, PodDisruptionBudget with `minAvailable: 0`, init process `catatonit`. Nothing pins the pod to a node, so `kubectl drain --delete-emptydir-data` works, see [Surviving a node drain](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#surviving-a-node-drain) |
| [Storage](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/storage.md) | yes | Persistence off by default. `preserveOldLogs` is off by default and applied with or without persistence. `values-o1.yaml` turns persistence on with type `hostPath`; with a `hostPath`, its directory must be owned by uid 1000 on the node |
| [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md) | yes | CNI by default. `hostNetwork: true` needs no privileged container, but does not render the F1-U Service or the NetworkPolicy, and refuses IPsec. With O1 it also needs `podSecurityContext.sysctls: []` and a node that lets a non-root process bind port 830. No SR-IOV |
| [NetworkPolicy](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/networkpolicy.md) | yes | Keys `cuCp`, `fiveGCore`, `du`, `xn`, `ric`, `monitoring`, `custom`. `cuCp` names `ocudu-cu-cp` pods and `du` names `ocudu-du` pods; `xn` is off by default and names `ocudu-gnb` and `ocudu-cu-up` pods. Xn-U only: `xnuPort`, no Xn-C. No `management` key: reach O1 through `custom` |
| [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md) | no | The CU-UP has no `sriovConfig` and no fronthaul |
| [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md) | no | The CU-UP runs no DPDK datapath |

## Common Configuration Examples

### CNI + ClusterIP with F1-U

```yaml
# chart: ocudu-cu-up
network:
  hostNetwork: false

f1uService:
  enabled: true

config:
  cu-up-config.yml: |-
    cu_up:
      e1ap:
        gateways:
          - addrs: <CU-CP fullname>-e1
            bind_addrs: 0.0.0.0
      ngu:
        socket:
          - bind_addr: 0.0.0.0
      f1u:
        bind_port: 2151
        socket:
          - bind_addr: 0.0.0.0
    # ...log, pcap...
```

With `hostNetwork: false` the entrypoint adds the pod IP as the N3 bind address ahead of these.

The example leaves `e1Service` off. The CU-UP only dials E1 to the CU-CP, through
`cu_up.e1ap.gateways[].addrs`, and listens on nothing on port 38462, so a CU-UP E1 Service would
point at a port nobody serves. The Service that matters is the CU-CP's (`e1Service.enabled: true`
there).

### N3 to an external UPF

```yaml
# chart: ocudu-cu-up
n3Service:
  externalIPs:
    - 192.0.2.10          # an address the surrounding network routes to the pod
  advertisedAddress: 192.0.2.10
```

The Service publishes UDP 2152 on `externalIPs` and applies `externalTrafficPolicy` to it. The
CU-UP keeps its socket on the pod IP and signals `advertisedAddress` to the core.

### Metrics for the grafana-ocudu chart

The CU-UP sends its metrics to the `grafana-ocudu` chart like the gNB does. Enable
`metricsService`, JSON metrics and the remote control server, and add `PERFMON` for the power
metric:

```yaml
# chart: ocudu-cu-up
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
