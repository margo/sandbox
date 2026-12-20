# Roles

This document lists every role in `roles/` with a short summary of what it does. Roles are grouped by purpose. Playbooks that use each role are described in [PLAYBOOKS_README.md](PLAYBOOKS_README.md).

## Validation

- **preflight**: Checks that the host is a supported OS (Ubuntu 24.04) and architecture (`x86_64` or `aarch64`). Runs as a pre-task in almost every playbook.
- **validate_trustdomain**: Checks that the `trustdomain` value is a valid host name with no user info. Used before MIS install and WFM setup.
- **validate_identity_vars**: Checks that `identity.mis_type` is one of the allowed values.
- **validate_identity_mode**: Checks that `identity_type` is valid and that the matching client's `mode` (`enrolled` or `installed`) is valid.
- **validate_other_mis_conf**: For an operator-provided MIS, checks the discovery URL, trust bundle URI, trust pins, and that the trust bundle file exists and is a regular file.
- **validate_other_svid_creds**: For an operator-provided MIS, checks that the SVID certificate and key paths are set and point to `.pem` files, based on the identity mode.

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
- **remove_wfm_domain**: Removes the WFM and Harbor hostname entries from `/etc/hosts`. Not referenced by any playbook in this installer.

## Repositories

- **clone_sandbox**: Clones the sandbox repo (`sandbox_repo_url`, branch `sandbox_branch`) into `sandbox_clone_dir`.
- **remove_sandbox_repo**: Deletes the cloned sandbox directory. Not referenced by any playbook in this installer.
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
- **place_file_on_remote**: Checks that a file exists on the control node and copies it to a given path on the remote host. Used for operator-provided certificates, keys, and trust files.

## Symphony (WFM)

- **symphony_mkdir**: Creates the Symphony certificates directory on the WFM host.
- **set_symphony_config**: Reads and parses the Symphony API config, then sets the discovery URL, trust anchor, trust pins, and trust bundle URI.
- **build_maestro_cli**: Builds the maestro CLI from the Symphony `cli` directory.
- **generate_symphony_nbi_cert**: Creates a CA and a self-signed certificate for the Symphony northbound interface, using an OpenSSL config template.
- **start_symphony**: Prepares the Symphony certificate and MIS directories, copies the Harbor CA, and starts the Symphony API container with Redis.
- **uninstall_symphony**: Stops and removes the Symphony compose stack and its volumes.

## Observability

- **start_observability_tools**: Adds the Helm repos and installs Prometheus, Grafana, Jaeger, and Loki into the `observability` namespace. Each release is installed only if it is missing.
- **uninstall_observability_tools**: Uninstalls the observability Helm releases and removes the `observability` namespace.

## OCI artefacts

- **upload_oci_artefacts**: Pushes the Nextcloud compose archive, the Nextcloud app package, and the custom OpenTelemetry image and chart to the Harbor OCI registry. Skips items that already exist unless forced.

## Uninstall roles

- **uninstall_harbor**: Stops and removes the Harbor compose stack and leftover containers and networks. It can also remove images and purge data, depending on settings.
- **uninstall_docker**: Stops and disables Docker services, removes Docker packages, and removes users from the `docker` group.
- **uninstall_go**: Removes the Go installation and its symlinks from `/usr/local/bin`.
- **uninstall_helm**: Removes the Helm binary.
- **uninstall_k3s**: Runs the K3s uninstall script if it is present and sets the kubeconfig path for the target user.
- **uninstall_oras**: Removes the ORAS binary.
- **uninstall_basic_utilities**: Removes the apt packages from `basic_utilities_packages`.
