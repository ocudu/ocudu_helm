# Changelog

## Unreleased

## 2.0.0 (2026-12-14)

### Changed

- **`values-o1.yaml` no longer sets the VES login to `sample1`/`sample1`**, the ONAP VES collector's lab login. Set `o1.ves.username`, and `o1.ves.password` or `o1.ves.passwordSecret`: rendering with O1 now also fails when `o1.ves.username` is empty. For the collector in `onap-smo-lite`, set `sample1`/`sample1` explicitly
- `o1.netconfServer.fileLog`: the netconf-server lines are prefixed with an ISO 8601 timestamp with its UTC offset, `[2026-12-10T13:28:09+00:00]`, instead of `[2026-12-10 13:28:09]`, as O-RAN WG11 security logs require. Update any log parser that matches the old format
- The o1 adapter gets `--source_name` whenever O1 is enabled, so the `sourceName` of its alarms and state-change events changes from `ocududu` to `o1.sourceName`, or the release's full name when it is empty
- `values-o1.yaml`: the remote control server binds to `127.0.0.1` instead of `0.0.0.0` when enabled, so only the pod can reach it (with `network.hostNetwork: true`, also the node and its host-network pods). It has no authentication or TLS and can stop the DU. To serve `metricsService` (`grafana-ocudu`), set `bind_addr: 0.0.0.0` as the README's metrics example does
- `values-o1.yaml`: `o1.log_level` defaults to `INFO` instead of `DEBUG`. At `DEBUG` the o1 adapter logs the full NETCONF config and every config diff. Set `o1.log_level: DEBUG` to get the old output back when troubleshooting
- The o1 adapter reads the VES collector password from a Secret, mounted at `/etc/ves-password` and passed with `--ves_password_file`, instead of `--ves_password` on its command line, where every user on the node could read it with `ps`. New `o1.ves.passwordSecret` names an existing Secret with key `password`. Without it the chart renders `o1.ves.password` into its own Secret, `<fullname>-ves-credentials`. Rendering fails with O1 enabled when both are empty. A changed `o1.ves.password` no longer restarts the pod by itself; run `kubectl rollout restart`.
- The o1 adapter verifies the netconf-server's SSH host key by default. With `o1.netconfServer.ssh.hostKeySecret` over SSH, it checks the key against the Secret's `known_hosts`; for older adapter images, the chart also sets `LOGNAME=o1-adapter` and passes the deprecated `--netconf_hostkey_verify`. With TLS, neither SSH host-key flag is passed. Without the Secret, the chart starts the adapter with `--netconf_no_hostkey_verify`, because the server generates its key at start. Newer adapters set `LOGNAME` themselves and enable host key verification by default. `values-o1.yaml` bumps the o1-adapter image to `20261201_3d2ab11a`, which has `--netconf_no_hostkey_verify`
- With `o1.ves.scheme: https`, the o1 adapter verifies the VES collector's certificate against the system CA store in its image, so it rejects a self-signed collector. Set `o1.ves.caSecret`, or `o1.ves.insecure` for a lab collector
- `values-o1.yaml`: the NETCONF SSH user no longer has the fixed password `netconf`. Without `o1.netconfServer.ssh.password` or `passwordSecret`, the chart generates a random password into its Secret on install and keeps it on upgrade. Clients that log in as `netconf`/`netconf` must read the password from the Secret, or set `password` or `passwordSecret`
- The o1 adapter logs in as `o1.netconfServer.ssh.username` with the password from the same Secret, instead of its built-in `root`/`root`. The Secret is mounted into the adapter and read with `--netconf_password_file`, so the password is not on its command line; `values-o1.yaml` bumps the o1-adapter image to `20261111_85ef11aa`, which has that flag. `username` is now required unless `o1.netconfServer.tls.enabled` is true, and rendering fails without it. A `passwordSecret` must hold the cleartext password, not a crypt hash, because the adapter logs in with it, and the password must not start with `$`, which the netconf-server image takes as a crypt hash. Rendering fails when `o1.netconfServer.ssh.password` starts with `$`
- Default image tag `ubuntu-24.04-avx512-latest` with `image.pullPolicy: Always`; it moves to each nightly build, while dated tags are pruned from the registry
- The pod runs with the container runtime's default seccomp profile (`podSecurityContext.seccompProfile.type: RuntimeDefault`)
- `values-o1.yaml`: bump the netconf-server image to `20261106_74b23eb8` and the o1-adapter image to `20261105_649984ac`. The old netconf-server image has no `enable_app_usage` leaf in its YANG, so it rejected the O1 config and started with an empty datastore
- `metrics.layers.enable_app_usage` defaults to `true`. It reports CPU, memory, power and buffer-pool metrics once `metrics.enable_json` or `metrics.enable_log` is on. If you override `config.du-config.yml`, add `enable_app_usage: true` under `metrics.layers` to get it
- The default config lists every `metrics.layers` switch the DU accepts with its default and links the OCUDU Configuration Reference, so you can see where to turn on each metric
- The DU container runs with `readOnlyRootFilesystem: true` and an `emptyDir` at `/tmp`; DPDK keeps its runtime files in `/run/ocudu`. Set `securityContext.readOnlyRootFilesystem: false` to restore the old behavior
- Default `config`: every pcap writes to `persistence.mountPath`
- ConfigMaps, including the IPsec one, are immutable and their names end in a hash of their data, so a config change creates a new ConfigMap and rolls the pod, and a live edit is rejected. Roll back with `helm rollback`; `configmap.*.nameOverride` keeps a fixed, mutable ConfigMap
- `values-o1.yaml`: bump the netconf-server image to `20261201_602979a6`, which saves and loads the running config for `o1.netconfServer.persistence`. With TLS, the self-signed client cert now has `CN=o1-admin` instead of `root`, and only that CN gets full NACM access: `root` is no longer the NACM recovery user. Reissue an operator-provided `client.crt` with `CN=o1-admin`, or the o1 adapter's writes fail with `access-denied`. See `docs/o1.md`
- `PERFMON` is no longer in the default `securityContext.capabilities.add` or in `values-o1.yaml`, as it is on kubescape's insecure-capability list. Add it back to read the power metric
- Default `config` and `values-o1.yaml`: `metrics.layers.enable_app_usage` is off; turn it on together with `PERFMON` for the power metric
- `values-o1.yaml`: the remote control server is off
- Services set `ipFamilyPolicy: PreferDualStack` (`network.ipFamilyPolicy`), so they get both address families on a dual-stack cluster and one on a single-stack cluster. The IPsec Service is unchanged; `""` restores the cluster default
- The chart's `docs/` folder is removed; the README links the shared guides in `docs/` at the repository root

