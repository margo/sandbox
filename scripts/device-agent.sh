#!/bin/bash
set -e
export PATH="$PATH:/usr/local/go/bin"

# ----------------------------
# Load environment file
# ----------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


load_device_agent_env() {

  if [[ -n "$_DEVICE_ENV_LOADED" ]]; then
    return 0
  fi
  export _DEVICE_ENV_LOADED=1

  local device="${1:-${DEVICE_TYPE:-}}"

  if [[ -z "$device" ]]; then
    echo "Select device type:"
    echo "  1) Docker"
    echo "  2) K3s"
    echo -n "Enter choice [1-2]: "
    read -r choice

    case "$choice" in
      1) device="docker" ;;
      2) device="k3s" ;;
      *)
        echo "[ERROR] Invalid choice (expected 1 or 2)"
        return 1
        ;;
    esac
  fi

  device="${device,,}"

  if [[ "$device" != "docker" && "$device" != "k3s" ]]; then
    echo "[ERROR] Invalid device type: '$device'"
    return 1
  fi

  local env_file="$SCRIPT_DIR/device-agent.env"
  if [[ ! -f "$env_file" ]]; then
    echo "[ERROR] Env file not found: $env_file"
    return 1
  fi

  export DEVICE_TYPE="$device"

  echo "[INFO] Device type selected: $DEVICE_TYPE"
  #echo "[INFO] Loading environment: $env_file"

  set -a
  source "$env_file"
  set +a
}
load_device_agent_env "$1" 2>/dev/null || true

# ----------------------------
# Environment & Validation Functions
# ----------------------------

#--- Github Settings to pull the code (can be overridden via env)
GITHUB_USER="${GITHUB_USER:-}"  # Set via env or leave empty
GITHUB_TOKEN="${GITHUB_TOKEN:-}"  # Set via env or leave empty

#--- harbor settings (can be overridden via env)
EXPOSED_HARBOR_HOST="${EXPOSED_HARBOR_HOST:-localhost}"
EXPOSED_HARBOR_PORT="${EXPOSED_HARBOR_PORT:-8443}"

#--- branch details (can be overridden via env)
SANDBOX_REPO_BRANCH="${SANDBOX_REPO_BRANCH:-dev-sprint-6}"
WFM_HOST="${WFM_HOST:-localhost}"
WFM_PORT="${WFM_PORT:-8084}" #8084 we are referring to SBI (Margo Management Interface) port here


#--- Registry settings (can be overridden via env)
REGISTRY_URL="${REGISTRY_URL:-http://${EXPOSED_HARBOR_HOST}:${EXPOSED_HARBOR_PORT}}"
REGISTRY_USER="${REGISTRY_USER:-admin}"
REGISTRY_PASS="${REGISTRY_PASS:-Harbor12345}"

# variables for observability stack
NAMESPACE_OBSERVABILITY="observability"
PROMTAIL_RELEASE="promtail"
OTEL_RELEASE="otel-collector"

# Pinned software versions (can be overridden via env)
DOCKER_VERSION="${DOCKER_VERSION:-29.1.2}"
DOCKER_COMPOSE_VERSION="${DOCKER_COMPOSE_VERSION:-5.0.0}"

# Stable version as of December 2024
K3S_VERSION="${K3S_VERSION:-v1.31.4+k3s1}"

if [[ "$DEVICE_TYPE" == "docker" ]]; then
  WFMCLIENT_TRUST_BUNDLE_DIR="${WFMCLIENT_TRUST_BUNDLE_DIR:-"$HOME/sandbox/docker-compose/config/mis"}"
else
  WFMCLIENT_TRUST_BUNDLE_DIR="${WFMCLIENT_TRUST_BUNDLE_DIR:-"$HOME/sandbox/helmchart/config/mis"}"
fi
# ----------------------------
# GHCR Image References
# ----------------------------
GHCR_REGISTRY="ghcr.io"
GHCR_ORG="margo"
workload_Fleet_Management_Client_IMAGE="margo.org/workload-fleet-management-client"
workload_Fleet_Management_Client_IMAGE_TAG="latest"
workload_Fleet_Management_Client_IMAGE_REF="${GHCR_REGISTRY}/${GHCR_ORG}/${workload_Fleet_Management_Client_IMAGE}:${workload_Fleet_Management_Client_IMAGE_TAG}"

