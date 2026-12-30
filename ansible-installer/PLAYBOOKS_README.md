# Playbooks

This document describes each playbook in `playbooks/`: its purpose, the hosts it targets, and the main steps it runs. Roles are described in [ROLES_README.md](ROLES_README.md). Variables are described in [VARIABLES_README.md](VARIABLES_README.md).

## Summary

| Playbook | Purpose | Target hosts |
|----------|---------|--------------|
| [playbook_install_mis.yaml](playbooks/playbook_install_mis.yaml) | Installs and starts the sandbox MIS | `mis` |
| [playbook_install_wfm.yaml](playbooks/playbook_install_wfm.yaml) | Installs and configures WFM (Symphony), including identity setup | `wfm` (and `mis` for identity steps) |
| [playbook_install_wfm_client.yaml](playbooks/playbook_install_wfm_client.yaml) | Installs, configures, and starts WFM Clients (`compose_client`, `helm_client`) and device observability | `compose_client`, `helm_client` (plus `wfm` and `mis` for Harbor CA/identity steps) |
| [playbook_uninstall_mis.yaml](playbooks/playbook_uninstall_mis.yaml) | Stops and removes MIS | `mis` |
| [playbook_uninstall_wfm.yaml](playbooks/playbook_uninstall_wfm.yaml) | Stops and removes WFM and its dependencies | `wfm` |
| [playbook_uninstall_wfm_client.yaml](playbooks/playbook_uninstall_wfm_client.yaml) | Stops and removes WFM Clients, device observability, and dependencies | `compose_client`, `helm_client` |
| [playbook_get_static_trustbundle.yaml](playbooks/playbook_get_static_trustbundle.yaml) | Downloads the trust bundle from MIS to the control node | `mis` |
| [playbook_get_trust_anchor.yaml](playbooks/playbook_get_trust_anchor.yaml) | Downloads the trust anchor (CA certificate) from MIS to the control node | `mis` |
| [playbook_generate_identity_installed.yaml](playbooks/playbook_generate_identity_installed.yaml) | Generates SVIDs on MIS for WFM and both clients (installed mode) | `mis` |
| [playbook_generate_identity_csr_enrolled.yaml](playbooks/playbook_generate_identity_csr_enrolled.yaml) | Generates CSRs on WFM, compose client, and helm client (enrolled mode) | `wfm`, `compose_client`, `helm_client` |
| [playbook_generate_identity_svid_enrolled.yaml](playbooks/playbook_generate_identity_svid_enrolled.yaml) | Signs the CSRs on MIS to produce SVIDs (enrolled mode) | `mis` |

Most playbooks run a `preflight` check first. It confirms the host is Ubuntu 24.04 on a supported architecture.

## playbook_install_mis.yaml

**Purpose:** Install the sandbox MIS on the `mis` host.

**Steps (in order):**

1. Run preflight and validate the trust domain.
2. Add the MIS hostname to `/etc/hosts` (`add_mis_domain`).
3. Install base utilities, Go, and Docker.
4. Clone the sandbox repo, prepare MIS files, and generate PKI.
5. Start MIS with Docker Compose.
6. Download the trust bundle and show MIS details.

**Tags:** `mis_prerequisites`, `prepare_mis`, `mis_install`, `download_trust_bundle`.

## playbook_install_wfm.yaml

**Purpose:** Install WFM (Symphony) on the `wfm` host and set up its identity. This is the largest playbook. It runs in several parts.

**Part 1: prerequisites and preparation**

1. Run preflight and validate identity variables.
2. Validate the MIS configuration. For `mis_type: other`, it checks the operator MIS config and SVID credentials. For `mis_type: sandbox`, it checks the trust domain and identity mode.
3. Install prerequisites: `/etc/hosts` entries, base utilities, Go, Docker, Helm, K3s, ORAS, Harbor, and a Docker restart.
4. Clone the sandbox and Symphony repos, create the Symphony directories, and upload OCI artefacts to Harbor.

**Identity steps (run in the middle, tagged `identity`)**

5. Import `playbook_get_static_trustbundle.yaml` and `playbook_get_trust_anchor.yaml` (sandbox MIS only).
6. Copy the trust bundle and trust anchor from the control node to the WFM host.
7. Generate the identity on MIS. Installed mode uses `installed_mode_identity_gen`. Enrolled mode generates a CSR on WFM (`enrolled_mode_csr_gen`) and signs it on MIS (`enrolled_mode_identity_gen`).
8. Copy the generated identity files from the control node to WFM.

**Part 2: configuration and start**

9. Configure Symphony with the discovery URL, trust anchor, trust pins, and trust bundle (`set_symphony_config`).
10. Place operator-provided files on the host when `mis_type` is `other`.
11. Authorize the WFM clients (`add_authorized_wfm_clients`).
12. Build the maestro CLI and generate the NBI certificate.
13. Start Symphony and the observability stack.

**Tags:** `wfm_prerequisites`, `prepare_wfm`, `oci_packages`, `identity`, `configure_symphony`, `start_symphony`, `observability`.

## playbook_install_wfm_client.yaml

**Purpose:** Install, configure, and start the WFM Clients on `compose_client` (Docker Compose) and `helm_client` (K3s Helm), including device-side observability (`promtail` + `otel-collector`).

**Part 1: prerequisites and preparation**

1. Run `preflight`, `validate_identity_vars`, and `validate_wfm_client_vars` (`sandbox_branch`, `symphony_mmi_port`, `symphony_nbi_port`).
2. Validate MIS configuration (`validate_other_mis_conf` + `validate_other_svid_creds` for `other`, or `validate_trustdomain` + `validate_identity_mode` for `sandbox`).
3. Install prerequisites on `compose_client` (`/etc/hosts` entries, base utilities, Go, Docker) and `helm_client` (also Helm and K3s), then clone the sandbox repo (`clone_sandbox`).
4. Fetch `harbor.crt` from the `wfm` host to `output/harbor/` on the control node.