### Added

- `o1.ru` in `values-o1.yaml`: an O-RAN M-Plane session from the o1 adapter to an O-RU, off by default. The adapter connects to the O-RU's NETCONF server, keeps its supervision watchdog fed, and raises the O-RU's faults as alarms over VES. With `o1.ru.provision` it configures the O-RU on every connect and activates the carriers once sync-state is `LOCKED`. Rendering fails when `o1.ru.enabled` is set without `o1.enable_ocudu_o1`, without `host`, `username` or `passwordSecret`, without `knownHostsSecret` unless `o1.ru.insecure` accepts any O-RU host key (lab use only), with an `o1.ru.insecure` that is not a boolean, or with a `role` other than `sudo` or `hybrid-odu`. Needs the o1-adapter image `20261201_3d2ab11a` or later. See *O-RU M-Plane session* in `docs/o1.md`
- `o1.ves.caSecret`: a Secret with the VES collector's CA in `ca.crt`, mounted into the o1 adapter, and `o1.ves.insecure` to accept any collector certificate (lab use only). See *Verifying the VES collector* in `docs/o1.md`
- `o1.registration`, `o1.oamPort` and `o1.sourceName`: the o1 adapter sends a PNF registration to the VES collector when it starts, so the SMO mounts the NETCONF server at `o1.oamIpv4Address` and `o1.oamPort` (`o1.o1Port` when empty; an integer from 1 to 65535, used only with `o1.registration`), under `o1.sourceName` (the release's full name when empty). Off by default. It needs `o1.netconfServer.ssh.username` and an IPv4 `o1.oamIpv4Address`. Needs an o1-adapter image with `--oam_port`, `--source_name` and `--registration` as a flag. The event carries the NETCONF password. See `docs/o1.md`
- `ipsec.protectE2`: carry E2 in a tunnel as well, to a RIC-side peer that runs its own IKEv2 endpoint. Add the RIC as a peer with a connection for E2, and point `e2.addrs` and `e2.bind_addrs` at its protected addresses. The `e2` section is then checked like the other protected sections, with a bind address required, and `ipsec.protectE2` is refused without `ipsec.enabled`. Off by default. See `docs/ipsec.md`
- `networkPolicy.egress.ric`: an egress rule to the near-RT RIC, off by default. It allows SCTP `port` (36421), or only the IKE ports with `ipsec.protectE2`
- `networkPolicy.ingress.ric`: IKE from the near-RT RIC, off by default and rendered only with `ipsec.protectE2`, so the RIC can start the E2 tunnel too
- `o1.netconfServer.persistence`: the running config set over NETCONF survives pod restarts in a PersistentVolumeClaim, on in `values-o1.yaml`; every helm upgrade starts from `o1Config` again and restarts the pod. Needs a StorageClass
- The chart pipeline runs the essential tests of the CNTi Test Suite against the chart in DU test mode (ru_dummy and a test UE, no CU, no RU) on a kind cluster, through the suite's GitLab CI/CD component. The values the job uses live under `.gitlab/cnti/ocudu-du/`
- With a read-only root and O1 off, rendering fails when a `*filename` key under `log`, `trace` or `pcap` in `config` lies outside `/tmp`, `/run/ocudu` and `persistence.mountPath`, the only writable directories
- A nightly pipeline runs the workload tests of the CNTi Test Suite against the chart, with the same setup as the essential tests, except `privilege_escalation`, which the file capabilities always fail, and `pod_dns_error`, whose DNS fault cannot be injected into a read-only root filesystem
- A README for the chart, with the CNTi essential and workload badges
- `usb.enabled`: mount the node's `/dev/bus/usb` for a USRP B2xx on USB. Needs `securityContext.privileged: true`, and rendering fails without it. Off by default

### Fixed

- `values-o1.yaml`: the cell and its `RRMPolicyRatio` use sd `11:11:11` instead of `ff:ff:ff` (no sd), the slice of the gNB and CU charts
- `values-o1.yaml`: the `GNBDUFunction` uses gNB ID 1 with 24 bits, as the CU and CU-CP charts do, instead of 411 with 23 bits. The CU-CP refused F1 Setup with `message-not-compatible-with-receiver-state`
- `values-o1.yaml`: the log and the pcaps go to `/var/log/ocudu`, the default `persistence.mountPath`, instead of `/var/log/srs`, which the container does not have. The DU wrote no log file
- Service names fit in 63 characters: the fullname is cut before the suffix (`-f1c`, `-f1u`, `-o1` and `-metrics`) is added, not after. A fullname longer than 55 characters gave Services that Kubernetes rejects. The IPsec headless Service keeps its `-ipsec` suffix the same way; from a 58-character fullname on, the suffix was cut short, and from 62 characters on, dropped. Shorter names are unchanged
- The o1 adapter gets `--loglevel INFO` when `o1.log_level` is unset. Before, an O1 values file without the key passed an empty `--loglevel`
- `values-o1.yaml`: bump the o1-adapter image to `20261110_51f00a60`. The adapter runs as PID 1 and ignored SIGTERM, so every pod stop waited the full grace period for SIGKILL; it now exits on SIGTERM
- With `persistence.preserveOldLogs`, the entrypoint printed the new log directory twice
- With `o1.netconfServer.fileLog.enabled` the netconf-server's entrypoint runs as PID 1, so it receives SIGTERM and stops in time
- Every container sets `terminationMessagePolicy: FallbackToLogsOnError`, so a container that exits with an error shows the tail of its log in `kubectl describe pod`
- The comment in `values.yaml` on `ipsec.certManager.enabled` said a renewed certificate needs a pod restart. The sidecar loads it by itself, unless `ipsec.credentialReload.enabled` is false
- The README listed a fixed `netconf` password for `o1.netconfServer.ssh.password`. The default is empty, and the chart generates a random password

## 1.14.0 (2026-10-26)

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
  `values-o1.yaml` pin has it); see `docs/o1.md` in the ocudu-gnb chart.

