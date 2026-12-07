# RU Emulator

![PoC/Demo](https://img.shields.io/badge/status-PoC%2FDemo-yellow)

A Helm chart for deploying the OCUDU Radio Unit (O-RU) emulator

> **⚠️ PoC/Demo Chart - Not Production Ready**
>
> This chart is intended for **development, testing, and demonstration purposes only**.
> It has not been hardened for production use. Use in production environments at your own risk.

## Overview

This chart deploys an O-RU (Open Radio Unit) emulator that communicates with DU units via the OpenFronthaul protocol. It simulates a real Radio Unit for testing and development purposes.

> **ℹ️ Image source**: The chart defaults to the OCUDU `ru-emulator-dpdk` image, which ships the `ru_emulator` binary.

**Capabilities**:
- OpenFronthaul protocol support
- DPDK-based high-performance packet processing
- Multiple cell configuration
- VLAN tagging support

## Prerequisites

Before installing, ensure your environment meets these requirements:

1. **Container Image**: the chart defaults to the OCUDU image which already ships `/usr/local/bin/ru_emulator`. Override `image.repository` only if using a different build.
2. **Kubernetes**: >= 1.24.0
3. **Network Configuration** (choose one):
   - **SR-IOV mode** (default): SR-IOV device plugin with a pool of DPDK-capable VFs (`sriovConfig.extendedResourceName`), 1Gi hugepages and the static CPU manager policy
   - **hostNetwork mode**: Physical network interface for OpenFronthaul communication; runs as root and privileged
4. **Non-root prerequisites** (for the default minimum-privilege securityContext):
   - Image has file caps on the binary: `setcap cap_sys_nice,cap_ipc_lock+p /usr/local/bin/ru_emulator` (OCUDU images include this by default)
   - Node's containerd has `device_ownership_from_security_context = true`
   - If either condition isn't met, override `securityContext` (run as root / broader caps) or add the prerequisites to your cluster
5. **Node Selection**: Use `nodeSelector` to target nodes with appropriate hardware
   - For SR-IOV: Nodes must have SR-IOV-capable NICs with VFs configured

## Installing the Chart

**Basic installation**:

**From OCI registry**:
```bash
helm install ru-emulator oci://registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ru-emulator --version 2.5.1
```

**From local chart**:
```bash
cd charts/ru_emulator
helm install ru-emulator ./
```

**With custom configuration**:
```bash
helm install ru-emulator ./ -f my-values.yaml
```

## Verifying Installation

Check deployment status:
```bash
# Check pod status
kubectl get pods -l app.kubernetes.io/name=ru-emulator

# View logs
kubectl logs -l app.kubernetes.io/name=ru-emulator

# Check network configuration
kubectl exec -it <pod-name> -- ip addr show
```

## Uninstalling the Chart

```bash
helm uninstall ru-emulator
```

The command removes all Kubernetes components associated with the chart.

## Log Persistence

The RU emulator writes its log to `config.log.filename` (`/var/log/ocudu/ru_em.log`). By default that directory is an `emptyDir`; set `persistence.enabled` to keep it on a PVC or a hostPath. With `preserveOldLogs: true` (default), each start writes to a new `<timestamp>/` folder in that directory, linked as `current`, together with the console output in `ru_emulator.stdout`.

The root filesystem is read-only, so the log must lie under `persistence.mountPath`, `/run/ocudu` or `/tmp`; rendering fails otherwise. With `persistence.enabled`, it must lie under `persistence.mountPath`. With the default non-root security context, a hostPath directory must be writable by uid 1000.

Example (hostPath):
```yaml
# chart: ru_emulator
persistence:
  enabled: true
  type: hostPath
  hostPath:
    path: /mnt/debugging-logs
```

If `preserveOldLogs` is `false`, logs are truncated at start.

## Configuration

### Key Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `image.repository` | string | `"registry.gitlab.com/ocudu/ocudu/images/ru-emulator-dpdk"` | Container image repository (OCUDU image ships `ru_emulator`) |
| `image.tag` | string | `"ubuntu-24.04-avx512-latest"` | Image tag |
| `image.pullPolicy` | string | `"Always"` | Image pull policy |
| `extraLabels` | object | `{}` | Extra labels applied to the Deployment and Pod template |
| `network.hostNetwork` | bool | `false` | Enable host network (set to `true` for hostNetwork mode); needs `sriovConfig.enabled: false` |
| `serviceAccount.annotations` | object | `{}` | Annotations for the pod's ServiceAccount; no token is mounted |
| `podSecurityContext.runAsNonRoot` | bool | `true` | Run as non-root (uid 1000); needs the image + containerd prerequisites in the Prerequisites section |
| `podSecurityContext.seccompProfile.type` | string | `"RuntimeDefault"` | Seccomp profile of the pod |
| `securityContext.privileged` | bool | `false` | Privileged mode — disabled by default; override for hostNetwork+igb_uio fallback |
| `securityContext.readOnlyRootFilesystem` | bool | `true` | Read-only root; `/tmp` and `/run/ocudu` are `emptyDir` volumes |
| `securityContext.capabilities.add` | list | `[SYS_NICE, IPC_LOCK]` | Minimum caps for DPDK + RT scheduling (empirically verified) |
| `initCommand` | list | `[/usr/bin/catatonit, -g, --]` | Init process run as container PID 1 |
| `startupProbe`, `livenessProbe`, `readinessProbe` | object | enabled | `pgrep ru_emulator`; the startup probe gates the other two |
| `sriovConfig.enabled` | bool | `true` | Enable SR-IOV device plugin integration |
| `sriovConfig.extendedResourceName` | string | `"intel.com/intel_sriov_dpdk"` | SR-IOV resource name from device plugin |
| `sriovConfig.vfCount` | int | `1` | Number of SR-IOV VFs to request |
| `config.dpdk.eal_args` | string | `"--lcores (0-1)@(0-3)"` | DPDK EAL arguments; required in SR-IOV mode |
| `config.ru_emu.cells` | list | See values.yaml | Cell configuration (interfaces, MAC addresses, VLAN); every emulator option is passed through |
| `config.log.filename` | string | `"/var/log/ocudu/ru_em.log"` | Log file path inside the container |
| `persistence.enabled` | bool | `false` | Enable persistent storage for logs; an `emptyDir` otherwise |
| `persistence.type` | string | `"pvc"` | Storage type: `pvc` or `hostPath` |
| `persistence.emptyDir.sizeLimit` | string | `"1Gi"` | Size limit of the log `emptyDir` when persistence is disabled; empty for no limit |
| `persistence.mountPath` | string | `"/var/log/ocudu"` | Mount path for logs in the container; not `/tmp` or `/run/ocudu` |
| `persistence.preserveOldLogs` | bool | `true` | Write each run to a new timestamped folder if true |
| `replicaCount` | int | `1` | Number of emulated RU instances |
| `deploymentStrategy` | object | `{type: Recreate}` | Deployment update strategy |
| `resources` | object | 4 CPUs, 4Gi, 2Gi `hugepages-1Gi` | CPU/memory limits and requests; cpu and memory are required |
| `nodeSelector` | object | `{}` | Node selector for pod assignment |
| `tolerations` | list | `[]` | Tolerations for pod assignment |
| `affinity` | object | `{}` | Affinity rules for pod assignment |

### Complete Parameter List

For the full list of available parameters, see [`values.yaml`](values.yaml).

## Common Configuration Examples

### hostNetwork Mode (Testing/Development — fallback)

Use this when you don't have the SR-IOV Device Plugin installed in your cluster. Without a `dpdk` section the emulator uses raw sockets, so it runs as root. Remove the default `dpdk` section and hugepages, and override the chart's non-root default:

```yaml
# chart: ru_emulator
# Image defaults to OCUDU; override image.repository only if using a different build.

network:
  hostNetwork: true

sriovConfig:
  enabled: false

config:
  dpdk: null
  ru_emu:
    cells:
    - bandwidth: 100
      network_interface: enp1s0f0  # Physical interface name
      ru_mac_addr: 50:7c:6f:45:44:33
      du_mac_addr: 00:11:22:33:44:00
      vlan_tag: 6

replicaCount: 1

podSecurityContext:
  runAsNonRoot: false
  runAsUser: 0
  runAsGroup: 0
securityContext:
  privileged: true
  capabilities:
    add: ["SYS_NICE", "NET_ADMIN"]

resources:
  limits:
    cpu: 4
    memory: 4Gi
    hugepages-1Gi: null
  requests:
    cpu: 4
    memory: 4Gi
    hugepages-1Gi: null

nodeSelector:
  kubernetes.io/hostname: worker-node-1
```

### SR-IOV Mode (default)

The chart's defaults run this mode. A values file mainly needs the device-plugin pool, the
MAC addresses and the VLAN; the example below shows the related defaults for reference.

```yaml
# chart: ru_emulator
# Image defaults to OCUDU; override image.repository only if using a different build.

network:
  hostNetwork: false

sriovConfig:
  enabled: true
  extendedResourceName: "intel.com/oru"   # adjust to your device-plugin pool
  vfCount: 1

config:
  dpdk:
    eal_args: "--lcores (0-1)@(0-3)"   # entrypoint substitutes the pod's CPUs
  ru_emu:
    cells:
    - bandwidth: 100
      network_interface: auto     # entrypoint substitutes the allocated VF BDF
      ru_mac_addr: 50:7c:6f:45:44:33
      du_mac_addr: 50:7c:6f:45:44:34
      vlan_tag: 6

# Minimum-privilege security context (chart default — shown for reference).
# Requires image with setcap cap_sys_nice,cap_ipc_lock+p /usr/local/bin/ru_emulator
# and node containerd with device_ownership_from_security_context = true.
podSecurityContext:
  runAsNonRoot: true
  runAsUser: 1000
  runAsGroup: 1000
  fsGroup: 1000

securityContext:
  allowPrivilegeEscalation: true   # required for file caps on execve
  privileged: false
  capabilities:
    drop: ["ALL"]
    add:
      - SYS_NICE
      - IPC_LOCK

resources:
  limits:
    cpu: 4
    memory: 4Gi
    hugepages-1Gi: 2Gi
  requests:
    cpu: 4
    memory: 4Gi
    hugepages-1Gi: 2Gi

nodeSelector:
  kubernetes.io/hostname: worker-node-1
```

## Architecture & Design

### Network Modes

The RU emulator supports two deployment modes:

**1. SR-IOV Mode (default)**
- `network.hostNetwork: false`
- `sriovConfig.enabled: true`
- Uses SR-IOV Virtual Functions (VFs)
- Reduced privileges (no privileged mode needed)
- Better isolation and security
- Requires SR-IOV device plugin in cluster

**2. hostNetwork Mode (Testing/Development)**
- `network.hostNetwork: true`
- `sriovConfig.enabled: false`
- Direct access to physical network interfaces
- Requires `privileged: true` and root
- Simpler setup, suitable for testing

### How SR-IOV Auto-Detection Works

When SR-IOV is enabled, the entrypoint script automatically:

1. **Detects VF PCI Address**: Reads from environment variable set by SR-IOV device plugin
   - Example: `PCIDEVICE_INTEL_COM_INTEL_SRIOV_NETDEVICE=0000:01:10.0`
2. **Pins DPDK Cores**: Rewrites the CPU list in `dpdk.eal_args` to the pod's CPUs; needs exclusive CPUs (Guaranteed QoS with an integer CPU count, static CPU manager policy)
3. **Extracts MAC Address**: Reads the VF's MAC from sysfs or the PF's `ip link`, with `dmesg` as a last resort
4. **Updates Configuration**: Replaces `network_interface` and `ru_mac_addr` of the first cell
5. **Launches Emulator**: Starts with auto-configured network settings

This eliminates manual configuration of PCI addresses and MAC addresses.

### Why These Capabilities

**SR-IOV Mode (default security context)** — minimum set:
- `SYS_NICE`: `SCHED_FIFO` on DPDK timing / tx-rx threads
- `IPC_LOCK`: DMA memory DPDK pins through VFIO, which otherwise counts against the locked-memory limit

The image sets both as permitted-only file capabilities; the binary starts with whichever of
them the container grants and raises them at startup. Older images set the effective bit
(`getcap` shows `=ep`) and do not start unless the container has both.

Device access (VFIO group node permissions) is handled by containerd's
`device_ownership_from_security_context = true` flag, not by a capability. The
older `SYS_ADMIN`/`SYS_RAWIO`/`NET_RAW` additions are not required with
vfio-pci + IOMMU + that containerd flag; they were removed in chart 2.4.0.

**hostNetwork Mode (fallback)**: `privileged: true` still needed for direct
hardware access when SR-IOV isn't available. Only use for local testing.

## License

BSD 3-Clause Open MPI variant - See LICENSE file for details