# Load shared library
source "${SCRIPT_DIR}/lib/common.sh"

# Load all WFM modules
source "${SCRIPT_DIR}/modules/docker.sh"
source "${SCRIPT_DIR}/modules/go.sh"
source "${SCRIPT_DIR}/modules/helm.sh"
source "${SCRIPT_DIR}/modules/repositories.sh"
source "${SCRIPT_DIR}/modules/k3s.sh"
source "${SCRIPT_DIR}/modules/harbor.sh"
source "${SCRIPT_DIR}/modules/certificates.sh"
source "${SCRIPT_DIR}/modules/agent.sh"
source "${SCRIPT_DIR}/modules/observability.sh"
source "${SCRIPT_DIR}/modules/dns-host-config.sh"
source "${SCRIPT_DIR}/modules/manage-spiffe-ids.sh"

export GOINSECURE='github.com/margo/*'
export GONOPROXY='github.com/margo/*'
export GONOSUMDB='github.com/margo/*'
export GOPRIVATE='github.com/margo/*'

YQ_VERSION="v4.54.3"
YQ_ARCH="$(detect_arch)" || return 1

validate_pre_required_vars() {
  local required_vars=("SANDBOX_REPO_BRANCH" "WFM_HOST" "WFM_PORT")
  for var in "${required_vars[@]}"; do
    if [ -z "${!var}" ]; then
      echo "Error: Required environment variable $var is not set"
      exit 1
    fi
  done
}

validate_start_required_vars() {
  local required_vars=("WFM_HOST" "WFM_PORT")
  for var in "${required_vars[@]}"; do
    if [ -z "${!var}" ]; then
      echo "Error: Required environment variable $var is not set"
      exit 1
    fi
  done
}