### Changed

- `values-o1.yaml`: bump the netconf-server image to `20261014_39618f9e`,
  the nightly with the `setup_ssh_user.sh` env-var support

## 1.13.1 (2026-10-22)

### Fixed

- `values-o1.yaml`: the non-root netconf-server could not bind port 830; set the pod sysctl `net.ipv4.ip_unprivileged_port_start` to `0`

## 1.13.0 (2026-10-20)

### Changed

- The DU pod always runs as the chart's own ServiceAccount, named after the release, with **no token mounted** (`automountServiceAccountToken: false` on the ServiceAccount and the pod spec) and **no Role or RoleBinding**: nothing in the pod uses the Kubernetes API (CNTi `service_account_mapping` and `dedicated_service_account`, CIS 5.1.5 and 5.1.6)

### Removed

- `serviceAccount.create`, `serviceAccount.name` and `serviceAccount.automountServiceAccountToken`, and the whole `rbac` block (`rbac.create`, `rbac.extraRules`) with the Role and RoleBinding templates: the Role granted `configmaps` and `pods` access that nothing in the pod used, and `values-o1.yaml` created it without mounting the token to use it. `serviceAccount.annotations` stays. A sidecar that needs the API is a chart change, not a value.

## 1.12.1 (2026-10-19)

### Fixed

