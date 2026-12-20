# Inventory Variables (group_vars and host_vars)

This document describes the variable files under `inventories/`, what each one sets, and where the values are consumed.

Ansible resolves variables in this order (later wins): `group_vars/all.yaml` applies to every host, and `host_vars/<host>.yaml` applies to a single host and overrides group values.

## Layout

| File | Scope | Status |
|------|-------|--------|
| `inventories/group_vars/all.yaml` | All hosts (`mis`, `wfm`, `compose_client`, `helm_client`) | In use |
| `inventories/host_vars/mis.yaml` | Host `mis` only | In use |
| `inventories/host_vars/wfm.yaml` | Host `wfm` only | In use |
| `inventories/host_vars/compose_client.yaml` | Host `compose_client` only | Empty placeholder |
| `inventories/host_vars/helm_client.yaml` | Host `helm_client` only | Empty placeholder |

The hosts themselves are declared in `inventories/hosts.yaml`. The `mis` and `wfm` hosts share the same IP address.

## group_vars/all.yaml

Shared settings used by most playbooks and roles.

### Identity and trust domain

| Variable | Default | Purpose |
|----------|---------|---------|
| `trustdomain` | `margo.org` | SPIFFE trust domain. Validated by `validate_trustdomain` and used to build SPIFFE IDs. |
| `serving_trustbundleuri` | `.well-known/spiffe/bundle.json` | Trust bundle URI path served by MIS. |
| `mis_domain` | `mis.{{ trustdomain }}` | Hostname for MIS. Written to `/etc/hosts` by `add_mis_domain`. |
| `wfm_domain` | `symphony.machine` | Hostname for WFM (Symphony). Written to `/etc/hosts` by `add_wfm_domain`. |
| `harbor_domain` | `harbor.machine` | Hostname for Harbor registry. Written to `/etc/hosts` by `add_wfm_domain`. |
| `mis_ip_address` | `""` | Empty means auto-detect from `hostname -I`. Set an IPv4 address to override. Used by `generate_pki`, `prepare_mis`, `show_mis_details`. |
| `mis_port` | `9443` | MIS HTTPS port. Used to build `trust_bundle_discovery_url`. |
| `symphony_nbi_port` / `symphony_mmi_port` | `8082` / `8084` | Symphony northbound and management interface ports. |

### The `identity` dictionary

The `identity` dictionary controls how WFM and the two clients obtain their SVIDs (identities).

| Key | Purpose |
|-----|---------|
| `identity.global_ttl` | Default SVID time to live in seconds (`604800`, 7 days). Used as the default `ttl` for every identity. |
| `identity.mis_type` | Either `sandbox` (the MIS in this repo issues identities) or `other` (an operator-provided MIS). Checked by `validate_identity_vars`. |
| `identity.other_mis_conf.*` | Settings for an operator-provided MIS: `trust_anchor_path`, `trust_pins`, `trust_bundle.static_path`, `trust_bundle.uri`, and `discovery_url`. Used when `mis_type` is `other`, and validated by `validate_other_mis_conf`. |
| `identity.wfm.mode` | `enrolled` (CSR flow) or `installed` (MIS generates key and SVID). Checked by `validate_identity_mode`. |
| `identity.wfm.sandbox_mis.wfm_id` | WFM identifier (`wfm01`). Part of the SPIFFE IDs. |
| `identity.wfm.sandbox_mis.allowed_clients` | SPIFFE IDs of the compose and helm clients that WFM accepts. Consumed by `add_authorized_wfm_clients`. |
| `identity.wfm.other_mis.*` | Operator-provided SVID chain and key paths, plus allowed clients, used when `mis_type` is `other`. |
| `identity.compose_client.*` and `identity.helm_client.*` | Per-client mode, TTL, WFM ID, client ID (`compose-client`, `helm-client`), and operator-provided SVID paths. |

### Repositories and paths

| Variable | Purpose |
|----------|---------|
| `sandbox_repo_url`, `sandbox_branch`, `sandbox_clone_dir` | Sandbox repo to clone and its local path (`~/sandbox`). Used by `clone_sandbox`. |
| `symphony_repo_url`, `symphony_branch`, `symphony_clone_dir` | Symphony repo to clone and its local path (`~/symphony`). Used by `clone_symphony`. |
| `go_vars_val` | Go module pattern for the Margo repos (`https://github.com/margo/*`). |
| `mis_source_dir`, `mis_pki_gen_script`, `csr_gen_script`, `svid_gen_script` | Scripts and source paths inside the sandbox clone. Used by `generate_pki`, `enrolled_mode_csr_gen`, and the identity generation roles. |
| `mis_deploy_dir`, `mis_certs_dir` | Runtime MIS directory (`~/mis-deployment`) and certificates directory. |
| `trust_bundle_output_file`, `trust_bundle_ca_cert`, `trust_bundle_discovery_url` | Where MIS writes its trust bundle and CA certificate, and the discovery URL. Used by `download_trust_bundle` and the trust bundle playbooks. |
| `svid_host_root`, `csr_remote_dir` | Output and staging directories on the MIS host. Removed by `playbook_uninstall_mis.yaml`. |
| `svid_local_dir`, `trustbundle_local_dir`, `trustanchor_local_dir`, `wfm_csr_local_dest_dir` | Control-node output directories under `output/`. |

### Software versions and install settings

