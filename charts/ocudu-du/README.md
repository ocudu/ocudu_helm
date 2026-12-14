# ocudu-du

A Helm chart for deploying the OCUDU 5G DU (Distributed Unit).

![Production Ready](https://img.shields.io/badge/production-ready-green.svg)
[![CNTi essential](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-du%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)
[![CNTi workload](https://img.shields.io/endpoint?url=https%3A%2F%2Fgitlab.com%2Fapi%2Fv4%2Fprojects%2F77870615%2Fpackages%2Fgeneric%2Fcnti-badge%2Focudu-du-workload%2Fcnti-badge.json)](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/pipelines?ref=main)

## Overview

The DU runs the `odu` binary. It terminates:

- **F1-C** (F1AP, SCTP 38472) and **F1-U** (GTP-U, UDP 2152) to the CU, or to the CU-CP and
  CU-UP
- **E2** to the near-RT RIC, when enabled in the config
- **O1** (NETCONF) for management, when enabled
- the radio: Open Fronthaul to an O-RU over a DPDK datapath on an SR-IOV virtual function, or
  an SDR such as a USRP

It has no N2, N3 or Xn: the CU carries them. Use it together with `ocudu-cu`, or with
`ocudu-cu-cp` and `ocudu-cu-up`. To run CU and DU in one pod, use `ocudu-gnb`. See
[Which chart do I need?](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/README.md#which-chart-do-i-need)
in the root README.

## Prerequisites

- Kubernetes >= 1.24.0 (1.29 or newer with [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md)) and [Helm](https://helm.sh) 3.x
- A CU to connect to, from `ocudu-cu` or `ocudu-cu-cp` and `ocudu-cu-up`. Set `f1ap.addrs` in the DU config to its F1-C address
- A namespace that enforces the Privileged Pod Security level, an image with file capabilities on `odu`, and `device_ownership_from_security_context = true` in the node's containerd, see [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md)
- For Open Fronthaul with DPDK (`ru_ofh` and `hal` in the config), which is what the default `sriovConfig.enabled: true` asks for:
  - PTP synchronization on the node, for example with the [linuxptp](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/tree/main/charts/linuxptp) chart
  - An SR-IOV device plugin and VFs bound to `vfio-pci`, see [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md)
  - Hugepages on the node, see [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md)
  - The kubelet `static` CPU manager policy and a Guaranteed pod: the entrypoint refuses to start when the CPU set does not match the CPU request, see [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#resources-and-qos)
- Without a fronthaul NIC (an SDR radio such as a USRP, or `ru_dummy`): none of the DPDK items. Set `sriovConfig.enabled: false`, or the pod requests a VF and stays `Pending`

## Installing the Chart

```bash
# From the OCI registry
helm install <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-du \
  -f my-values.yaml --namespace <namespace> --create-namespace

# From a local checkout
helm install <release> charts/ocudu-du -f my-values.yaml --namespace <namespace>
```

The default `resources` request and limit 4 CPUs and 4Gi. `resources.requests` and
`resources.limits` must both set `cpu` and `memory`; the chart does not render without them.
Equal requests and limits give the pod Guaranteed QoS.

The default image is `registry.gitlab.com/ocudu/ocudu/images/du-dpdk`, tagged
`ubuntu-24.04-<avx512|avx2|neon>-latest`, which moves to the newest nightly build. Pick the
variant your CPU supports and pin a `-<date>_<commit>` or `-<date>_<commit>-stable` tag in
production. Use `registry.gitlab.com/ocudu/ocudu/images/du-uhd` for a USRP radio. Images are in the
[OCUDU container registry](https://gitlab.com/ocudu/ocudu/container_registry/).

## Verifying Installation

```bash
kubectl get pod -l app.kubernetes.io/name=ocudu-du -n <namespace>
kubectl logs -l app.kubernetes.io/name=ocudu-du -c ocudu-du -n <namespace> -f
```

A successful start logs `==== DU started ===`. The container has a TTY, so the console output
appears in `kubectl logs` as it is written.

## Upgrading

```bash
helm upgrade <release> oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-du \
  -f my-values.yaml --namespace <namespace>
```

Pass the values file used for the install. An upgrade is a short outage: the strategy is
`Recreate`, see [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md#upgrades-and-the-recreate-strategy).

- ConfigMaps are immutable and named after a hash of their data, so a config change rolls the
  pod and a live `kubectl edit` is rejected. Roll back with `helm rollback`.
- If your values override `config.du-config.yml`, new defaults in the chart's config (for
  example in `metrics.layers`) do not reach you. Compare it with the chart's `values.yaml` and
  copy over the settings you want.
- `persistence.enabled` defaults to `false`, so logs go to an `emptyDir`. With the read-only
  root, every log, trace and pcap path in the config must be under `/tmp`, `/run/ocudu` or
  `persistence.mountPath`, or the chart does not render. With
  [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) (`values-o1.yaml`)
  the check is skipped, and a wrong path fails when `odu` starts.

## Uninstalling the Chart

```bash
helm uninstall <release> --namespace <namespace>
```

This removes all Kubernetes resources the chart created.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `replicaCount` | int | `1` | Number of pod replicas; a DU driving radio hardware cannot be replicated |
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/du-dpdk"` | Container image repository; `registry.gitlab.com/ocudu/ocudu/images/du-uhd` for a USRP radio |
| `image.tag` | string | `"ubuntu-24.04-avx512-latest"` | Image tag; pick the CPU variant (`avx512`, `avx2`, `neon`) the node supports |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `initCommand` | list | `["/usr/bin/catatonit", "-g", "--"]` | Init process command used as container PID 1 |
| `runtimeClassName` | string | `""` | RuntimeClass of the pod, e.g. one from an OpenShift PerformanceProfile |
| `configmap.*.nameOverride` | string | `""` | Fixed, mutable ConfigMap name; by default ConfigMaps are immutable and named after a hash of their data |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `odu` writes only to `/tmp`, `/run/ocudu` and `persistence.mountPath` |
| `network.hostNetwork` | bool | `false` | Enable host network mode (bypasses NetworkPolicy) |
| `network.ipFamilyPolicy` | string | `"PreferDualStack"` | IP family policy of the Services except the IPsec one; `""` leaves it to the cluster |
| `sriovConfig.enabled` | bool | `true` | Request one SR-IOV VF from the device plugin |
| `sriovConfig.extendedResourceName` | string | `"intel.com/intel_sriov_dpdk"` | SR-IOV resource name; the chart adds a request for one VF of it |
| `usb.enabled` | bool | `false` | Mount the node's `/dev/bus/usb` for a USRP B2xx; needs `securityContext.privileged: true` — see [USRP B2xx on USB](#usrp-b2xx-on-usb) |
| `serviceAccount.annotations` | object | `{}` | Annotations on the DU pod's ServiceAccount (no token is mounted, no Role is bound) |
| `startupProbe.enabled` | bool | `true` | Gate liveness/readiness until `odu` is running |
| `podDisruptionBudget.enabled` | bool | `true` | Enable PodDisruptionBudget |
| `podDisruptionBudget.unhealthyPodEvictionPolicy` | string | `"AlwaysAllow"` | Pod eviction policy |
| `deploymentStrategy.type` | string | `"Recreate"` | Deployment update strategy |
| `f1cService.enabled` | bool | `true` | Enable the F1-C (F1AP) Service |
| `f1cService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1cService.port` | int | `38472` | F1-C port (SCTP) |
| `f1uService.enabled` | bool | `true` | Enable the F1-U (GTP-U) Service |
| `f1uService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `f1uService.port` | int | `2152` | F1-U port (UDP) |
| `metricsService.enabled` | bool | `false` | Enable the metrics / remote control WebSocket Service |
| `metricsService.type` | string | `"ClusterIP"` | Service type: `ClusterIP`, `NodePort` or `LoadBalancer` |
| `metricsService.port` | int | `8001` | Service port; must match `remote_control.port` in the config |
| `networkPolicy.enabled` | bool | `false` | Enable NetworkPolicy (only works with `hostNetwork: false`) |
| `networkPolicy.ingress.cu.from` / `networkPolicy.egress.cu.to` | list | `ocudu-cu`, `ocudu-cu-cp`, `ocudu-cu-up` pods | The CU peers of F1 |
| `networkPolicy.egress.ric` | object | off | Egress to the near-RT RIC: SCTP `port` (36421), or only IKE with `ipsec.protectE2` |
| `networkPolicy.ingress.ric` | object | off | IKE from the near-RT RIC, so it can start the E2 tunnel; only with `ipsec.protectE2` |
| `networkPolicy.egress.dnsTo` | list | cluster DNS pods | Where DNS lives; set `[]` to allow port 53 to any destination |
| `ipsec.enabled` | bool | `false` | Protect F1-C and F1-U with IKEv2 and tunnel-mode ESP |
| `ipsec.protectE2` | bool | `false` | Also protect E2 to the RIC |
| `ipsec.peers` | map | `{}` | One entry per peer: `id`, plus `address` on the side that dials |
| `ipsec.connections` | map | `{}` | One entry per protected interface: `peer`, `protocol`, `local`, `remote` |
| `ipsec.certSecret` | string | `""` | Secret holding this pod's identity (`tls.crt`, `tls.key`, `ca.crt`) |
| `ipsec.certManager.enabled` | bool | `false` | Have cert-manager issue `certSecret` instead of bringing your own |
| `ipsec.allowF1uOnCorePort` | bool | `false` | Allow F1-U on UDP 2152 with IPsec; only where there is no core to reach |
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
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs (otherwise `emptyDir`); `values-o1.yaml` sets it `true` |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath`; `values-o1.yaml` sets `hostPath` |
| `persistence.pvc.storageClassName` | string | `""` | StorageClass for PVC (empty = default) |
| `persistence.pvc.size` | string | `"10Gi"` | PVC storage size |
| `persistence.hostPath.path` | string | `"/mnt/debugging-logs"` | Host path for logs |
| `persistence.preserveOldLogs` | bool | `true` | Give each run's log files a timestamped directory and link the newest as `current` |
| `resources.limits` | object | 4 CPUs, 4Gi | Resource limits (CPU, memory, hugepages); `cpu` and `memory` are required |
| `resources.requests` | object | 4 CPUs, 4Gi | Resource requests (CPU, memory, hugepages); `cpu` and `memory` are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | object | `{}` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |
| `topologySpreadConstraints` | list | `[]` | Topology spread constraints for pod assignment |
| `priorityClassName` | string | `""` | Priority class assigned to the pod |
| `config.du-config.yml` | string | See `values.yaml` | DU configuration file |
| `o1Config.o1-config.xml` | string | See `values-o1.yaml` | ManagedElement template served by the netconf-server (replaces `config` in O1 mode) |

[`values.yaml`](values.yaml) lists every parameter. The `o1.*` keys and `o1Config` are absent from
`values.yaml`: O1 is off unless you install with `-f values-o1.yaml`, whose defaults the `o1.*`
rows give.

### DU Configuration

The DU configuration file is `config.du-config.yml` in `values.yaml`. All its options are in
the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

The default config is a starting point, not a working deployment: `f1ap.addrs` is `127.0.10.1`,
the radio is a USRP B200 (`ru_sdr`), and the cell is band 78 at 20 MHz. Set `f1ap.addrs` to the
CU's F1-C Service, and the radio and cell to match your hardware.

The Service is named `<CU fullname>-f1c` (`<CU-CP fullname>-f1c` for a CU-CP). The fullname is the
release name plus the chart name, unless the release name already contains the chart name, and
`fullnameOverride` replaces it:

| CU install | F1-C Service |
|---|---|
| `helm install my-cu ocudu/ocudu-cu` | `my-cu-ocudu-cu-f1c` |
| `helm install ocudu-cu ocudu/ocudu-cu` | `ocudu-cu-f1c` |
| `helm install my-cu ocudu/ocudu-cu --set fullnameOverride=cu` | `cu-f1c` |

To read the name from the cluster:

```bash
kubectl get svc -n <namespace> -l app.kubernetes.io/instance=<cu-release>,app.kubernetes.io/component=f1c
```

### F1 bind addresses

The chart does not replace any F1 address, with or without `hostNetwork`. The entrypoint only
fills in the VF, its MAC, the EAL CPUs and the log paths. `f1ap.addrs` is the CU's address, which
you set. `f1ap.bind_addrs` and `f1u.socket[].bind_addr` stay `127.0.10.2`, as in the default
config. That is the pod's or the node's loopback, so the
DU cannot reach a CU in another pod. Set them in the config:

- F1-C: `f1ap.bind_addrs: 0.0.0.0`.
- F1-U: the DU sends its bind address to the CU (`ext_addr: auto`), so `0.0.0.0` is not enough.
  With `hostNetwork`, use the node address. On the pod network the chart cannot fill in the
  pod IP yet (the CU charts do this for N2 and N3 only), so there is no value to put here.

## Features

The guides are in the [documentation index](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/README.md).

| Feature | Supported | DU specifics |
|---------|:---------:|--------------|
| [IPsec](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/ipsec.md) | yes | Protects F1-C and F1-U, and E2 with `ipsec.protectE2`; no Xn, and no `protectN2` / `protectN3`. Config key `config.du-config.yml`, sections `f1ap` and `f1u` (flat). Turn `f1cService` and `f1uService` off and move F1-U off UDP 2152. Not with O1 |
| [O1](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/o1.md) | yes | Serves `GNBDUFunction`; config file `du-config.yml`. Off in `values.yaml`; install with `-f values-o1.yaml` |
| [Security](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md) | yes | Non-root, `SYS_NICE` and `IPC_LOCK` on `odu`; needs the Privileged level, and `usb.enabled` needs `privileged: true`. No `PERFMON` by default. Read-only root: `odu` writes only to `/tmp`, `/run/ocudu` (DPDK) and `persistence.mountPath` |
| [Operations](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/operations.md) | yes | Default 4 CPU / 4Gi, `Recreate` strategy, startup probe with a 180s budget, PodDisruptionBudget with `minAvailable: 0`, init process `catatonit` |
| [Storage](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/storage.md) | yes | Persistence off by default, `preserveOldLogs` on and applied with or without persistence. `values-o1.yaml` turns persistence on as a `hostPath`, so its directory must be owned by uid 1000 on the node. A DU pinned to its fronthaul NIC is tied to that node anyway |
| [Network modes](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/network-modes.md) | yes | CNI with SR-IOV by default; host networking needs `sriovConfig.enabled: false`, a privileged container for DPDK, and `network_interface` set by hand in `ru_ofh` |
| [NetworkPolicy](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/networkpolicy.md) | yes | Keys `cu`, `ric`, `monitoring`, `custom`; `cu` names all three CU charts. No `fiveGCore`, `xn` or `management` |
| [SR-IOV setup](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/sriov-setup.md) | yes | Only for Open Fronthaul with DPDK (`ru_ofh` and `hal`): the VF must be bound to `vfio-pci`, and `hal.eal_args` needs an `@(...)` CPU list. An SDR or `ru_dummy` DU sets `sriovConfig.enabled: false` |
| [Hugepages](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/hugepages.md) | yes | Only for Open Fronthaul with DPDK; name `hugepages-1Gi` or `hugepages-2Mi` under `resources`. The default SDR config needs none |

## Common Configuration Examples

### Open Fronthaul with an SR-IOV VF and DPDK

```yaml
# chart: ocudu-du
sriovConfig:
  enabled: true
  extendedResourceName: intel.com/intel_sriov_dpdk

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
  du-config.yml: |-
    f1ap:
      addrs: <CU F1-C Service>
      bind_addrs: 0.0.0.0
    # f1u.socket[].bind_addr must be the pod's address; see "F1 bind addresses"
    hal:
      eal_args: "--lcores (0-1)@(0-11)"
    ru_ofh:
      cells:
        - network_interface: 0000:00:00.0
          du_mac_addr: 00:00:00:00:00:00
          ru_mac_addr: <RU MAC>
    # ...cell_cfg, log ...
```

With `hostNetwork: false` the entrypoint fills in what only the pod knows: the VF's PCI address
as `network_interface`, its MAC as `du_mac_addr`, and the container's CPUs inside `@(...)` in
`hal.eal_args`. An `ru_ofh` section with an SR-IOV VF and no `hal` section is refused at
startup. Do not list the SR-IOV resource under `resources`: the chart adds it.

### Network USRP radio

A USRP on the network (X300 here) works with the chart as it is and needs no `privileged`.

```yaml
# chart: ocudu-du
image:
  repository: registry.gitlab.com/ocudu/ocudu/images/du-uhd

sriovConfig:
  enabled: false

network:
  hostNetwork: true   # jumbo frames and no NAT; on the pod network UHD is limited to 1472-byte frames

config:
  du-config.yml: |-
    f1ap:
      addrs: <CU F1-C address>
      bind_addrs: 0.0.0.0
    f1u:
      socket:
        - bind_addr: <node address>   # hostNetwork: the node address; see "F1 bind addresses"
    ru_sdr:
      device_driver: uhd
      device_args: type=x300,addr=<USRP IP>,master_clock_rate=184.32e6,send_frame_size=8000,recv_frame_size=8000
      srate: 23.04
      otw_format: sc16   # sc12 is B2xx only
      tx_gain: 25        # X300 range is 0-31.5 dB; the default config's 80 is rejected
      rx_gain: 20
    # ...cell_cfg, log ...
```

- With `hostNetwork`, a `127.0.10.x` address in `f1ap` is the node's own loopback, not the CU.
- A USB USRP (B2xx) does not work this way: the DU container has no USB device. It needs
  `usb.enabled`; see [USRP B2xx on USB](#usrp-b2xx-on-usb).

### Without a radio (`ru_dummy`)

```yaml
# chart: ocudu-du
sriovConfig:
  enabled: false

config:
  du-config.yml: |-
    f1ap:
      addrs: <CU F1-C Service>
      bind_addrs: 0.0.0.0
    # f1u.socket[].bind_addr must be the pod's address; see "F1 bind addresses"
    ru_dummy:
      dl_processing_delay: 1
    cell_cfg:
      dl_arfcn: 632628
      band: 78
      channel_bandwidth_MHz: 20
      common_scs: 30
      plmn: "00101"
      tac: 7
      pci: 1
```

### USRP B2xx on USB

```yaml
# chart: ocudu-du
image:
  repository: registry.gitlab.com/ocudu/ocudu/images/du-uhd
sriovConfig:
  enabled: false
usb:
  enabled: true
securityContext:
  privileged: true
nodeSelector:
  <label>: <value>   # a label set on the node the radio is plugged into
```

The mount is the USB bus of whichever node runs the pod, so pin the pod to the node with
the radio. The default `config` already drives a B200 through `ru_sdr`. The node needs
UHD's udev rule (`uhd-usrp.rules`), so that uid 1000 can open the device, and a USB 3
port: `odu` refuses a B2xx on USB 2. The namespace must enforce the Privileged Pod
Security level, as for every chart (see the
[security guide](https://gitlab.com/ocudu/ocudu_elements/ocudu_helm/-/blob/main/docs/security.md#pod-security-standards)).

### Metrics for the grafana-ocudu chart

The DU reports metrics per layer. `config.du-config.yml` lists every `metrics.layers` switch it
accepts with its default; set a switch to `true` to report that layer. For what each one
reports, see the [OCUDU Configuration Reference](https://docs.ocudu.org/user_manual/config_reference/).

To send the metrics to Grafana, enable `metricsService`, JSON metrics and the remote control
server, and add `PERFMON` for the power metric:

```yaml
# chart: ocudu-du
metricsService:
  enabled: true
securityContext:
  capabilities:
    add: [SYS_NICE, IPC_LOCK, PERFMON]   # list replaces the default: keep SYS_NICE and IPC_LOCK
config:
  du-config.yml: |-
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