- `ipsec`: the render-time address check read only addresses written beside their key, so a protected section that listed its bind addresses one per line — the form SCTP multi-homing uses — could name a wildcard or a pod address alongside the protected one and still render. A value written as a list item is now checked the same way as one written inline
- `ipsec`: the core-port check treated a user-plane section the application config does not carry as one left on the default port, so protecting only the control plane was refused with a message about an interface that was not configured at all. A section that is absent is now left alone
- `ipsec.image.tag` defaults to `6.0.4_1.0.0`; the previous default, `6.0.4`, was never published

## 1.12.0 (2026-10-16)

### Added

- `ipsec`: optional strongSwan sidecar protecting F1-C and F1-U with IKEv2 and tunnel-mode ESP. One daemon per pod, one IKE association per peer under `ipsec.peers`, and one child association per interface under `ipsec.connections`, each on its own XFRM interface and protected address, so the DU and the CU stay separate tunnel endpoints even on one node. Off by default. It brings a headless service for the peer to resolve, a NetworkPolicy that allows the peer the tunnel and nothing else, render-time guards that refuse any configuration that would run unprotected, and an optional cert-manager `Certificate`. Requires Kubernetes 1.29 or newer, `network.hostNetwork: false`, and a node whose kernel provides XFRM interfaces and ESP to an unprivileged container. See `docs/ipsec.md`