**Identity steps (run in the middle, tagged `identity`)**

5. Import `playbook_get_static_trustbundle.yaml` and `playbook_get_trust_anchor.yaml` (sandbox MIS only).
6. In `sandbox` + `enrolled` mode, generate the key and CSR on each client (`enrolled_mode_csr_gen`) and sign it on `mis` (`enrolled_mode_identity_gen`). In `sandbox` + `installed` mode, mint the key and SVID on `mis` (`installed_mode_identity_gen`).
7. Copy `harbor.crt`, trust bundle, optional trust anchor, SVID certificate, and (in `installed` mode) private key from the control node to each client using `place_file_on_remote`.

**Part 2: configuration, start, and observability**

8. Configure Harbor CA trust (`trust_harbor_docker` on `compose_client`; `configure_k3s_harbor_coredns` for containerd Harbor trust + `coredns-custom` on `helm_client`).
9. Configure `config.yaml` (`wfm.sbiUrl`, `miaf.mis`, `runtimes`, `workloadTargetProfile.readFromFile`) and `profiles.json` (`configure_wfm_client`).
10. Start the WFM Client (`start_wfm_client_compose` or `start_wfm_client_helm`) and device-side observability (`start_wfm_client_observability`).

**Tags:** `wfm_client_prerequisites`, `prepare_wfm_client`, `harbor_cert`, `identity`, `configure_wfm_client`, `start_wfm_client`, `observability`, `compose_client`, `helm_client`.

## playbook_uninstall_mis.yaml

**Purpose:** Remove the sandbox MIS.

**Steps:**

1. Stop the MIS container (`stop_mis`).
2. Remove the MIS deployment directory (`remove_mis_artifacts`).
3. Remove the MIS `/etc/hosts` entry (`remove_mis_domain`).
4. Delete the generated SVID and CSR directories on the MIS host.

**Hard-removal tags (`never, hard`):** Docker, Go, and basic utilities are removed only when these tags are requested explicitly.

## playbook_uninstall_wfm.yaml

**Purpose:** Remove WFM and its dependencies from the `wfm` host.

**Steps:**

1. Remove the observability stack (`uninstall_observability_tools`).
2. Remove Symphony containers and the Symphony repo.
3. Remove Harbor.

**Hard-removal tags (`never, hard`):** Helm, ORAS, K3s, Docker, Go, and basic utilities are removed only when these tags are requested explicitly.

## playbook_uninstall_wfm_client.yaml

**Purpose:** Stop and remove the WFM Clients, device observability, and cloned sandbox repo from `compose_client` and `helm_client`.

**Steps:**

1. Remove device-side observability (`uninstall_wfm_client_observability`: stops `observability.service` and Compose stack on `compose_client`; uninstalls `promtail` and `otel-collector` Helm releases on `helm_client`).
2. Stop and remove the WFM Client (`uninstall_wfm_client_compose` or `uninstall_wfm_client_helm`). Persistent data (`data/` and K3s PVC) is preserved by default unless `-e purge_client_data=true` or `--tags hard` is passed.
3. Remove the cloned sandbox directory (`remove_sandbox_repo`).

**Hard-removal tags (`never, hard`):** Also purges persistent client data/PVC, `~/certs`, Harbor CA system trust, `/etc/hosts` entries (`remove_wfm_domain`, `remove_mis_domain`), Helm, K3s, Docker, Go, and basic utilities.

## playbook_get_static_trustbundle.yaml

**Purpose:** Download the static trust bundle (`trust-bundle.json`) from MIS to `output/trustbundle/` on the control node.

**Steps:** Run `download_trust_bundle` on `mis`, create the local directory, and fetch the bundle file.

This playbook is imported by `playbook_install_wfm.yaml` when `mis_type` is `sandbox`.

## playbook_get_trust_anchor.yaml

**Purpose:** Download the trust anchor (`https-ca.crt`) from MIS to `output/trustanchor/` on the control node.

**Steps:** Run `download_trust_bundle` on `mis`, create the local directory, and fetch the CA certificate.

This playbook is imported by `playbook_install_wfm.yaml` when `mis_type` is `sandbox`.

## playbook_generate_identity_installed.yaml

**Purpose:** Generate SVIDs on MIS for all three identities in installed mode. MIS creates the key and the SVID.

**Identities:** `wfm`, `compose-client`, and `helm-client`. Each has its own tag (`wfm`, `compose_client`, `helm_client`).

## playbook_generate_identity_csr_enrolled.yaml

**Purpose:** Generate a private key and CSR for each identity in enrolled mode. The key stays on the client host, and only the CSR is copied to `output/csr/` on the control node.

**Hosts and output:**

| Host | Remote CSR directory | Local output |
|------|---------------------|--------------|
| `wfm` | Symphony certificates directory | `output/csr/wfm` |
| `compose_client` | `~/certs/compose-identity` | `output/csr/compose-client` |
| `helm_client` | `~/certs/helm-identity` | `output/csr/helm-client` |

## playbook_generate_identity_svid_enrolled.yaml

**Purpose:** Sign the CSRs from the previous playbook on MIS to produce SVIDs in enrolled mode.

**Steps:** For each identity (`wfm`, `compose-client`, `helm-client`), run `enrolled_mode_identity_gen`. It uploads the CSR to MIS, signs it, and fetches the SVID back to the control node.

## Notes

- The MIS and WFM hosts share one IP address in `inventories/hosts.yaml`.
- The header comments in some identity playbooks refer to `generate_svids.yaml`. That is the old file name. The current playbooks are the ones listed above.
