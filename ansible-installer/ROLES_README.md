# Roles

This document lists every role in `roles/` with a short summary of what it does. Roles are grouped by purpose. Playbooks that use each role are described in [PLAYBOOKS_README.md](PLAYBOOKS_README.md).

## Validation

- **preflight**: Checks that the host is a supported OS (Ubuntu 24.04) and architecture (`x86_64` or `aarch64`). Runs as a pre-task in almost every playbook.
- **validate_trustdomain**: Checks that the `trustdomain` value is a valid host name with no user info. Used before MIS install and WFM setup.
- **validate_identity_vars**: Checks that `identity.mis_type` is one of the allowed values.
- **validate_identity_mode**: Checks that `identity_type` is valid and that the matching client's `mode` (`enrolled` or `installed`) is valid.
- **validate_other_mis_conf**: For an operator-provided MIS, checks the discovery URL, trust bundle URI, trust pins, and that the trust bundle file exists and is a regular file.
- **validate_other_svid_creds**: For an operator-provided MIS, checks that the SVID certificate and key paths are set and point to `.pem` files, based on the identity mode.
- **validate_wfm_client_vars**: Checks that `sandbox_branch` is defined and non-empty, and that `symphony_mmi_port` and `symphony_nbi_port` are valid TCP ports (`1-65535`). Used by `playbook_install_wfm_client.yaml`.

## Host preparation and base software

- **basic_utilities**: Installs the apt packages listed in `basic_utilities_packages` (git, curl, build tools, and others).
- **install_go**: Installs the Go version set in `go_version`, replacing an existing install if the version differs.
- **install_docker**: Removes legacy Docker packages, adds the Docker apt repo, installs pinned Docker Engine, Buildx, and Compose plugin, and holds those versions.
- **restart_docker**: Restarts the Docker service so it reloads the CA store after certificates change.
- **install_helm**: Installs the Helm version set in `helm_version` when it is missing or different.
- **install_k3s**: Installs the K3s version set in `k3s_version`, sets up the kubeconfig for the target user, and checks the installed version.
- **install_oras**: Installs the ORAS CLI at `oras_version`, used to push OCI artefacts.
- **install_harbor**: Installs Harbor. It creates a self-signed certificate if needed, renders `harbor.yml`, runs `prepare`, and starts the Harbor compose stack.
- **add_mis_domain**: Adds the MIS hostname (`mis_domain`) to `/etc/hosts`.
- **remove_mis_domain**: Removes the MIS hostname entry from `/etc/hosts`.
- **add_wfm_domain**: Adds the WFM (`wfm_domain`) and Harbor (`harbor_domain`) hostnames to `/etc/hosts` using the `wfm` host IP.
- **remove_wfm_domain**: Removes the WFM and Harbor hostname entries from `/etc/hosts`. Used by `playbook_uninstall_wfm_client.yaml` under `--tags hard`.

## Repositories

- **clone_sandbox**: Clones the sandbox repo (`sandbox_repo_url`, branch `sandbox_branch`) into `sandbox_clone_dir`.
- **remove_sandbox_repo**: Deletes the cloned sandbox directory. Used by `playbook_uninstall_wfm_client.yaml`.
- **clone_symphony**: Clones the Symphony repo. If the destination already exists and is not a Git repo, it preserves the existing content and merges it after cloning.
- **remove_symphony_repo**: Deletes the cloned Symphony directory.

## MIS (Identity Service)

- **prepare_mis**: Creates the MIS deployment directory, copies `docker-compose.yaml` and `configuration.json` into it, and resolves the MIS IP address.
- **generate_pki**: Resolves the MIS IP address and runs `pki_gen.sh` to generate the MIS certificates.
- **start_mis**: Starts MIS with Docker Compose and shows the output.
- **stop_mis**: Stops the MIS container if it is running.
- **show_mis_details**: Shows the MIS IP address, using the configured value or auto-detection from `hostname -I`.
- **download_trust_bundle**: Checks that the certs directory exists, fetches the MIS discovery document with retries, and downloads the trust bundle and CA certificate.
- **remove_mis_artifacts**: Removes the MIS deployment directory (`mis_deploy_dir`).

## Identity (SVID and CSR)

- **enrolled_mode_csr_gen**: In enrolled mode, runs `csr_gen.sh` on the remote host to create a key and CSR, then fetches the CSR to the control node.
- **enrolled_mode_identity_gen**: In enrolled mode, takes the CSR for one identity, uploads it to MIS, runs `svid-gen.sh` to sign it, and fetches the resulting SVID to the control node (`mint_and_fetch.yaml`).
- **installed_mode_identity_gen**: In installed mode, runs `svid-gen.sh` on MIS to create the key and SVID for one identity, then fetches the generated files to the control node (`mint_and_fetch.yaml`).
- **add_authorized_wfm_clients**: Checks the SPIFFE IDs of the allowed WFM clients and adds them to Symphony's `authorized-clients.json`.
- **place_file_on_remote**: Checks that a file exists on the control node and copies it to a given path on the remote host (with optional `dest_mode`, defaulting to `0644`). Used for certificates, keys, and trust files on WFM and WFM clients.

