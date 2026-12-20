# MIS Installer

Ansible playbooks to install and uninstall Sandbox using ansible scripts.

## Prerequisites

- Ansible installed on the control node
- SSH access to target hosts (remote installs)
- Run commands from the `ansible-installer` directory
- `ansible-galaxy collection install -r requirements.yaml`

## Inventories

| Inventory | Use case |
|---|---|
| `inventories/test_hosts.yaml` | Local installation on the current machine |
| `inventories/hosts.yaml` | Remote installation on target hosts |

Installation commands should be run from `sandbox/ansible-installer` directory

## Install MIS

Local:
```bash
ansible-playbook -i inventories/test_hosts.yaml playbooks/playbook_install_mis.yaml
```

Remote:
```bash
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_install_mis.yaml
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
ansible-playbook -i inventories/hosts.yaml playbooks/playbook_uninstall_mis.yaml --ask-become-pass
```

> **Warning:** Hard uninstall removes shared tools (Docker, Go, utilities) and may affect other services on the host.