#!/usr/bin/env bash
#
# Installs ansible-core via pipx on Ubuntu 24.04.
# Run as a regular user (not root). sudo is invoked only where needed.

set -euo pipefail

ANSIBLE_CORE_VERSION="${ANSIBLE_CORE_VERSION:-2.21.7}"
REQUIRED_UBUNTU_VERSION="24.04"

log()  { printf '[INFO] %s\n' "$*"; }
err()  { printf '[ERROR] %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

# --- Preflight checks --------------------------------------------------------

if [[ "${EUID}" -eq 0 ]]; then
    die "Do not run this script as root. Run it as your normal user; sudo is used where required."
fi

if [[ ! -r /etc/os-release ]]; then
    die "Cannot read /etc/os-release; unsupported system."
fi

# shellcheck disable=SC1091
. /etc/os-release
if [[ "${ID:-}" != "ubuntu" || "${VERSION_ID:-}" != "${REQUIRED_UBUNTU_VERSION}" ]]; then
    die "This installer targets Ubuntu ${REQUIRED_UBUNTU_VERSION}; detected ${PRETTY_NAME:-unknown}."
fi

if ! command -v sudo >/dev/null 2>&1; then
    die "sudo is required but not installed."
fi

# --- Install system packages -------------------------------------------------

log "Updating apt package index..."
sudo apt-get update -y

log "Installing required packages (python-is-python3, pipx)..."
sudo apt-get install -y python-is-python3 pipx

# --- Install ansible-core via pipx -------------------------------------------

log "Ensuring pipx binary directory is on PATH..."
pipx ensurepath >/dev/null
export PATH="${HOME}/.local/bin:${PATH}"

log "Installing ansible-core==${ANSIBLE_CORE_VERSION} via pipx..."
pipx install --force "ansible-core==${ANSIBLE_CORE_VERSION}"

# --- Verify ------------------------------------------------------------------

if ! command -v ansible >/dev/null 2>&1; then
    die "ansible not found on PATH after installation. Open a new shell or run: source ~/.bashrc"
fi

log "Verification:"
ansible --version

log "Ansible ${ANSIBLE_CORE_VERSION} installed successfully."
log "If 'ansible' is not found in new shells, run: source ~/.bashrc"