| Group | Variables | Used by |
|-------|-----------|---------|
| Supported platform | `supported_operating_systems` (Ubuntu 24.04), `supported_architectures` (`x86_64` to `amd64`, `aarch64` to `arm64`) | `preflight` |
| Base packages | `basic_utilities_packages` (git, curl, dos2unix, build-essential, gcc, libc6-dev, make) | `basic_utilities`, `uninstall_basic_utilities` |
| Go | `go_version` (1.25.10), `go_install_dir`, `go_download_url`, `go_tarball` | `install_go`, `uninstall_go` |
| Docker | `docker_ce_version`, `containerd_version`, `docker_buildx_version`, `docker_compose_version`, repo and GPG URLs, `docker_legacy_packages` | `install_docker`, `uninstall_docker` |
| Helm | `helm_version` (3.15.1), install dir, download URL | `install_helm`, `uninstall_helm` |
| K3s | `k3s_version` (v1.31.4+k3s1), install script URL, kubeconfig path | `install_k3s`, `uninstall_k3s`, observability roles |
| ORAS | `oras_version` (1.1.0), install dir, download URL | `install_oras`, `uninstall_oras` |

## host_vars/mis.yaml

Settings for the MIS container image and the trust bundle download.

| Variable | Default | Purpose |
|----------|---------|---------|
| `mis_registry`, `mis_registry_org`, `mis_image_name`, `mis_image_tag` | `ghcr.io`, `margo`, `margo-identity-service`, `latest` | Build the `mis_image_reference` used by the MIS compose file. |
| `mis_docker_compose_src`, `mis_docker_compose_dest` | From sandbox clone to `~/mis-deployment` | Copied by `prepare_mis`. |
| `mis_configuration_src` | `pkg/conf/configuration.json` in the sandbox clone | Copied by `prepare_mis`. |
| `trust_bundle_max_retries` | `10` | Retry count for the discovery and trust bundle fetch in `download_trust_bundle`. |
| `trust_bundle_retry_delay` | `5` | Seconds between retries. |
| `trust_bundle_connect_timeout` | `5` | Connection timeout in seconds. |

## host_vars/wfm.yaml

Settings for WFM (Symphony), Harbor, OCI packages, TLS, and observability.

| Group | Variables | Purpose | Used by |
|-------|-----------|---------|---------|
| Redis | `redis_version`, `redis_container_name` | Redis version and container name for the WFM database. | `start_symphony`, `uninstall_symphony` |
| Symphony paths | `symphony_api_dir`, `symphony_mis_dir`, `symphony_cert_dir`, `symphony_conf_path`, `symphony_authorized_clients_path`, `symphony_harbor_cert_dest`, `symphony_maestro_path` | Locations of Symphony config, trust files, certificates, and the maestro CLI. | `symphony_mkdir`, `set_symphony_config`, `add_authorized_wfm_clients`, `build_maestro_cli`, `start_symphony` |
| Symphony container | `symphony_container_name`, `symphony_image_tag`, `symphony_image_ref`, `symphony_nbi_port_info`, `symphony_mmi_port_info` | Symphony API container. Set `symphony_image_ref` to a local tag to skip GHCR. | `start_symphony`, `uninstall_symphony` |
| Harbor | `harbor_port` (8443), `harbor_install_dir`, `harbor_data_volume`, `harbor_cert_dir`, `harbor_cert` | Harbor install location, data and certificate paths. | `install_harbor`, `uninstall_harbor` |
| Harbor certificate | `harbor_cert_validity_days` (365), `harbor_cert_renew_before_days` (30) | Self-signed Harbor certificate lifetime and renewal window. | `install_harbor` |
| Harbor credentials | `harbor_admin_password`, `harbor_db_password` | Default Harbor credentials. Marked TODO to move to Vault. | `install_harbor` |
| Harbor removal | `harbor_remove_images` (false), `harbor_purge_data` (true) | `harbor_purge_data: true` deletes registry data and the Harbor database on uninstall, which is irreversible. | `uninstall_harbor` |
| OCI registry | `oci_registry`, `oci_registry_user`, `oci_registry_pass`, `oci_organization`, `oci_package_tag`, `oci_packages_force` | Harbor registry login and target organization. `oci_packages_force: true` re-pushes packages even when they already exist. | `upload_oci_artefacts` |
| Nextcloud package | `nextcloud_compose_*`, `nextcloud_package_*`, `nextcloud_compose_oci_url` | Compose archive and app package to build and push. | `upload_oci_artefacts` |
| Custom OTel package | `custom_otel_*` | Image name, tag, chart, and package settings for the custom OpenTelemetry app. | `upload_oci_artefacts` |
| Artefact media types | `app_package_artifact_type`, `app_package_description_media_type`, `nextcloud_compose_artifact_type`, `nextcloud_compose_layer_media_type` | OCI media types used when pushing packages. | `upload_oci_artefacts` |
| TLS (Symphony API) | `tls_cert_*`, `tls_cert_cn` (`{{ wfm_domain }}`), `tls_cert_san_dns`, `tls_cert_san_ips`, `tls_cert_key_bits` (4096), `tls_cert_validity_days` (365) | Subject and SANs for the Symphony NBI self-signed certificate. | `generate_symphony_nbi_cert` |
| Observability | `observability_namespace`, `*_release` names, `observability_kubeconfig`, `observability_dir` | Namespace and Helm release names for Jaeger, Prometheus, Grafana, and Loki, plus the kubeconfig path. | `start_observability_tools`, `uninstall_observability_tools` |

## host_vars/compose_client.yaml and host_vars/helm_client.yaml

Both files are empty. They are placeholders for future per-client settings. Client identity values come from `group_vars/all.yaml` under `identity.compose_client` and `identity.helm_client`. The CSR playbook has TODO comments to move the client's identity directory here later.