# ----------------------------
# Trust Pin Configuration Function
# ----------------------------
apply_trust_pins_if_present() {
  local trust_pin_file="$1"
  local config_yaml="$2"

  # If file doesn't exist or is empty — strip any pre-existing trustPins from YAML
  if [[ ! -f "$trust_pin_file" ]] || [[ ! -s "$trust_pin_file" ]]; then
    if [[ -f "$config_yaml" ]]; then
      echo "[INFO] Trust pin file absent or empty. Removing trustPins from '$config_yaml' if present..."
      yq -i 'del(.miaf.mis.trustPins)' "$config_yaml" \
        || { echo "[ERROR] yq failed to remove trustPins from '$config_yaml'"; return 1; }
      echo "[INFO] trustPins key removed (or was already absent)."
    fi
    return 0
  fi

  echo "[INFO] Trust pin file found: $trust_pin_file"

  # Read non-empty lines into an array
  local trust_pins=()
  while IFS= read -r line; do
    [[ -z "${line// /}" ]] && continue
    trust_pins+=("$line")
  done < "$trust_pin_file"

  # Nothing useful after filtering blanks — remove key defensively
  if [[ ${#trust_pins[@]} -eq 0 ]]; then
    echo "[INFO] Trust pin file contains only blank lines. Removing trustPins key if present..."
    if [[ -f "$config_yaml" ]]; then
      yq -i 'del(.miaf.mis.trustPins)' "$config_yaml" \
        || { echo "[ERROR] yq failed to remove trustPins from '$config_yaml'"; return 1; }
      echo "[INFO] trustPins key removed (or was already absent)."
    fi
    return 0
  fi

  if [[ ! -f "$config_yaml" ]]; then
    echo "[ERROR] config.yaml not found at: $config_yaml"
    return 1
  fi

  echo "[INFO] Applying ${#trust_pins[@]} trust pin(s) to $config_yaml"

  # Wipe existing key (handles both absent and pre-configured cases)
  yq -i 'del(.miaf.mis.trustPins)' "$config_yaml"

  # Initialise as empty array first
  yq -i '.miaf.mis.trustPins = []' "$config_yaml"

  # Append each pin safely via env() — handles '/', '=', and other special chars
  for pin in "${trust_pins[@]}"; do
    TRUST_PIN="$pin" yq -i '.miaf.mis.trustPins += [env(TRUST_PIN)]' "$config_yaml"
  done

  echo "[INFO] Trust pins written to miaf.mis.trustPins in $config_yaml ✓"
}

# ----------------------------
# MIS URL Validation & config.yaml Update Function
# ----------------------------

# Extracts the host (without scheme, port, path, or credentials) from a URL
extract_host_from_url() {
  local url="$1"
  local hostport="${url#*://}"
  hostport="${hostport%%/*}"
  hostport="${hostport##*@}"

  if [[ "$hostport" == \[* ]]; then
    # IPv6 literal in brackets, e.g. [::1]:9443
    hostport="${hostport#\[}"
    echo "${hostport%%]*}"
  else
    echo "${hostport%%:*}"
  fi
}

# Returns 0 if host is an IPv4 or IPv6 address, 1 otherwise (domain name)
is_ip_host() {
  local host="$1"
  [[ "$host" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] && return 0
  [[ "$host" == *:* ]] && return 0
  return 1
}

validate_and_apply_mis_urls() {
  local config_yaml="$HOME/sandbox/poc/device/agent/config/config.yaml"
  local mis_src_dir="$HOME/certs/"
  local https_ca_file="$mis_src_dir/https-ca.crt"
  local trust_pin_file="$mis_src_dir/https-ca-trust-pin.txt"

  local need_ca=false
  local need_pin=false
  local host

  # ── Step 1: Classify each optional URL (domain → CA, IP → trust pin) ─────
  if [[ -n "${MIS_DISCOVERY_URL:-}" ]]; then
    host="$(extract_host_from_url "$MIS_DISCOVERY_URL")"
    if is_ip_host "$host"; then need_pin=true; else need_ca=true; fi
    echo "[INFO] MIS_DISCOVERY_URL set (host: $host)"
  fi

  if [[ -n "${MIS_TRUSTBUNDLE_URI:-}" ]]; then
    host="$(extract_host_from_url "$MIS_TRUSTBUNDLE_URI")"
    if is_ip_host "$host"; then need_pin=true; else need_ca=true; fi
    echo "[INFO] MIS_TRUSTBUNDLE_URI set (host: $host)"
  fi

  # ── Step 2: Validate required files ──────────────────────────────────────
  if [[ "$need_ca" == true ]]; then
    if [[ ! -s "$https_ca_file" ]]; then
      echo "[ERROR] Domain name used in MIS URL; required non-empty file not found: $https_ca_file"
      return 1
    fi
    echo "[INFO] https-ca.crt validated: $https_ca_file ✓"
  fi

  if [[ "$need_pin" == true ]]; then
    if [[ ! -s "$trust_pin_file" ]]; then
      echo "[ERROR] IP address used in MIS URL; required non-empty file not found: $trust_pin_file"
      return 1
    fi
    echo "[INFO] https-ca-trust-pin.txt validated: $trust_pin_file ✓"
  fi

  # ── Step 3: Update config.yaml (set if present, remove if unset) ─────────
  if [[ ! -f "$config_yaml" ]]; then
    echo "[ERROR] config.yaml not found at: $config_yaml"
    return 1
  fi

  if [[ -n "${MIS_DISCOVERY_URL:-}" ]]; then
    echo "[INFO] Setting miaf.mis.discoveryDocumentURL in $config_yaml"
    DISCOVERY_URL_VAL="$MIS_DISCOVERY_URL" yq -i '.miaf.mis.discoveryDocumentURL = env(DISCOVERY_URL_VAL)' "$config_yaml" \
      || { echo "[ERROR] yq failed to set miaf.mis.discoveryDocumentURL"; return 1; }
  else
    echo "[INFO] MIS_DISCOVERY_URL unset. Removing miaf.mis.discoveryDocumentURL if present..."
    yq -i 'del(.miaf.mis.discoveryDocumentURL)' "$config_yaml" \
      || { echo "[ERROR] yq failed to remove miaf.mis.discoveryDocumentURL"; return 1; }
  fi

  if [[ -n "${MIS_TRUSTBUNDLE_URI:-}" ]]; then
    echo "[INFO] Setting miaf.mis.trustBundle.uri in $config_yaml"
    TRUSTBUNDLE_URI_VAL="$MIS_TRUSTBUNDLE_URI" yq -i '.miaf.mis.trustBundle.uri = env(TRUSTBUNDLE_URI_VAL)' "$config_yaml" \
      || { echo "[ERROR] yq failed to set miaf.mis.trustBundle.uri"; return 1; }
  else
    echo "[INFO] MIS_TRUSTBUNDLE_URI unset. Removing miaf.mis.trustBundle.uri if present..."
    yq -i 'del(.miaf.mis.trustBundle.uri)' "$config_yaml" \
      || { echo "[ERROR] yq failed to remove miaf.mis.trustBundle.uri"; return 1; }
  fi

  echo "[INFO] MIS URL configuration applied to config.yaml ✓"
}

# ----------------------------
# Certificate Validation & Copy Function
# ----------------------------
validate_and_copy_certs() {
  echo "Validating required certificates..."

  local certs_dir="$HOME/certs"
  local agent_config_dir="$HOME/sandbox/poc/device/agent/config"

  # ── Step 1: Common checks ────────────────────────────────────────────────
  if [[ ! -d "$certs_dir" ]]; then
    echo "[ERROR] Required directory not found: $certs_dir"
    return 1
  fi

  for cert_file in "$certs_dir/harbor.crt" "$certs_dir/trust-bundle.json"; do
    if [[ ! -f "$cert_file" ]]; then
      echo "[ERROR] Required certificate file/ trustbundle  not found: $cert_file"
      return 1
    fi
  done

    # ── https-ca.crt: optional ───────────────────────────────────────────────
    local https_ca_crt="$certs_dir/https-ca.crt"
    if [[ ! -f "$https_ca_crt" ]]; then
      echo "[INFO] https-ca.crt not found. Removing miaf.mis.trustAnchorPath from config.yaml if present..."
      local config_yaml="$agent_config_dir/config.yaml"
      if [[ -f "$config_yaml" ]]; then
        yq -i 'del(.miaf.mis.trustAnchorPath)' "$config_yaml" \
          || { echo "[ERROR] yq failed to remove miaf.mis.trustAnchorPath from '$config_yaml'"; return 1; }
        echo "[INFO] miaf.mis.trustAnchorPath removed (or was already absent)."
      else
        echo "[INFO] config.yaml not found at '$config_yaml', skipping key removal."
      fi
    fi

  # ── Step 2: Device-type-specific checks ──────────────────────────────────
  local identity_src_dir
  local identity_dst_dir

  if [[ "$DEVICE_TYPE" == "k3s" ]]; then
    identity_src_dir="$certs_dir/helm-identity"
    identity_dst_dir="$agent_config_dir/helm-identity"
  elif [[ "$DEVICE_TYPE" == "docker" ]]; then
    identity_src_dir="$certs_dir/compose-identity"
    identity_dst_dir="$agent_config_dir/compose-identity"
  else
    echo "[ERROR] Unknown DEVICE_TYPE: '$DEVICE_TYPE'. Expected 'k3s' or 'docker'."
    return 1
  fi

  for identity_file in "$identity_src_dir/payload-key.pem" "$identity_src_dir/payload-cert.pem"; do
    if [[ ! -f "$identity_file" ]]; then
      echo "[ERROR] Required identity file not found: $identity_file"
      return 1
    fi
  done

  echo "[INFO] All required certificate files found. ✓"

  # ── Step 3: Validate base config directory exists ─────────────────────────
  if [[ ! -d "$agent_config_dir" ]]; then
    echo "[ERROR] Base agent config directory must already exist: $agent_config_dir"
    return 1
  fi

  # ── Step 4: Copy identity certs ───────────────────────────────────────────
  echo "[INFO] Creating identity directory: $identity_dst_dir"
  mkdir -p "$identity_dst_dir" || {
    echo "[ERROR] Failed to create directory: $identity_dst_dir"
    return 1
  }

  echo "[INFO] Copying identity certificates to $identity_dst_dir"
  cp "$identity_src_dir/payload-key.pem"  "$identity_dst_dir/" || { echo "[ERROR] Failed to copy payload-key.pem";  return 1; }
  cp "$identity_src_dir/payload-cert.pem" "$identity_dst_dir/" || { echo "[ERROR] Failed to copy payload-cert.pem"; return 1; }

  # ── Step 5: Copy https-ca.crt (if present) and trust-bundle.json to mis directory ──────
  local mis_dst_dir="$agent_config_dir/mis"
  echo "[INFO] Creating MIS directory: $mis_dst_dir"
  mkdir -p "$mis_dst_dir" || {
    echo "[ERROR] Failed to create directory: $mis_dst_dir"
    return 1
  }

  if [[ -f "$https_ca_crt" ]]; then
    echo "[INFO] Copying https-ca.crt to $mis_dst_dir"
    cp "$https_ca_crt" "$mis_dst_dir/" || {
      echo "[ERROR] Failed to copy https-ca.crt"
      return 1
    }
  else
    echo "[INFO] Skipping https-ca.crt copy (file not present)."
  fi

  echo "[INFO] Copying trust-bundle.json to $mis_dst_dir"
  cp "$certs_dir/trust-bundle.json" "$mis_dst_dir/" || {
    echo "[ERROR] Failed to copy trust-bundle.json"
    return 1
  }

  # ── Step 6: Validate and apply MIS URLs to config.yaml ───────────────────
  validate_and_apply_mis_urls || return 1


  # ── Step 7: Apply trust pins if present ───────────────────────────────────
  local trust_pin_file="$certs_dir/https-ca-trust-pin.txt"
  local config_yaml="$agent_config_dir/config.yaml"
  apply_trust_pins_if_present "$trust_pin_file" "$config_yaml" || return 1

  echo "[INFO] Certificate validation and copy completed successfully. ✓"
}
# ----------------------------
# Go Installation Functions
# ----------------------------
install_basic_utilities() {
  sudo apt update -y
  sudo apt install -y curl git dos2unix build-essential gcc libc6-dev nano
  sudo wget "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${YQ_ARCH}" -O /usr/local/bin/yq
  sudo chmod +x /usr/local/bin/yq
  echo "Installation complete: curl, git, nano, and build tools installed."

  # Only install Helm for k3s device type
  if [ "$DEVICE_TYPE" = "k3s" ]; then
    INSTALL_HELM_V3_15_1=true
    HELM_VERSION="3.15.1"
    HELM_BIN_DIR="/usr/local/bin"
    install_helm
    echo "✅ Helm installed for k3s device"
  else
    echo "ℹ️ Skipping Helm installation for docker device type"
  fi
}


# ----------------------------
# Main Orchestration Functions
# ----------------------------
install_prerequisites() {
  echo "Installing prerequisites: k3s and others ..."
  validate_pre_required_vars
  install_go
  install_basic_utilities
  install_docker_and_compose
  clone_dev_repo
  validate_and_copy_certs
  # Only install k3s for k3s device type
  if [ "$DEVICE_TYPE" = "k3s" ]; then
    setup_k3s
    configure_harbor_trust_for_k3s
    echo "Waiting for k3s to stabilize..."
    sleep 5
    configure_coredns_hosts
  fi

  echo 'prerequisites installation completed.'
}


start_device_agent_docker() {
  echo "Building and starting workload-fleet-management-client ..."
  validate_start_required_vars
  update_agent_sbi_url
  build_device_agent_docker
  start_device_agent_docker_service
  echo 'workload-fleet-management-client docker-container started'
}

start_device_agent_kubernetes() {
  echo "Building and starting workload-fleet-management-client with ServiceAccount authentication..."
  validate_start_required_vars
  build_start_device_agent_k3s_service
  echo '✅ workload-fleet-management-client-pod started with ServiceAccount authentication'
}

stop_device_agent_docker() {
  echo "Stopping workload-fleet-management-client ..."
  stop_device_agent_service_docker
  echo "Device's Workload Fleet Management Client stopped"
}


uninstall_prerequisites() {
  cleanup_device_agent
}

create_observability_systemd_service() {
  echo "🔧 Creating systemd service for observability (OTEL + Promtail) auto-start..."

  local obs_dir="$HOME/sandbox/scripts/observability"

  # Create systemd unit file
  sudo tee /etc/systemd/system/observability.service > /dev/null <<EOF
[Unit]
Description=Margo Observability Stack (OTEL Collector + Promtail)
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=${obs_dir}
ExecStartPre=/bin/sleep 10
ExecStart=/usr/bin/docker compose -f docker-compose-observability.yml up -d
ExecStop=/usr/bin/docker compose -f docker-compose-observability.yml down
TimeoutStartSec=0

[Install]
WantedBy=multi-user.target
EOF

  # Reload systemd and enable the service so it runs at boot
  sudo systemctl daemon-reload
  sudo systemctl enable observability.service

  echo "✅ Observability systemd service created and enabled"
  echo "📋 Service will run: /usr/bin/docker compose -f docker-compose-observability.yml up -d"
  echo "📁 Working directory: ${obs_dir}"
}

cleanup_residual() {
  rm -rf "$HOME/sandbox"
  rm -rf "$HOME/symphony"
}


pause() {
  echo
  read -rp "Press Enter to continue..." _
}

generate_private_key_and_csr() {

  identity_dir="compose-identity"
  if [[ "$DEVICE_TYPE" == "k3s" ]]; then
    identity_dir="helm-identity"
  fi

  local certs_dir="${HOME}/certs/${identity_dir}"
  local csr_gen_script="${SCRIPT_DIR}/lib/mis/csr_gen.sh"

  # Verify csr_gen.sh exists and is executable
  if [[ ! -f "${csr_gen_script}" ]]; then
    echo "❌ csr_gen.sh not found at: ${csr_gen_script}"
    return 1
  fi
  chmod +x "${csr_gen_script}"

  echo ""
  echo "======================================================================="
  echo "🔐 Generate Private Key & CSR for WFM Client"
  echo "======================================================================="
  echo ""
  echo "  The SPIFFE ID is optional at this stage."
  echo "  Per MIAF §3, the SPIFFE ID in the CSR is advisory —"
  echo "  the MIS (CA) is authoritative and assigns the final identity"
  echo "  at SVID minting time."
  echo ""
  echo "  If provided, the SPIFFE ID must follow this format:"
  echo "    spiffe://<trust-domain>/margo/wfm/<wfm-id>/client/<wfm-client-id>"
  echo "  Example:"
  echo "    spiffe://margo.org/margo/wfm/my-wfm/client/my-client"
  echo ""

  # ── SPIFFE ID prompt (optional) ───────────────────────────────────────────
  local spiffe_id=""
  local spiffe_args=()

  while true; do
    read -p "  Enter SPIFFE ID (or press Enter to skip): " spiffe_id

    # User skipped — no SPIFFE ID
    if [[ -z "${spiffe_id// /}" ]]; then
      echo "  ℹ️  No SPIFFE ID provided. The MIS will prompt for it at the time of identity minting."
      spiffe_args=()
      break
    fi

    # Validate scheme
    if [[ "${spiffe_id}" != spiffe://* ]]; then
      echo "  ⚠️  SPIFFE ID must start with 'spiffe://'. Got: '${spiffe_id}'"
      continue
    fi

    # Validate expected path structure
    if [[ ! "${spiffe_id}" =~ ^spiffe://[a-z0-9._-]+/margo/wfm/[a-zA-Z0-9._-]+/client/[a-zA-Z0-9._-]+$ ]]; then
      echo "  ⚠️  SPIFFE ID does not match expected format:"
      echo "       spiffe://<trust-domain>/margo/wfm/<wfm-id>/client/<wfm-client-id>"
      echo "       Example: spiffe://margo.org/margo/wfm/my-wfm/client/my-client"
      continue
    fi

    echo "  ⚠️  Note: This SPIFFE ID is advisory. The MIS prompt may override it at minting."
    spiffe_args=(--spiffe-id "${spiffe_id}")
    break
  done

  # ── Check for existing key (renewal detection) ────────────────────────────
  local key_path="${certs_dir}/payload-key.pem"
  if [[ -f "${key_path}" ]]; then
    echo ""
    echo "  ℹ️  Existing key found at: ${key_path}"
    echo "      The existing key will be reused (renewal mode)."
    echo "      Only a fresh CSR will be generated."
  fi

  # ── Create output directory if it doesn't exist ───────────────────────────
  if [[ ! -d "${certs_dir}" ]]; then
    echo ""
    echo "🔄 Creating certificates directory: ${certs_dir}"
    mkdir -p "${certs_dir}" || {
      echo "❌ Failed to create directory: ${certs_dir}"
      return 1
    }
    echo "✅ Created directory: ${certs_dir}"
  fi

  echo ""
  echo "🔄 Generating CSR..."
  if [[ -n "${spiffe_id}" ]]; then
    echo "   SPIFFE ID  : ${spiffe_id} (advisory)"
  else
    echo "   SPIFFE ID  : not set"
  fi
  echo "   Output Dir : ${certs_dir}"
  echo ""

  # ── Invoke csr_gen.sh ─────────────────────────────────────────────────────
  "${csr_gen_script}" \
    "${spiffe_args[@]}" \
    --key-out "${certs_dir}/payload-key.pem" \
    --csr-out "${certs_dir}/payload-req.csr"

  local exit_code=$?
  if [[ ${exit_code} -ne 0 ]]; then
    echo ""
    echo "❌ Failed to generate CSR (exit code: ${exit_code})"
    return 1
  fi

  echo ""
  echo "======================================================================="
  echo "✅ Generation complete!"
  echo "   🔑 Private Key : ${certs_dir}/payload-key.pem"
  echo "   📄 CSR         : ${certs_dir}/payload-req.csr"
  echo ""
  echo "  Next steps:"
  echo "    • Submit ${certs_dir}/payload-req.csr to your MIS to mint an SVID"
  echo "    • The MIS will prompt & assign the final SPIFFE ID at minting time"
  echo "    • Place the returned SVID at: ${certs_dir}/payload-cert.pem"
  echo "======================================================================="
}

generate_svid_instructions() {
  if [[ "$DEVICE_TYPE" == "k3s" ]]; then
    show_svid_instructions "helm-client"
  else
    show_svid_instructions "docker-client"
  fi
}

update_workload_target_profile() {
  local runtime_subpath
  if [[ "$DEVICE_TYPE" == "docker" ]]; then
    runtime_subpath="docker-compose/config/profiles.json"
  else
    runtime_subpath="helmchart/config/profiles.json"
  fi

  local repo_root
  repo_root="$(cd "$SCRIPT_DIR/.." && pwd)"

  local profile_file=""
  local is_fallback=false

  for candidate in \
    "$HOME/sandbox/$runtime_subpath" \
    "$repo_root/$runtime_subpath"; do
    if [[ -f "$candidate" ]]; then
      profile_file="$candidate"
      break
    fi
  done

  if [[ -z "$profile_file" ]]; then
    for candidate in \
      "$HOME/sandbox/poc/device/agent/config/profiles.json" \
      "$repo_root/poc/device/agent/config/profiles.json"; do
      if [[ -f "$candidate" ]]; then
        profile_file="$candidate"
        is_fallback=true
        break
      fi
    done
  fi

  if [[ -z "$profile_file" ]]; then
    echo "[ERROR] profiles.json not found for device type '$DEVICE_TYPE'."
    return 1
  fi

  if [[ "$is_fallback" == true ]]; then
    echo "[WARN] Active runtime profiles.json not found at '$HOME/sandbox/$runtime_subpath'."
    echo "[INFO] Falling back to template profile file: $profile_file"
  fi

  if ! command -v nano >/dev/null 2>&1; then
    echo "[ERROR] 'nano' editor is not installed. Please install nano and try again."
    return 1
  fi

  local backup_file
  backup_file="$(mktemp)"
  cp "$profile_file" "$backup_file"

  echo "[INFO] Opening WorkloadTarget profile file in nano: $profile_file"

  while true; do
    if ! nano "$profile_file"; then
      echo "[ERROR] nano exited with an error. Restoring previous content."
      cp "$backup_file" "$profile_file"
      rm -f "$backup_file"
      return 1
    fi

    if cmp -s "$backup_file" "$profile_file"; then
      echo "[INFO] No changes made to $profile_file."
      break
    fi

    if command -v jq >/dev/null 2>&1; then
      if ! jq empty "$profile_file" >/dev/null 2>&1; then
        echo "[ERROR] Invalid JSON syntax in $profile_file."
        read -rp "Re-open in nano to fix? (y/N to revert): " retry_choice
        if [[ "$retry_choice" =~ ^[Yy]$ ]]; then
          continue
        else
          cp "$backup_file" "$profile_file"
          echo "[INFO] Reverted $profile_file to previous content."
          rm -f "$backup_file"
          return 1
        fi
      fi
    fi

    echo "[INFO] Updated WorkloadTarget profile characteristics in: $profile_file"
    break
  done

  rm -f "$backup_file"
}

# ----------------------------
# Menu Functions
# ----------------------------

show_menu() {
  echo "Choose an option:"
  echo "1) Install-prerequisites"
  echo "2) Uninstall-prerequisites"
  echo "3) WFM-Client-Start(docker-compose-device)"
  echo "4) WFM-Client-Stop(docker-compose-device)"
  echo "5) WFM-Client-Start(k3s-device)"
  echo "6) WFM-Client-Stop(k3s-device)"
  echo "7) WFM-Client-Status"
  echo "8) OTEL-collector-promtail-installation"
  echo "9) OTEL-collector-promtail-uninstallation"
  echo "10) cleanup-residual"
  echo "11) Generate Private Key & CSR (Enrolled Mode)"
  echo "12) Generate SVID certificate & key (Installed Mode)"
  echo "13) Update WorkloadTarget profile characteristics"
  echo "14) Exit"
  read -rp "Enter choice [1-14]: " choice
  case $choice in
    1) install_prerequisites;;
    2) uninstall_prerequisites;;
    3) start_device_agent_docker ;;
    4) stop_device_agent_docker ;;
    5) start_device_agent_kubernetes ;;
    6) stop_device_agent_kubernetes ;;
    7) show_status ;;
    8) install_otel_collector_promtail_wrapper ;;
    9) uninstall_otel_collector_promtail_wrapper ;;
    10) cleanup_residual ;;
    11) generate_private_key_and_csr ;;
    12) generate_svid_instructions ;;
    13) update_workload_target_profile || true ;;
    14) echo "👋 Goodbye!"; exit 0 ;;
    *) echo "Invalid choice" ;;
  esac

  pause
}
# ----------------------------
# Main Script Execution
# ----------------------------
main_loop() {
  while true; do
    show_menu
  done
}