- `ipsec.connections.<name>.protocol`: narrow a tunnel to the protocol that interface speaks, `sctp` for F1-C and E1 or `udp` for F1-U. Traffic between the two protected addresses that is not that protocol then matches no policy and is dropped, instead of being encrypted and delivered. Optional; left out, the tunnel admits any protocol between those addresses, which also admits ICMP and so path-MTU discovery
- `ipsec.connections.<name>.ifName` and `.ifId` are now derived from the connection name, so a protected interface is four keys: the peer that carries it, the protocol, and the two protected addresses. Both are still settable where a specific value is required
- `ipsec.ike.replayWindow`: how far out of order a packet may arrive and still be accepted, defaulting to 32. Previously unset, so the width was whatever the daemon chose rather than a number the chart chose. It applies to the whole daemon, so a per-connection value is refused; a width of 0 is refused because it switches replay protection off; and a width above 32 is refused unless `espProposal` carries `esn`, because without it the kernel falls back to a window of 1
- `ipsec.ike.retransmitTimeout` and `ipsec.ike.retransmitTries`: how quickly a peer that has stopped answering is given up on, defaulting to 2 seconds and 3 tries. This pair, not `dpdDelay`, governs it — the daemon's defaults retry for about 165 seconds, and for all of that time this side keeps encrypting into an association the peer no longer has
- `ipsec.startupProbe`: hold the application container until the sidecar's daemon has loaded every interface it was given and the tunnel interfaces exist. On by default. It does not wait for a tunnel to come up, which a side waiting to be dialled could never satisfy
- `ipsec.logLevel`: daemon verbosity, for following a negotiation that will not complete
- `ipsec.ikeOnNatTPortOnly`: carry IKE on UDP 4500 only. Nothing binds a privileged port, so the sidecar runs without `NET_BIND_SERVICE` and the network policy opens one port instead of two. Off by default, and both ends have to set it
- `ipsec.credentialReload`: the sidecar watches its mounted secret and picks up a renewed certificate on its own, loading the new credentials in place of the old ones and closing the IKE association so the next traffic authenticates with the new certificate. No pod restart. On by default
- `ipsec.allowF1uOnCorePort`: the chart now refuses to render when the application leaves F1-U on the core's GTP-U port, because the policy rule that has to stay open for the core would also permit plaintext F1-U to the peer's pod address. Set F1-U to another port on both ends, or set this to allow it where there is no core
- `docs/ipsec.md` now covers choosing the certificate authority for these tunnels. A peer is accepted on two things only — its certificate chains to the authority in `ca.crt`, and its identity matches the `id` configured for it — so an authority dedicated to these tunnels is safer than a general-purpose one that also serves other systems
- `ipsec.resources` and `docs/ipsec.md` now say that a node pinning CPUs with the kubelet's `static` policy needs requests equal to limits on the sidecar. A container is given exclusive CPUs only while the whole pod is Guaranteed, so a sidecar with unequal requests and limits drops the pod to Burstable and takes the application container's pinning with it

### Changed

- Default `resources` to 4 CPUs and 4Gi in both requests and limits; OCUDU allocates a 2 GiB buffer pool at startup

### Fixed

- `networkPolicy` named only `ocudu-cu` as the DU's peer, so a DU deployed against a split CU-CP and CU-UP had no rule for either and F1 was dropped. With IPsec on it was IKE that was dropped, so the tunnel never started. All three CU chart names are now allowed

- `ipsec.readinessProbe`: the probe reported not ready for any interface that had no traffic yet, which is the normal state of F1-U with no user attached, so a pod with it enabled never became ready. It now reports ready when the IKE association is up and every interface has a child association or the policy that stands in for one
- `dnsPolicy: ClusterFirstWithHostNet` was set twice in the pod spec, so every pod got the host-network policy whether or not it used host networking
- `checksum/config` was skipped in O1 mode, so a change to the entrypoint script did not roll an O1 pod

## 1.11.2 (2026-10-11)

### Changed

- `values.yaml`, `values-o1.yaml`: describe the permitted-only file capabilities (`+p`) of current images; `odu` starts with any subset of them

## 1.11.1 (2026-10-09)

### Changed

- Set `appVersion` to the OCUDU release `26.10`

## 1.11.0 (2026-10-09)

### Changed

- **Breaking:** `resources.requests` and `resources.limits` must set `cpu` and `memory` (rendering fails otherwise)
- Remove `metricsService.powercap.enabled`; `PERFMON` is already in the default `securityContext`
- `values-o1.yaml`: update the O1 adapter and netconf-server images and adapt `o1Config` to the current netconf YANG models

### Fixed

- Set the default image tag to `ubuntu-24.04-avx512-20261007_2e9f5671`; the appVersion `26.04` is not a published tag
- O1 adapter no longer exits when `o1.netconfServer.ssh.hostKeySecret` is set