## Symphony (WFM)

- **symphony_mkdir**: Creates the Symphony certificates directory on the WFM host.
- **set_symphony_config**: Reads and parses the Symphony API config, then sets the discovery URL, trust anchor, trust pins, and trust bundle URI.
- **build_maestro_cli**: Builds the maestro CLI from the Symphony `cli` directory.
- **generate_symphony_nbi_cert**: Creates a CA and a self-signed certificate for the Symphony northbound interface, using an OpenSSL config template.
- **start_symphony**: Prepares the Symphony certificate and MIS directories, copies the Harbor CA, and starts the Symphony API container with Redis.
- **uninstall_symphony**: Stops and removes the Symphony compose stack and its volumes.

## Observability

- **start_observability_tools**: Adds the Helm repos and installs Prometheus, Grafana, Jaeger, and Loki into the `observability` namespace on WFM. Each release is installed only if it is missing.
- **uninstall_observability_tools**: Uninstalls the WFM observability Helm releases and removes the `observability` namespace.
- **start_wfm_client_observability**: Installs Promtail and OTEL Collector on `compose_client` (Docker Compose + `observability.service` systemd unit) or `helm_client` (Helm releases in `observability` namespace), forwarding logs, metrics, and traces to WFM.
- **uninstall_wfm_client_observability**: Stops and removes the client Promtail and OTEL Collector deployment (Docker Compose + systemd unit on `compose_client`, or Helm releases and values files on `helm_client` without deleting the shared `observability` namespace).

## WFM Client

- **configure_wfm_client**: Copies identity and MIS trust files into the client runtime `config/` directory, updates `config.yaml` (`wfm.sbiUrl`, `miaf.mis`, `runtimes`, `workloadTargetProfile.readFromFile`), and updates `profiles.json` (`margo.org/deployment/<compose|helm>` and unique `workloadTargetId`).
- **trust_harbor_docker**: Installs `harbor.crt` into the system CA store and `/etc/docker/certs.d/<harbor_domain>:<harbor_port>/ca.crt` on `compose_client`, restarting Docker when changed.
- **configure_k3s_harbor_coredns**: Configures K3s containerd Harbor CA trust (`ca.crt` + `hosts.toml`) and system CA trust on `helm_client`, and applies the `coredns-custom` ConfigMap in `kube-system` for `harbor_domain`, `wfm_domain`, and MIS domain hosts.
- **start_wfm_client_compose**: Pulls the WFM client container image (if needed), ensures the persistent `data/` directory exists, and starts `workload-fleet-management-client` via Docker Compose.
- **start_wfm_client_helm**: Pulls/imports the WFM client image into K3s containerd, applies the `workload-fleet-management-client-certs` Secret, runs `helm upgrade --install` with persistent storage and `profile.hostPath`, and verifies RBAC and pod/PVC status.

## OCI artefacts

- **upload_oci_artefacts**: Pushes the Nextcloud compose archive, the Nextcloud app package, and the custom OpenTelemetry image and chart to the Harbor OCI registry. Skips items that already exist unless forced.

## Uninstall roles

- **uninstall_harbor**: Stops and removes the Harbor compose stack and leftover containers and networks. It can also remove images and purge data, depending on settings.
- **uninstall_wfm_client_compose**: Stops and removes the `workload-fleet-management-client` Docker Compose stack and runtime config, optionally deleting `data/` when `purge_wfm_client_data` is true.
- **uninstall_wfm_client_helm**: Uninstalls the `workload-fleet-management-client` Helm release, deletes its ServiceAccount/RBAC/ConfigMap/Secret, removes `coredns-custom` and K3s Harbor containerd certs, and preserves the PVC unless `purge_wfm_client_data` is true.
- **uninstall_docker**: Stops and disables Docker services, removes Docker packages, and removes users from the `docker` group.
- **uninstall_go**: Removes the Go installation and its symlinks from `/usr/local/bin`.
- **uninstall_helm**: Removes the Helm binary.
- **uninstall_k3s**: Runs the K3s uninstall script if it is present and sets the kubeconfig path for the target user.
- **uninstall_oras**: Removes the ORAS binary.
- **uninstall_basic_utilities**: Removes the apt packages from `basic_utilities_packages`.