if [[ -z "$1" ]]; then
  # No arguments - prompt for device type FIRST, then run interactive menu
  if ! load_device_agent_env; then
    echo "[ERROR] Failed to load  workload fleet management client ( WFM client)  environment"
    exit 1
  fi
  main_loop

elif [[ "$1" == "docker" || "$1" == "k3s" ]] && [[ -z "$2" ]]; then
  # Device type specified but no command - run interactive menu
  if ! load_device_agent_env "$1"; then
    echo "[ERROR] Failed to load  workload fleet management client ( WFM client)  environment"
    exit 1
  fi
  main_loop

elif [[ "$1" == "docker" || "$1" == "k3s" ]] && [[ -n "$2" ]]; then
  # Device type + command - execute command
  if ! load_device_agent_env "$1"; then
    echo "[ERROR] Failed to load  workload fleet management client ( WFM client)  environment"
    exit 1
  fi
  case "$2" in
    install) install_prerequisites ;;
    uninstall) uninstall_prerequisites ;;
    start-docker) start_device_agent_docker ;;
    stop-docker) stop_device_agent_docker ;;
    start-k3s) start_device_agent_kubernetes ;;
    stop-k3s) stop_device_agent_kubernetes ;;
    status) show_status ;;
    otel-install) install_otel_collector_promtail_wrapper ;;
    otel-uninstall) uninstall_otel_collector_promtail_wrapper ;;
    cleanup) cleanup_residual ;;
    generate-csr) generate_private_key_and_csr ;;
    update-profile) update_workload_target_profile ;;
    *)
      echo "[ERROR] Unknown command: $2"
      echo "Available: install, uninstall, start-docker, stop-docker, start-k3s, stop-k3s, status, otel-install, otel-uninstall, cleanup, generate-csr, update-profile"
      exit 1
      ;;
  esac

else
  # Invalid usage - device type is mandatory
  echo "[ERROR] Invalid usage. Device type (docker/k3s) is required."
  echo ""
  echo "Usage Examples:"
  echo "  Interactive mode:"
  echo "    $0              # Prompts for device type"
  echo "    $0 docker       # Interactive menu for docker"
  echo "    $0 k3s          # Interactive menu for k3s"
  echo ""
  echo "  Command mode:"
  echo "    $0 docker install"
  echo "    $0 k3s start-k3s"
  exit 1
fi
