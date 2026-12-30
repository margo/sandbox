# MIS Installer

Ansible playbooks to install and uninstall Sandbox using ansible scripts.

## Prerequisites

- Ubuntu 24.04 on the control node
- SSH access to target hosts (remote installs)
- Run commands from the `ansible-installer` directory

### 1. Install Ansible on the control node

Run once on the control node as a regular user (not root). The script uses `sudo` where needed:

```bash
cd ansible-installer
./install_ansible.sh
```

The script installs `python-is-python3`, `pipx`, and `ansible-core` (default `2.21.7`; override with `ANSIBLE_CORE_VERSION`). If `ansible` is not found in a new shell, run `source ~/.bashrc`.

### 2. Install the required Ansible collections

```bash
ansible-galaxy collection install -r requirements.yaml
```

## Inventories

| Inventory | Use case |
|---|---|
| `inventories/test_hosts.yaml` | Local installation on the current machine |
| `inventories/hosts.yaml` | Remote installation on target hosts |

`ansible_host` in these inventories should be the first IP address returned by `hostname -I` command on respective hosts (on same host you can use same IP everywhere.)

Installation commands should be run from `sandbox/ansible-installer` directory

## Install MIS

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_install_mis.yaml --ask-become-pass
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_mis.yaml --ask-become-pass
```

## Uninstall MIS

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_mis.yaml --ask-become-pass
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_mis.yaml --ask-become-pass
```

## Uninstall MIS (Hard)

Also removes Docker, Go, and basic utilities. Roles tagged `never` run only when explicitly requested.

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_mis.yaml --ask-become-pass --tags hard
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_mis.yaml --ask-become-pass --tags hard
```

> **Warning:** Hard uninstall removes shared tools (Docker, Go, utilities) and may affect other services on the host. Do it at your own risk.

## Install WFM

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_install_wfm.yaml
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_wfm.yaml
```

## Uninstall WFM

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_wfm.yaml --ask-become-pass
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm.yaml --ask-become-pass
```

## Uninstall WFM (Hard)

Also removes Helm, ORAS, K3s, Docker, Go, and basic utilities. Roles tagged `never` run only when `--tags hard` is passed.

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_wfm.yaml --ask-become-pass --tags hard
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm.yaml --ask-become-pass --tags hard
```

> **Warning:** Hard uninstall removes shared tools (K3s, Docker, Go, Helm, utilities) and may affect other services on the host. Do it at your own risk.

## Install WFM Client

Installs and starts both `compose_client` (Docker Compose) and `helm_client` (K3s Helm), including device-side observability (`promtail` and `otel-collector`).

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_install_wfm_client.yaml --ask-become-pass
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_wfm_client.yaml --ask-become-pass
```

To install only one client (keeping `wfm`/`mis` helper plays active):
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_wfm_client.yaml --tags compose_client --ask-become-pass
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_wfm_client.yaml --tags helm_client --ask-become-pass
```

> **Note (`mis_type: other` + `enrolled` mode):** Generate the client CSRs first with `ansible-playbook -i inventories/hosts.yaml playbooks/playbook_generate_identity_csr_enrolled.yaml --tags compose-client,helm-client`, mint the SVIDs on your external MIS, set `svid_cert_chain_path` in `inventories/group_vars/all.yaml`, and then run `playbook_install_wfm_client.yaml`.

## Uninstall WFM Client

Stops and removes the WFM clients, device observability (`promtail` and `otel-collector`), and cloned `~/sandbox` directory while preserving `~/certs` and persistent data/PVCs by default (pass `-e purge_client_data=true` to delete data/PVCs).

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --ask-become-pass
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --ask-become-pass
```

To uninstall only one client:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --limit compose_client --ask-become-pass
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --limit helm_client --ask-become-pass
```

## Uninstall WFM Client (Hard)

Also purges client persistent data/PVCs, `~/certs`, Harbor CA system trust, `/etc/hosts` entries, Helm, K3s, Docker, Go, and basic utilities. Roles tagged `never` run only when `--tags hard` is passed.

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --ask-become-pass --tags hard
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_wfm_client.yaml --ask-become-pass --tags hard
```

> **Warning:** Hard uninstall removes shared tools (K3s, Docker, Go, Helm, utilities) and device identity certificates (`~/certs`), and may affect other services on the host. Do it at your own risk.