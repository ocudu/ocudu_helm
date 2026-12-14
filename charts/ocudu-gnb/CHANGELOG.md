# Changelog

## Unreleased

## 4.0.0 (2026-12-14)

### Added

- `o1.ru`: an O-RAN M-Plane session from the o1 adapter to an O-RU, off by default. The adapter connects to the O-RU's NETCONF server, keeps its supervision watchdog fed, and raises the O-RU's faults as alarms over VES. With `o1.ru.provision` it configures the O-RU on every connect and activates the carriers once sync-state is `LOCKED`. Rendering fails when `o1.ru.enabled` is set without `o1.enable_ocudu_o1`, without `host`, `username` or `passwordSecret`, without `knownHostsSecret` unless `o1.ru.insecure` accepts any O-RU host key (lab use only), with an `o1.ru.insecure` that is not a boolean, or with a `role` other than `sudo` or `hybrid-odu`. Needs the o1-adapter image `20261201_3d2ab11a` or later. See *O-RU M-Plane session* in `docs/o1.md`
- `o1.ves.caSecret`: a Secret with the VES collector's CA in `ca.crt`, mounted into the o1 adapter, and `o1.ves.insecure` to accept any collector certificate (lab use only). See *Verifying the VES collector* in `docs/o1.md`
- `o1.registration`, `o1.oamPort` and `o1.sourceName`: the o1 adapter sends a PNF registration to the VES collector when it starts, so the SMO mounts the NETCONF server at `o1.oamIpv4Address` and `o1.oamPort` (`o1.o1Port` when empty; an integer from 1 to 65535, used only with `o1.registration`), under `o1.sourceName` (the release's full name when empty). Off by default. It needs `o1.netconfServer.ssh.username` and an IPv4 `o1.oamIpv4Address`. Needs an o1-adapter image with `--oam_port`, `--source_name` and `--registration` as a flag. The event carries the NETCONF password. See `docs/o1.md`
- `ipsec.protectE2`: carry E2 in a tunnel as well, to a RIC-side peer that runs its own IKEv2 endpoint. Add the RIC as a peer with a connection for E2, and point `e2.addrs` and `e2.bind_addrs` at its protected addresses. The `e2` section is then checked like the other protected sections, with a bind address required, and `ipsec.protectE2` is refused without `ipsec.enabled`. Off by default. See `docs/ipsec.md`
- `networkPolicy.egress.ric`: an egress rule to the near-RT RIC, off by default. It allows SCTP `port` (36421), or only the IKE ports with `ipsec.protectE2`
- `networkPolicy.ingress.ric`: IKE from the near-RT RIC, off by default and rendered only with `ipsec.protectE2`, so the RIC can start the E2 tunnel too
- `startupProbe` (`pgrep gnb`, 180s budget by default), which gates the liveness and readiness probes
- `topologySpreadConstraints` and `priorityClassName`
- With a read-only root and O1 off, rendering fails when `log.filename`, `trace.filename` or a pcap path in `config` lies outside `/tmp`, `/run/ocudu` and `persistence.mountPath`, the only writable directories
- With a read-only root and O1 off, rendering fails when a `*filename` key under `log`, `trace` or `pcap` in `config` lies outside `/tmp`, `/run/ocudu` and `persistence.mountPath`, the only writable directories
- `o1.netconfServer.persistence`: the running config set over NETCONF survives pod restarts in a PersistentVolumeClaim, on in `values-o1.yaml`; every helm upgrade starts from `o1Config` again and restarts the pod. Needs a StorageClass
- A nightly pipeline runs the workload tests of the CNTi Test Suite against the chart, with the same setup as the essential tests, except `privilege_escalation`, which the file capabilities always fail, `service_discovery`, as the gNB serves no port by default, and `pod_dns_error`, whose DNS fault cannot be injected into a read-only root filesystem. The README shows the result as a second badge

### Changed

- **`values-o1.yaml` no longer sets the VES login to `sample1`/`sample1`**, the ONAP VES collector's lab login. Set `o1.ves.username`, and `o1.ves.password` or `o1.ves.passwordSecret`: rendering with O1 now also fails when `o1.ves.username` is empty. For the collector in `onap-smo-lite`, set `sample1`/`sample1` explicitly
- `o1.netconfServer.fileLog`: the netconf-server lines are prefixed with an ISO 8601 timestamp with its UTC offset, `[2026-12-10T13:28:09+00:00]`, instead of `[2026-12-10 13:28:09]`, as O-RAN WG11 security logs require. Update any log parser that matches the old format
- The o1 adapter gets `--source_name` whenever O1 is enabled, so the `sourceName` of its alarms and state-change events changes from `ocududu` to `o1.sourceName`, or the release's full name when it is empty
- `values.yaml` and `values-o1.yaml`: the remote control server binds to `127.0.0.1` instead of `0.0.0.0` when enabled, so only the pod can reach it (with `network.hostNetwork: true`, also the node and its host-network pods). It has no authentication or TLS and can stop the gNB. To serve `metricsService` (`grafana-ocudu`), set `bind_addr: 0.0.0.0` as the README's metrics example does
- `values-o1.yaml`: `o1.log_level` defaults to `INFO` instead of `DEBUG`. At `DEBUG` the o1 adapter logs the full NETCONF config and every config diff. Set `o1.log_level: DEBUG` to get the old output back when troubleshooting
- The o1 adapter reads the VES collector password from a Secret, mounted at `/etc/ves-password` and passed with `--ves_password_file`, instead of `--ves_password` on its command line, where every user on the node could read it with `ps`. New `o1.ves.passwordSecret` names an existing Secret with key `password`. Without it the chart renders `o1.ves.password` into its own Secret, `<fullname>-ves-credentials`. Rendering fails with O1 enabled when both are empty. A changed `o1.ves.password` no longer restarts the pod by itself; run `kubectl rollout restart`.
- The o1 adapter verifies the netconf-server's SSH host key by default. With `o1.netconfServer.ssh.hostKeySecret` over SSH, it checks the key against the Secret's `known_hosts`; for older adapter images, the chart also sets `LOGNAME=o1-adapter` and passes the deprecated `--netconf_hostkey_verify`. With TLS, neither SSH host-key flag is passed. Without the Secret, the chart starts the adapter with `--netconf_no_hostkey_verify`, because the server generates its key at start. Newer adapters set `LOGNAME` themselves and enable host key verification by default. `values-o1.yaml` bumps the o1-adapter image to `20261201_3d2ab11a`, which has `--netconf_no_hostkey_verify`
- With `o1.ves.scheme: https`, the o1 adapter verifies the VES collector's certificate against the system CA store in its image, so it rejects a self-signed collector. Set `o1.ves.caSecret`, or `o1.ves.insecure` for a lab collector
- `values-o1.yaml`: the NETCONF SSH user no longer has the fixed password `netconf`. Without `o1.netconfServer.ssh.password` or `passwordSecret`, the chart generates a random password into its Secret on install and keeps it on upgrade. Clients that log in as `netconf`/`netconf` must read the password from the Secret, or set `password` or `passwordSecret`
- The o1 adapter logs in as `o1.netconfServer.ssh.username` with the password from the same Secret, instead of its built-in `root`/`root`. The Secret is mounted into the adapter and read with `--netconf_password_file`, so the password is not on its command line; `values-o1.yaml` bumps the o1-adapter image to `20261111_85ef11aa`, which has that flag. `values.yaml` also defaults `username` to `netconf`. `username` is now required unless `o1.netconfServer.tls.enabled` is true, and rendering fails without it. A `passwordSecret` must hold the cleartext password, not a crypt hash, because the adapter logs in with it, and the password must not start with `$`, which the netconf-server image takes as a crypt hash. Rendering fails when `o1.netconfServer.ssh.password` starts with `$`
- Default image tag `ubuntu-24.04-avx512-latest` with `image.pullPolicy: Always`; it moves to each nightly build, while dated tags are pruned from the registry
- **`persistence.enabled` now defaults to `false`** and `persistence.type` to `pvc`: logs go to an `emptyDir`. The `hostPath` default failed on a fresh node, where the directory is created as root and the non-root gNB cannot write to it
- `readinessProbe`: `initialDelaySeconds` 15 → `0`, `timeoutSeconds` 1 → `3`, `failureThreshold` 30 → `6`, as in the CU and DU charts
- The pod runs with the container runtime's default seccomp profile (`podSecurityContext.seccompProfile.type: RuntimeDefault`)
- `values-o1.yaml`: bump the netconf-server image to `20261106_74b23eb8` and the o1-adapter image to `20261105_649984ac`. The old netconf-server image has no `enable_app_usage` leaf in its YANG, so it rejected the O1 config and started with an empty datastore
- `metrics.layers.enable_app_usage` defaults to `true`. It reports CPU, memory, power and buffer-pool metrics once `metrics.enable_json` or `metrics.enable_log` is on. If you override `config.gnb-config.yml`, add `enable_app_usage: true` under `metrics.layers` to get it
- The default config lists every `metrics.layers` switch with its default and links the OCUDU Configuration Reference, so you can see where to turn on each metric. The README has a metrics section that shows how to send metrics to the `grafana-ocudu` chart
- The gNB container runs with `readOnlyRootFilesystem: true` and an `emptyDir` at `/tmp`; DPDK keeps its runtime files in `/run/ocudu`. Set `securityContext.readOnlyRootFilesystem: false` to restore the old behavior
- Default `config`: every pcap writes to `persistence.mountPath`
- ConfigMaps, including the IPsec one, are immutable and their names end in a hash of their data, so a config change creates a new ConfigMap and rolls the pod, also in O1 mode, and a live edit is rejected. Roll back with `helm rollback`; `configmap.*.nameOverride` keeps a fixed, mutable ConfigMap
- `values-o1.yaml`: bump the netconf-server image to `20261201_602979a6`, which saves and loads the running config for `o1.netconfServer.persistence`. With TLS, the self-signed client cert now has `CN=o1-admin` instead of `root`, and only that CN gets full NACM access: `root` is no longer the NACM recovery user. Reissue an operator-provided `client.crt` with `CN=o1-admin`, or the o1 adapter's writes fail with `access-denied`. See `docs/o1.md`
- `values-o1.yaml`: `o1Config` sets `enable_json`, `enable_log` and `layers/enable_app_usage` under `ocudu_metrics_extensions` on the `GNBCUCPFunction` instead of the `GNBDUFunction`. The netconf-server `20261201_602979a6` accepts the metrics keys the gNB reads once only on the CU-CP when one is present, and refuses to load the old config. Move them in your own `o1Config` too. `enable_json` is now `false`, as in ocudu-du: since the remote control server is off, the gNB exited at startup with `Invalid remote server gateway for sending JSON metrics`
- `PERFMON` is no longer in the default `securityContext.capabilities.add` or in `values-o1.yaml`, as it is on kubescape's insecure-capability list. Add it back to read the power metric
- Default `config` and `values-o1.yaml`: `metrics.layers.enable_app_usage` is off; turn it on together with `PERFMON` for the power metric
- `values-o1.yaml`: the remote control server is off
- Services set `ipFamilyPolicy: PreferDualStack` (`network.ipFamilyPolicy`), so they get both address families on a dual-stack cluster and one on a single-stack cluster. The IPsec Service is unchanged; `""` restores the cluster default
- The chart's `docs/` folder is removed. The guides for IPsec, O1, security, operations, storage, networking, SR-IOV and hugepages now cover every RAN chart and live in `docs/` at the repository root. The README follows the layout of the other charts, with a Features table that links each guide, and the links in `values.yaml`, `values-o1.yaml` and `ci/lint-values-ipsec.yaml` point at them

### Fixed

- The default `config` no longer sets `prach_frequency_start: 0`. gNB builds from 2026-12-09 on reserve a PRACH guardband and reject a PRACH that overlaps the PUCCH resources, so the default config failed with `Invalid configuration DU cell detected` and the pod crash-looped. The gNB now places the PRACH itself
- Service names fit in 63 characters: the fullname is cut before the suffix (`-o1`, `-metrics` and `-lb`) is added, not after. A fullname longer than 55 characters gave Services that Kubernetes rejects. The IPsec headless Service keeps its `-ipsec` suffix the same way; from a 58-character fullname on, the suffix was cut short, and from 62 characters on, dropped. Shorter names are unchanged
- The comment on `ipsec.certManager.enabled` said a renewed certificate needs a pod restart. The sidecar loads it without one unless `ipsec.credentialReload.enabled` is false
- The o1 adapter gets `--loglevel INFO` when `o1.log_level` is unset. Before, an O1 values file without the key passed an empty `--loglevel`
- `values-o1.yaml`: bump the o1-adapter image to `20261110_51f00a60`. The adapter runs as PID 1 and ignored SIGTERM, so every pod stop waited the full grace period for SIGKILL; it now exits on SIGTERM
- The README's link to the OCUDU Configuration Reference pointed at a page that does not exist. It now points at https://docs.ocudu.org/user_manual/config_reference/
- With `o1.netconfServer.fileLog.enabled` the netconf-server's entrypoint runs as PID 1, so it receives SIGTERM and stops in time
- A container that exits with an error now shows why: the gNB container, the O1 sidecars and the IPsec sidecar set `terminationMessagePolicy: FallbackToLogsOnError`, so the tail of the log becomes the termination message in `kubectl describe pod` and the Pod's status, without `kubectl logs --previous` (#76)
- The README's CNTi badge no longer breaks when a pipeline on main does not run this chart's CNTi job. The job publishes the badge to the project's package registry as `ocudu-gnb` (CNTi Test Suite component 1.2.0, `badge_name`), and the README shows it from there
- `replicaCount` is applied: the Deployment had no `replicas` field
- With `persistence.preserveOldLogs`, the entrypoint printed the new log directory twice
- The comments in `values.yaml` on `persistence.preserveOldLogs` ("append mode") and `sriovConfig.extendedResourceName` ("must be manually specified") described the old behavior. Each run's logs go to a new timestamped directory, only with `persistence.enabled`, and the chart adds the SR-IOV request itself
- The entrypoint stops with an error naming the program when one it needs is missing from the image, instead of starting the gNB from a partly processed config

## 3.15.0 (2026-10-19)

### Added

- `ipsec`: optional strongSwan sidecar protecting Xn-C and Xn-U with IKEv2 and tunnel-mode ESP. One daemon per pod, one IKE association per peer under `ipsec.peers`, and one child association per interface under `ipsec.connections`, each on its own XFRM interface and protected address, so two gNBs stay separate tunnel endpoints even on one node. Off by default. It brings a headless service for the peer to resolve, a NetworkPolicy that allows the peer the tunnel and nothing else, render-time guards that refuse any configuration that would run unprotected, and an optional cert-manager `Certificate`. Requires Kubernetes 1.29 or newer, `network.hostNetwork: false`, and a node whose kernel provides XFRM interfaces and ESP to an unprivileged container. See `docs/ipsec.md`

- Xn is the only interface this chart can protect. F1-C, F1-U and E1 are in-process connectors in a monolithic gNB, with no sockets to intercept; N2 and N3 reach a core that does not terminate IKEv2, so they need a security gateway in front of the core rather than a tunnel from this pod
- `networkPolicy.ingress.xn` and `networkPolicy.egress.xn`: allow an Xn peer. Off by default, because a rule for a peer that does not exist opens a port for nothing. With IPsec on they open the tunnel and nothing else; with it off they open Xn-C on SCTP 38422 and Xn-U on `xnuPort`
- `ipsec.allowXnuOnCorePort`: the chart refuses to render while a protected Xn-U sits on the core's GTP-U port, because the rule the policy has to open for the core would also permit plaintext Xn-U to the peer's pod address. Xn-U's port is configurable, so move it on both ends rather than open this
- `networkPolicy.egress.dnsTo`: choose where the cluster DNS is. The rule named the cluster DNS pods and nothing else, which matches nothing on a CNI that applies policy to the service address — there every name lookup failed, and anything resolving a name at startup never started. Set it to `[]` to allow port 53 to any destination instead

## 3.14.0 (2026-10-19)

### Changed

- Default `resources` to 4 CPUs and 4Gi in both requests and limits; OCUDU allocates a 2 GiB buffer pool at startup
- Default `config`: a 20 MHz cell instead of 100 MHz

## 3.13.0 (2026-10-16)

### Changed

- The gNB pod always runs as the chart's own ServiceAccount, named after the release, with **no token mounted** (`automountServiceAccountToken: false` on the ServiceAccount and the pod spec) and **no Role or RoleBinding**: nothing in the pod uses the Kubernetes API (CNTi `service_account_mapping` and `dedicated_service_account`, CIS 5.1.5 and 5.1.6)

### Removed

- `serviceAccount.create`, `serviceAccount.name` and `serviceAccount.automountServiceAccountToken`, and the whole `rbac` block (`rbac.create`, `rbac.extraRules`) with the Role and RoleBinding templates: the Role granted `configmaps` and `pods` access that nothing in the pod used. `serviceAccount.annotations` stays. A sidecar that needs the API is a chart change, not a value.

## 3.12.4 (2026-10-16)

### Added

- Optional NETCONF SSH user with password authentication for clients that
  only implement the SSH `password` method.
  `o1.netconfServer.ssh.{username,passwordSecret,password}` keeps an empty
  username for the old behavior; the password lives only in a Secret — an
  operator-provided one via `passwordSecret`, or a chart-created one from
  `password` (dev/test) — and the chart maps
  `NETCONF_SSH_USERNAME`/`NETCONF_SSH_PASSWORD` onto the netconf-server
  container for the image's `setup_ssh_user.sh` to create the user and its
  NACM grant. Requires a netconf-server image with the env-var support (the
  `values-o1.yaml` pin has it); see `docs/o1.md`.

### Changed

- `values-o1.yaml`: bump the netconf-server image to `20261014_39618f9e`,
  the nightly with the `setup_ssh_user.sh` env-var support

## 3.12.3 (2026-10-11)

### Changed

- README, `docs/security.md`, `values.yaml` and `values-o1.yaml`: describe the permitted-only file capabilities (`+p`) of current images; `gnb` starts with any subset of them

## 3.12.2 (2026-10-10)

### Added

- The chart pipeline runs the essential tests of the CNTi Test Suite against
  the chart in gNB test mode on a kind cluster, through the suite's GitLab
  CI/CD component. The README shows the result as a badge; the values the job
  uses live under `.gitlab/cnti/ocudu-gnb/`.

## 3.12.1 (2026-10-09)

### Changed

- Set `appVersion` to the OCUDU release `26.10`

### Fixed

- `values-o1.yaml`: the non-root netconf-server could not bind port 830; set the pod sysctl `net.ipv4.ip_unprivileged_port_start` to `0`

## 3.12.0 (2026-10-09)

### Changed

- **Breaking:** `resources.requests` and `resources.limits` must set `cpu` and `memory` (rendering fails otherwise)
- Remove `metricsService.powercap.enabled`; `PERFMON` is already in the default `securityContext`
- Update the README, `docs/security.md` and `docs/network-modes.md`: describe the required capabilities and drop the Baseline Pod Security claims
- Note in `docs/o1.md` that `hostKeySecret` needs a netconf-server image with `--ssh-hostkey-dir`

### Fixed

- `values-o1.yaml`: add `PERFMON`, which the `gnb` binary requires
- Update default image to `images/gnb-dpdk:ubuntu-24.04-avx512-20261007_2e9f5671`; the previous tag was removed from the registry
- `values-o1.yaml`: update the gNB, O1 adapter and netconf-server images and adapt `o1Config` to the current netconf YANG models
- O1 adapter no longer exits when `o1.netconfServer.ssh.hostKeySecret` is set

## 3.11.3 (2026-10-07)

### Fixed

- The entrypoint no longer takes the log directory from a `filename:` value without a directory part, such as `stdout`, `stderr` or a bare file name. Such a value made it create the timestamped log directory in the working directory, `/`, which fails when the container runs as a non-root user and `persistence.preserveOldLogs` is enabled. The first `filename:` value with a directory part is used instead, and if there is none the log path update is skipped (#73)

## 3.11.2 (2026-10-06)

### Fixed

- N3 can use an address reachable by an external UPF while the gNB stays on the
  pod network. `service.externalIPs` publishes the N2/N3 Service on routed
  addresses and `service.advertisedAddress` makes the application signal the N3
  address to the core. When empty, the advertised address continues to default
  to `service.loadBalancerIP`. The Service applies `externalTrafficPolicy` to
  external IPs as well as LoadBalancers and NodePorts.
- Enabling the N2/N3 Service without an external address no longer enables the
  external-core override with an empty `LB_IP`.

## 3.11.1 (2026-09-30)

### Fixed

- With O1 enabled, a configuration change that the O1 adapter cannot apply at runtime restarts the gNB inside the running container. The entrypoint replaced itself with the gNB, so every such change ended the container and the kubelet's restart backoff delayed the gNB longer each time. With O1 the gNB now runs as a child of the entrypoint; without O1 it still replaces it
- An O1 pod starts without restarting the gNB container. Its postStart hook waited for the O1 adapter, which the kubelet only starts once the hook has finished, so the hook failed on every first start; the entrypoint now notifies the adapter itself. The entrypoint also waits up to 120 s instead of 30 s for the O1 configuration, since the NETCONF server alone can take 30 s to load its models

## 3.11.0 (2026-09-09)

### Added

- `o1.netconfServer.ssh.hostKeySecret`: pin the netconf-server's SSH host key from a secret (`ssh_host_{ed25519,ecdsa,rsa}_key` plus the matching `known_hosts`, which the o1 adapter verifies against) instead of the key generated in its image. Empty by default

## 3.10.3 (2026-08-28)

## Fixed

- values.yaml passed -d to catatonic. Corrected to use -g. 

## 3.10.2 (2026-08-18)

### Added

- `runtimeClassName`: run the gNB pod under a specific RuntimeClass, for example the RuntimeClass generated by an OpenShift PerformanceProfile
- `EXPECTED_CPUS` is derived from `resources.requests.cpu` and passed to the entrypoint

### Fixed

- The entrypoint fails closed when it cannot determine an exclusive CPU set instead of falling back to every online CPU, and DPDK core mappings are rewritten onto the CPUs the pod actually owns. Previously an empty cgroup v2 `cpuset.cpus` could make the gNB claim all online CPUs, including reserved ones

## 3.10.1 (2026-08-06)

### Changed

- Changed the pod init from tini -s -d to catatonic -d
- Added initCommand to the values.yaml and the deployment.yaml. The default is catatonic
- Updated README.md to detail what init options are available and provide a tini example

## 3.10.0 (2026-07-30)

### Added

- `o1.o1Adapter.fileLog.{enabled,filename}`: optionally persist the o1 adapter container's stdout/stderr to a log file under `persistence.mountPath`. When enabled the container command is wrapped in a shell that tees the stream to the file (mounting the shared `ocudu-logs` volume, alongside the gnb and netconf-server logs) while still forwarding it to pod stdout so `kubectl logs` keeps working. The adapter timestamps its own lines, so they are copied verbatim

## 3.9.2 (2026-07-15)

### Fixed

- Restore timestamped log folder creation when `PRESERVE_OLD_LOGS=true`

## 3.9.1 (2026-07-14)

### Fixed

- Run `tini` as a child subreaper and process-group signal forwarder (`-s -g`) so runtime-exec'd child processes are reaped for CNTI zombie handling checks

## 3.9.0 (2026-07-09)

### Added

- `o1.netconfServer.fileLog.{enabled,filename}`: optionally persist the netconf-server container's stdout/stderr to a timestamped log file under `persistence.mountPath`. When enabled, the container command is wrapped in a shell that prefixes each line with a `[YYYY-MM-DD HH:MM:SS]` timestamp and tees it to the file (mounting the shared `ocudu-logs` volume) while still forwarding output to pod stdout so `kubectl logs` keeps working

### Changed

- `values-o1.yaml`: drop the static `<remoteAddress>` from the example `EP_F1U` O1 config

## 3.8.0 (2026-07-06)

### Added

- `o1.netconfServer.tls.clientCertSecret`: separate TLS client identity for the o1 adapter, which now connects to the netconf-server over mutual TLS (auto-generated via `emptyDir` in dev/test)

### Changed

- **Breaking:** `certSecret` now requires a companion `clientCertSecret` (rendering fails otherwise)
- bump `o1.o1Adapter.image.tag` to `20260706_bd8b634b` for NETCONF-over-TLS client support

## 3.7.5 (2026-07-01)

### Added

- `deploymentStrategy` value (defaults to `Recreate`) to control the Deployment update strategy
- `emptyDir` volume mounted at `/run/ocudu` (`OCUDU_WORK_DIR`) for the rendered runtime config, decoupled from `persistence.mountPath`
- `checksum/config` pod annotation (when O1 is disabled) to trigger a rollout when the ConfigMap changes

### Fixed

- deployment.yaml: inject the SR-IOV extended resource into both `resources.limits` and `resources.requests` instead of only the top-level `resources` block

## 3.7.4 (2026-06-10)

### Added

- `o1.netconfServer.tls.tlsNodePort`: optional fixed NodePort for the NETCONF-over-TLS endpoint (port 6513); leave empty for auto-assignment

## 3.7.3 (2026-06-03)

### Changed

- Add `PERFMON` to default securityContext capabilities to allow exec of `gnb` binary with file caps
- entrypoint.sh: use `stdbuf -oL` for line-buffered stdout

## 3.7.2 (2026-06-02)

### Added

- connection `scheme` option for VES Collector: can be `https` or `http` - before it was hardcoded in the O1 adapter to `https`

## 3.7.1 (2026-06-02)

### Added

- `emptyDir` volume mounted at `persistence.mountPath` when `persistence.enabled=false` — ensures log directory is always writable without requiring a hostPath or PVC

### Changed

- values.yaml: document that `image.tag` must be quoted in values files to avoid YAML float parsing

## 3.7.0 (2026-06-01)

### Changed
- Replace all SRS-specific references with OCUDU equivalents: `entrypoint-srsgnb.sh` → `entrypoint-ocudu-gnb.sh`, `entrypoint-volume-srsgnb` → `entrypoint-volume-ocudu-gnb`, `srs-logs` → `ocudu-logs`, `srs-o1-adapter` → `ocudu-o1-adapter`, `SRS_LOG_DIR` → `OCUDU_LOG_DIR`, `/var/log/srs` → `/var/log/ocudu`, `.srsk8s.bcn` → `.cluster.local`

## 3.6.4

### Changed
- Replace `/tmp` with `/var/log/srs` for log, PCAP, and config paths
- Save a snapshot of the final rendered config to `${SRS_LOG_DIR}/gnb-config-rendered.yaml` before exec
- Replace powercap hostPath mounts (`/sys/class/powercap`, `/sys/devices/virtual/powercap`) with `CAP_PERFMON`; the binary now reads RAPL energy via `perf_event_open()` (kernel >= 5.8, no host mounts needed)
- `metricsService.powercap.enabled` now defaults to `false` (opt-in)

## 3.6.3

### Added

- netconf-server: optional NETCONF-over-TLS endpoint on port 6513 via `o1.netconfServer.tls.enabled`
- netconf-server: optional cert Secret mount via `o1.netconfServer.tls.certSecret`; omit for auto-generated self-signed certs

## 3.6.2

### Fixed

- fixed `netconf-server` cli arguments

### Changed

- Bumped o1-adapter and netconf server images newest version
- Updated default values for O1

## 3.6.1

### Changed

- Image tag to include required changes from minimal capabilities
- Instructions to include static CPU Manager as a requirement for SRIOV Device Plugin

## 3.6.0

### Changed
- **Default securityContext tightened to minimum-privilege shape.**
  - `capabilities.drop: [ALL]` + `capabilities.add: [SYS_NICE, IPC_LOCK]` (was 5 caps added, no drop).
  - `podSecurityContext` defaults to non-root: `runAsNonRoot: true`, `runAsUser: 1000`, `runAsGroup: 1000`, `fsGroup: 1000`.
  - `allowPrivilegeEscalation: true` (required for file caps to take effect on execve).
  - **Requires image with** `setcap cap_sys_nice,cap_ipc_lock+ep /usr/local/bin/gnb` and libraries findable via `ld.so.conf` (not only `LD_LIBRARY_PATH`).
  - **Requires node containerd with** `device_ownership_from_security_context = true`.
  - See [docs/security.md](docs/security.md) for the full prerequisite discussion.
- **values-o1.yaml**: mirrors the same securityContext + podSecurityContext defaults.
- **entrypoint.sh**: `exec gnb -c <cfg>` so gNB becomes the container's PID 1.
  - Fixes CNTi `single_process_type` (previously the process tree was `bash -> gnb -> (optional tee)` i.e. multiple process types).
  - Signal handling delegated to gnb itself (`sig_term_handled` passes)
  - Restart-on-exit delegated to Kubernetes `restartPolicy`.
  - Stdout file-redirection removed; stdout now flows through the container runtime — see the `tty:true` note below.

### Added
- Liveness and readiness probes
- **`tini` as PID 1 subreaper** (container `command: ["/usr/bin/tini", "-s", "-g", "--"]`): reaps orphaned children, forwards signals to the process group, and satisfies CNTi requirements

## 3.5.3 (2026-04-09)

### Changed
- Maintenance: bump version due to shared CI pipeline update in helm_utils.yml
- CI: `helm publish-dev` now requires `helm lint` and `helm version check` to pass before running

## 3.5.2 (2026-04-08)

### Changed
- Maintenance: fix issue in REUSE compliance headers.

## 3.5.1 (2026-04-08)

### Changed
- Maintenance: REUSE compliance headers and licensing metadata.

## 3.5.0 (2026-03-30)

### Changed
- Update default image to OCUDU 26.04
- Fix README license badge: AGPL-3.0 → BSD-3-Clause-Open-MPI

## 3.4.0 (2026-03-13)

### Added
- deployment: Add optional volume mount for Grafana for power measurement metrics via /sys/class/powercap

## 3.3.3 (2026-03-13)

### Fixed
- entrypoint: Replace MAC address lookup with sysfs/ip-link approach, avoiding the need for `CAP_SYSLOG`. Falls back to dmesg only as last resort.

## 3.3.2 (2026-03-13)

### Changed
- entrypoint: Fix issue with replacing lcores correctly, only replace second braketed section

## 3.3.1 (2026-03-06)

### Added
- Add `extraLabels` values to apply custom labels to the Deployment and Pod template

## 3.3.0 (2026-03-02)

### Changed
- License: Updated from MIT to BSD 3-Clause Open MPI variant

## 3.2.0 (2026-02-02)

### Added
- metricsService: Added custom NodePort configuration support
- N2/N3 Service: Added ClusterIP and NodePort support
- SR-IOV Resource Management: Removed automatic `vfCount` injection, just use resources

### Fixed
- O1 Integration: Fixed entrypoint script to properly handle O1-generated configurations
- LoadBalancer IP: Fixed deployment template using incorrect variable name `LoadBalancerIP` instead of `loadBalancerIP`

## 3.1.0 (2026-02-01)

### Fixed
- Fixed logging. Issue: Polluting the return value when captured with command substitution

## 3.0.0 (2026-01-29)

### BREAKING CHANGES
- **Chart Renamed**: `srsran-project` → `ocudu-gnb` (no backward compatibility)
- **License Changed**: AGPL-3.0 → MIT
- **Repository Moved**: GitHub → GitLab (https://gitlab.com/ocudu/ocudu_elements/ocudu_helm)
- **Container Registry Changed**: DockerHub → GitLab Container Registry
  - New image: `registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/ocudu-gnb`

### Rebranding
- All references updated from srsRAN to OCUDU throughout code and documentation
- Updated copyright headers to 2021-2026 Software Radio Systems Limited
- Updated all URLs to point to new GitLab organization
- Updated Chart.yaml metadata (name, description, home, sources, keywords)
- Updated all template helper names from `srsran-cudu.*` to `ocudu-gnb.*`
- Updated all documentation files with OCUDU branding

### Migration from srsRAN Chart
This is a clean break from the srsRAN chart. To migrate:
1. Uninstall existing srsRAN chart deployment
2. Update your values files to reference new image registry
3. Install OCUDU chart with new chart name: `ocudu-gnb`
4. Note: Chart name change means all resource names will be different

## 2.4.0 (Final srsRAN Release)

### Added
- Entrypoint script validates HAL `eal_args` present when SR-IOV devices detected

### Fixed
- LoadBalancer service now correctly respects `service.enabled: false` when determining `USE_EXT_CORE`
- Log file paths must exist when `persistence.enabled: false` (use `/var/log/srs/` for ephemeral logs)

### Changed
- Remove hardcoded `fullnameOverride` and `nameOverride` to support multiple instances in same namespace
- Remove hardcoded ServiceAccount name to support multiple instances
- Resource names now use `<release-name>-ocudu-gnb` pattern for uniqueness
- Users can now deploy multiple gNB instances (e.g., gnb1, gnb2) in the same namespace without conflicts

### Migration Guide
- If you relied on hardcoded names (`srsran-project-cudu-chart`, `srsadmin-gnb`), you may need to:
  - Update RBAC references to use new ServiceAccount names
  - Update any external tools/scripts that reference the old resource names
  - Use `fullnameOverride` in your values if you need to maintain old names

## 2.3.1 (November 06, 2025)

### Changed
- Fixed issue with restart behaviour when O1 is enabled

## 2.3.0 (November 04, 2025)
### Added
- Expose a dedicated `*-o1` Service when the O1 bundle is enabled
- Package the CU/DU entrypoint helper in its own ConfigMap

### Changed
- Update the default CU/DU example config to comply with OCUDU 25.04
    - rotate log/pcap directories
    - derive HAL CPU sets from cgroup limits
    - map SR-IOV BDFs to cells before starting the gNB
- Update the O1 adapter arguments to comply with the new syntax

## 2.2.0 (September 18, 2025)
### Added
- Add service for Telegraf metrics collection
- Refactor configMap naming to support multiple instances deployment
### Changed
- Refactor entrypoint script to update HAL section
- Update entrypoint to return exit code of gNB process
- Update PID of the gNB process before calling kill
- Improve hostnetwork adaptation for gNB Pod
- Fix symlink creation and path handling in entrypoint
- Fix default value of PRESERVE_OLD_LOGS
- Create symlink to current log folder
- Save stdout in separate file

## 2.1.0 (April 16, 2025)
### Changed
- Forward SIGINT in the gNB entrypoint script to child processes.
- Forward SIGTERM in case the pod is killed externally.
- Preserve logs by creating a folder instead of appending a timestamp to old files.
- Fix several env‑var inclusion bugs in the Deployment template.
- Add functionality to avoid overwriting old logs on restart.
- Add a license header to the gNB entrypoint script.
- Provide an example `values.yaml` for LB + SR‑IOV plugin setups.
- Refactor and expand comments in `values.yaml`.
- Document needed `securityContext` when LB is enabled.
- Add a note about `hostNetwork` in LB‑enabled scenarios.
- Introduce an SR‑IOV-aware entrypoint script for gNB pods.
- Expose a LoadBalancer for N2, N3 and O1 interfaces.
- Fix indentation and formatting in `deployment.yaml`.
- Update and standardize the `README.md` for the chart.
- Switch the gNB command syntax to the new format.
- Retry gNB startup if it shuts down successfully.
- Fix the `postStart` hook for the O1 Adapter container.
- Add helpers to allow SHA‑256 digests as well as plain tags.
- Extend the example `o1_values.yaml` with a HAL section.
- Fix Netconf volume mounts in the StatefulSet.
- Correct paths for O1 config in the adapter.
- Correct the path of the `gnb.yaml` config template.
- Add an example `values-o1.yaml` for full O1 setup.

## 1.1.0 (November 04, 2024)
### Changed
- Update default chart config to match the 24.10 upstream release.
- Write the ConfigMap directly from `values.yaml` (no intermediate staging file).
- Append a suffix to all log and pcap filenames.
- Update the Docker image name in the Deployment.
- Fix issues in `configmap.yaml` and strip leftover comments.
- Allow toggling `hostNetwork` via `values.yaml`.
- Upgrade DPDK to 23.11
- Add initial version of RU Emulator
- Add option to store log files on node
- Fix DNS issues with dnsPolicy

## 1.0.0 (December 20, 2023)
### Added
- Deploys the OCUDU gNB with configurable parameters
- Moved config over to values.yaml
- Added autostart metrics

## 0.1.0 (September 29, 2023)
### Added
- Initial release of the srsRAN Project Helm chart
