# Changelog

## Unreleased

### Added
- `config.utc_offset`, rendered into the ptp4l configuration
- ptp4l log lines and status totals for Sync, Follow_Up and Announce messages above the configured rate; ptp4l drops Sync and Follow_Up from other sources without logging them

### Changed
- Default image tag `v4.4_2.4.0`

### Fixed
- With `ntp.enabled` the PHC was set to UTC instead of TAI, so the system clock ran 37 s behind
- With `ntp.enabled` and no reachable NTP server phc2sys exited at start; the PHC is now seeded from the system clock

## 2.5.0 (2026-10-09)

### Added
- `ptp4l.meanPathDelayLimitNs` to mark ptp4l unhealthy when the path delay rises
- ptp4l log lines for port state, parent, grandmaster and timeout events
- Hardened client values profile `values-hardened.yaml`, linted in CI
- Render-time checks for enabled authentication settings

### Changed
- Liveness checks that the PTP processes respond; loss of synchronization only makes the pod NotReady
- Containers exit when their PTP process stops
- G.8275 local priorities are rendered and timing settings are documented in `values.yaml`

### Removed
- GM allow-list (`ptp4l.grandmasterAllowList`) and `tc` from the image: tc ingress filters do not stop ptp4l from receiving PTP frames

### Fixed
- Expired leap-second list, which stopped ts2phc from synchronizing
- ts2phc health check that never passed
- Empty readiness probe `failureThreshold`

## 2.4.0 (2026-06-16)

### Added
- Opt-in ptp4l Authentication TLV configuration using an existing Secret for the SA file
- Optional GM source MAC allow-listing for L2 PTP packets

### Changed
- LinuxPTP image includes auth crypto support checks and `tc` availability checks

### Fixed
- `config.ptp_dst_mac` default: corrected from `01:80:C2:00:00:0E` (P2P-only) to `01:1B:19:00:00:00` (required for the chart's default E2E delay mechanism)
- Pods not restarting on `helm upgrade` when only the rendered `linuxptp.cfg` ConfigMap changed: added a `checksum/config` pod annotation to trigger a rolling restart

## 2.3.0 (2026-06-01)

### Changed
- Replace all SRS-specific references with OCUDU equivalents: `linuxptp-srs` → `linuxptp`, `srsadmin-gnb` → `gnb-sa`

## 2.2.0 (2026-05-26)

### Fixed
- ptp4l zombie processes: wrap ptp4l in entrypoint script so it is no longer PID 1 and probe forks are properly reaped
- Replace exec probes (liveness-ptp4l.sh) with health file (`/tmp/ptp4l-healthy`) to eliminate spurious restarts from pmc timeouts under load

### Added
- `ptp4l.offsetLimitNs` value (default: 25ns) to configure the offset threshold

## 2.1.3 (2026-04-09)

### Changed
- Maintenance: bump version due to shared CI pipeline update in helm_utils.yml
- CI: `helm publish-dev` now requires `helm lint` and `helm version check` to pass before running

## 2.1.2 (2026-04-08)

### Changed
- Maintenance: fix issue in REUSE compliance headers.

## 2.1.1 (2026-04-08)

### Changed
- Maintenance: REUSE compliance headers and licensing metadata.

## 2.1.0 (2026-03-02)

### Changed
- License: Updated from MIT to BSD 3-Clause Open MPI variant

## 2.0.0 (2026-01-29)

### BREAKING CHANGES
- **License Changed**: AGPL-3.0 → MIT
- **Repository Moved**: Updated home URL to GitLab (https://gitlab.com/ocudu/ocudu_elements/ocudu_helm)
- **Container Registry Changed**: DockerHub → GitLab Container Registry
  - New image: `registry.gitlab.com/ocudu/ocudu_elements/ocudu_helm/linuxptp`

### Rebranding
- Updated copyright headers to 2021-2026 Software Radio Systems Limited
- Updated all URLs to point to new GitLab organization
- Updated Chart.yaml metadata (home, sources, keywords: srsran → ocudu)
- Updated documentation references from srsRAN to OCUDU
- Updated all references to new container registry

### Migration
- Update your values files to reference new image registry
- No functional changes to the chart

## 1.3.1 (Final Pre-Rebranding Release)

### Fixed
- Fix ptp4l probe conditions - probes now work correctly in server mode (serverOnly: 0)

### Changed
- Standardize Chart.yaml metadata with keywords and annotations
- Add comprehensive .helmignore file
- Update chart icon URL
- Documentation improvements:
  - Add prominent PoC/Demo warning with limitations
  - Document hostNetwork and privileged requirements and rationale
  - Add prerequisites section (hardware timestamping verification)
  - Add verification and troubleshooting sections
  - Add common configuration examples
  - Reorganize values.yaml with clear sections and better comments
  - Remove imagePullSecrets default (now empty by default)
- Update Chart.yaml description for clarity

## 1.2.0 (April 16, 2025)
### Changed
- Forward SIGTERM in entrypoint script in ts2phc and phc2sys to ensure clean shutdown.
- Remove default namespace so the chart can be installed into any namespace.
- Update leapseconds file used by ts2phc for IEEE 1588 corrections.
- Improve printouts of liveness checks in ts2phc and phc2sys for better debugging.

## 1.1.0 (November 05, 2024)
### Changed
- Set `priorityClassName` to `system-node-critical` for both containers.
- Disable `ts2phc` by default to make it opt‑in.
- Update default image tag to the latest upstream linuxptp version.
- Add `ts2phc` container to the chart, with its own liveness probe script.

## 1.0.0 (Dezember 20, 2023)
### Log
- ptp4l and phc2sys running in seperatd containers.
- Moved config to values.yaml
- Added Liveness, Startup and Readiness probes
- Updated READMEs

## 0.1.0 (September 29, 2023)
### Added
- Initial release of the linuxptp Helm chart.
  - This chart facilitates the deployment of a linuxptp daemon running ptp4l and phc2sys.