## 1.10.2 (2026-10-07)

### Fixed

- The entrypoint no longer takes the log directory from a `filename:` value without a directory part, such as `stdout`, `stderr` or a bare file name. Such a value made it create the timestamped log directory in the working directory, `/`, which fails when the container runs as a non-root user and `persistence.preserveOldLogs` is enabled. The first `filename:` value with a directory part is used instead, and if there is none the log path update is skipped (#73)

## 1.10.1 (2026-09-30)

### Fixed

- With O1 enabled, a configuration change that the O1 adapter cannot apply at runtime restarts the DU inside the running container. The entrypoint replaced itself with the DU, so every such change ended the container and the kubelet's restart backoff delayed the DU longer each time. With O1 the DU now runs as a child of the entrypoint; without O1 it still replaces it
- An O1 pod starts without restarting the DU container. Its postStart hook waited for the O1 adapter, which the kubelet only starts once the hook has finished, so the hook failed on every first start; the entrypoint now notifies the adapter itself. The entrypoint also waits up to 120 s instead of 30 s for the O1 configuration, since the NETCONF server alone can take 30 s to load its models

## 1.10.0 (2026-09-09)

### Added

- `o1.netconfServer.ssh.hostKeySecret`: pin the netconf-server's SSH host key from a secret (`ssh_host_{ed25519,ecdsa,rsa}_key` plus the matching `known_hosts`, which the o1 adapter verifies against) instead of the key generated in its image. Empty by default

## 1.9.2 (2026-09-08)

### Added

- `initCommand` configures the init process used as container PID 1 and defaults to `catatonit`, matching the gNB chart

## 1.9.1 (2026-08-10)

### Added

- `runtimeClassName`: run the DU pod under a specific RuntimeClass, for example the RuntimeClass generated by an OpenShift PerformanceProfile
- `EXPECTED_CPUS` is derived from `resources.requests.cpu` and passed to the entrypoint

### Fixed

- The entrypoint fails closed when it cannot determine an exclusive CPU set instead of falling back to every online CPU, and DPDK core mappings are rewritten onto the CPUs the pod actually owns. Previously an empty cgroup v2 `cpuset.cpus` could make the DU claim all online CPUs, including reserved ones

## 1.9.0 (2026-08-06)

### Added

- `o1.o1Adapter.fileLog.{enabled,filename}`: optionally persist the o1 adapter container's stdout/stderr to a log file under `persistence.mountPath`. When enabled the container command is wrapped in a shell that tees the stream to the file (mounting the shared `ocudu-logs` volume, alongside the odu and netconf-server logs) while still forwarding it to pod stdout so `kubectl logs` keeps working. The adapter timestamps its own lines, so they are copied verbatim

## 1.8.0 (2026-08-05)

### Added

- `replicaCount` (default `1`): the Deployment previously had no `replicas` field at all
- `topologySpreadConstraints` and `priorityClassName` values, for keeping the DU schedulable across a node drain
- `startupProbe` (`enabled`, `periodSeconds`, `timeoutSeconds`, `failureThreshold`; `pgrep odu`, 180s budget by default) which gates the liveness and readiness probes in both plain and O1 mode, and covers DPDK builds where EAL initialization adds to startup
- `serviceAccount.automountServiceAccountToken` (default `false`), applied to both the ServiceAccount and the pod spec — nothing in the pod uses the Kubernetes API (CNTI `service_account_mapping`, kubescape C-0034)
- `ocudu-du.mainImage` template helper

### Changed

- **`persistence.enabled` now defaults to `false`** and **`persistence.type` to `pvc`** — logs go to an `emptyDir`, leaving the pod reschedulable onto any node. `hostPath` mounts fail the CNTI `hostpath_mounts` essential check and pin the pod to one node, blocking `node_drain`. Note that a node-bound StorageClass (e.g. `local-path`) pins the pod just as hostPath does. A DU pinned to radio hardware is already node-bound, so re-enabling persistence costs it nothing
- **`rbac.create` now defaults to `false`** — the Role granted `configmaps get/list/watch` and `pods get`, which no container in the pod ever used
- `readinessProbe.initialDelaySeconds` 15 → `0`, with the new `startupProbe` taking over slow-start tolerance — removes ~15s of dead time from every start (CNTI `reasonable_startup_time`). `livenessProbe` is unchanged: the startup probe already gates it, and leaving `initialDelaySeconds` at 90 preserves the original tolerance if the startup probe is ever disabled
- `readinessProbe.failureThreshold` 30 → `6` and `timeoutSeconds` 1 → `3`, so a dead process leaves the Services in ~30s rather than ~150s, without a slow `exec` probe under node pressure flapping the endpoints of a single-replica Deployment
- `values.yaml`: documented that a DU driving real radio hardware has to be pinned to the fronthaul node, and that `node_drain` cannot pass in that configuration by definition

### Fixed

- `image.tag: ""` (the shipped default) rendered the invalid reference `registry.gitlab.com/ocudu/ocudu/images/du-dpdk:` — the tag now falls back to the chart `appVersion`, as `values.yaml` already documented with `@default -- Chart appVersion`

## 1.7.0 (2026-07-30)

### Added

- `emptyDir` volume mounted at `/run/ocudu` (`OCUDU_WORK_DIR`) for the runtime config, decoupled from `persistence.mountPath`. The `*-config-rendered.yml` snapshot stays under `OCUDU_LOG_DIR` so it survives pod restarts
- `checksum/config` pod annotation (when O1 is disabled) to trigger a rollout when the ConfigMap changes

## 1.6.0 (2026-07-09)

### Added

- `o1.netconfServer.fileLog.{enabled,filename}`: optionally persist the netconf-server container's stdout/stderr to a timestamped log file under `persistence.mountPath`. When enabled, the container command is wrapped in a shell that prefixes each line with a `[YYYY-MM-DD HH:MM:SS]` timestamp and tees it to the file (mounting the shared `ocudu-logs` volume) while still forwarding output to pod stdout so `kubectl logs` keeps working

## 1.5.0 (2026-07-07)

### Added

- `o1.netconfServer.tls.clientCertSecret`: separate TLS client identity for the o1 adapter, which now connects to the netconf-server over mutual TLS (auto-generated via `emptyDir` in dev/test)

### Changed

- **Breaking:** `certSecret` now requires a companion `clientCertSecret` (rendering fails otherwise)
- bump `o1.o1Adapter.image.tag` to `20260706_bd8b634b` for NETCONF-over-TLS client support

## 1.4.0 (2026-07-07)

### Changed

- `sriovConfig.enabled` now defaults to `true` (was `false`)

### Added

- `deploymentStrategy` value (defaults to `Recreate`) to control the Deployment update strategy

## 1.3.0 (2026-06-22)

### Added

- O1/NETCONF support gated on `o1.enable_ocudu_o1`: adds `ocudu-o1-adapter` and `netconf-server` sidecar containers to the DU pod
- `service-o1.yaml`: NETCONF service (NodePort by default, optional LoadBalancer) exposing `o1.o1Port`, plus the optional TLS port 6513
- `o1Config` ConfigMap (`o1-config.xml` ManagedElement template) rendered to the netconf-server when O1 is enabled, selected in place of the main `config` ConfigMap
- O1-mode liveness probe via the adapter's `/config-healthy` HTTP endpoint on `o1.healthcheckPort`, plus a `postStart` hook that notifies the adapter (`/restarted`) once it is healthy
- `o1.netconfServer.tls.{enabled,certSecret,tlsNodePort}` for the NETCONF-over-TLS endpoint on port 6513
- `o1.*` values: `netconfServerAddr`, `o1Port`, `healthcheckPort`, `oamIpv4Address`, `log_level`, `ws.*`, `ves.*`, `o1Adapter.{image,resources,securityContext}`, `netconfServer.{image,service,resources,securityContext}`
- entrypoint.sh: `ENABLE_OCUDU_O1`/`CONFIG_CREATE_TIMEOUT` handling — wait for the O1-generated config before launching `odu`, and remove it between restart iterations
- `configmap.o1.nameOverride` value and `ocudu-du.o1ConfigmapName` template helper
- `values-o1.yaml`: example values preset with O1 enabled

### Changed

- values.yaml: default image repository changed from `ocudu_nightly_avx512` to `images/du-dpdk`
- deployment.yaml: set `dnsPolicy: ClusterFirstWithHostNet` on the pod spec

### Fixed

- entrypoint.sh: correct the SR-IOV `RESOURCE_EXTENDED` → env-var name conversion; the previous `tr` used mismatched sets and shifted the alphabet (`a`→`_`, `b`→`A`, …)

## 1.2.2 (2026-06-02)

### Changed

- Add `PERFMON` to default securityContext capabilities to allow exec of `odu` binary with file caps

## 1.2.1 (2026-06-02)

### Added

- `emptyDir` volume mounted at `persistence.mountPath` when `persistence.enabled=false` — ensures log directory is always writable without requiring a hostPath or PVC

### Changed

- values.yaml: document that `image.tag` must be quoted in values files to avoid YAML float parsing

## 1.2.0 (2026-06-01)

### Changed

- Rename default log/pcap paths from `/var/log/srs` to `/var/log/ocudu` in entrypoint.sh and values.yaml

## 1.1.0 (2026-06-01)

### Added

- SR-IOV device plugin resource allocation (`sriovConfig.enabled`, `sriovConfig.extendedResourceName`)
- `RESOURCE_EXTENDED` env var injected into container when SR-IOV is enabled
- CAP_PERFMON capability conditionally added when `metricsService.powercap.enabled=true`
- `POD_IP`, `HOSTNETWORK`, `OCUDU_LOG_DIR` env vars in deployment
- entrypoint.sh: SR-IOV DPDK support — BDF injection into `network_interface` and `du_mac_addr` discovery via sysfs/ip-link/dmesg
- entrypoint.sh: in-process restart loop with SIGTERM forwarding to odu
- entrypoint.sh: rendered config snapshot to `${OCUDU_LOG_DIR}/du-config-rendered.yml`
- NOTES.txt

### Changed

- Replace all SRS-specific references with OCUDU equivalents: `entrypoint-srsdu.sh` → `entrypoint-ocudu-du.sh`, `entrypoint-volume-srsdu` → `entrypoint-volume-ocudu-du`, `srs-logs` → `ocudu-logs`, `/var/log/srs` → `/var/log/ocudu`
- values.yaml: default config log/pcap paths updated from `/tmp` to `/var/log/srs`

## 1.0.2 (2026-05-31)

### Changed

- entrypoint.sh: replace backgrounded `odu &` launch with `exec stdbuf -oL odu -c <cfg>` so odu becomes the container process directly, eliminating block-buffered stdout delay
- entrypoint.sh: remove manual `SIGTERM` handler and restart loop — tini and Kubernetes `restartPolicy` handle these respectively
- entrypoint.sh: replace `/tmp/du-config.yml` with `/var/log/srs/du-config.yml` as the working config copy path
- deployment.yaml: set `tty: true` and `stdin: true` on the container to force line-buffered stdout
- deployment.yaml: switch container command to `tini --` as PID 1 for zombie reaping and signal forwarding
- values.yaml: update default `persistence.mountPath` from `/tmp` to `/var/log/srs`

### Added

- Liveness and readiness probes (`pgrep odu`), gated on `livenessProbe.enabled` and `readinessProbe.enabled`

## 1.0.1 (2026-04-11)

### Added
- Add automatic hugepages volume and mount handling when `resources.requests` or `resources.limits` define `hugepages-1Gi` or `hugepages-2Mi`
- Update the DU entrypoint to rewrite `hal.eal_args` CPU masks from the container cgroup CPU set when a `hal` section is present

## 1.0.0 (2026-04-09)

### Added
- Initial version of the OCUDU DU Helm chart
