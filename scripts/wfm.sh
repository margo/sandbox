#!/bin/bash
set -e

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load environment
load_wfm_env() {
  local env_file="$SCRIPT_DIR/wfm.env"
  if [[ ! -f "$env_file" ]]; then
    echo "[WARN] wfm.env not found at: $env_file"
    return 1
  fi
  echo "[INFO] Loading environment from: $env_file"
  set -a
  source "$env_file"
  set +a
}

load_wfm_env || true

# Environment defaults
GITHUB_USER="${GITHUB_USER:-}"
GITHUB_TOKEN="${GITHUB_TOKEN:-}"
SYMPHONY_BRANCH="${SYMPHONY_BRANCH:-main}"
SANDBOX_REPO_BRANCH="${SANDBOX_REPO_BRANCH:-main}"
EXPOSED_HARBOR_HOST="${EXPOSED_HARBOR_HOST:-127.0.0.1}"
EXPOSED_HARBOR_PORT="${EXPOSED_HARBOR_PORT:-8443}"
EXPOSED_SYMPHONY_HOST="${EXPOSED_SYMPHONY_HOST:-127.0.0.1}"
EXPOSED_SYMPHONY_PORT="${EXPOSED_SYMPHONY_PORT:-8082}"
REGISTRY_URL="${REGISTRY_URL:-https://${EXPOSED_HARBOR_HOST}:${EXPOSED_HARBOR_PORT}}"
REGISTRY_USER="${REGISTRY_USER:-admin}"
REGISTRY_PASS="${REGISTRY_PASS:-Harbor12345}"
OCI_ORGANIZATION="${OCI_ORGANIZATION:-library}"
NAMESPACE_OBSERVABILITY="observability"
CERT_DIR="$HOME/symphony/api/certificates"
K3S_VERSION="${K3S_VERSION:-v1.31.4+k3s1}"
GHCR_REGISTRY="ghcr.io"
GHCR_ORG="margo"
SYMPHONY_IMAGE="margo-symphony-api"
SYMPHONY_TAG="latest"
SYMPHONY_IMAGE_REF="${GHCR_REGISTRY}/${GHCR_ORG}/${SYMPHONY_IMAGE}:${SYMPHONY_TAG}"
SYMPHONY_IMAGE_REF="${SYMPHONY_IMAGE_REF:-${GHCR_REGISTRY}/${GHCR_ORG}/${SYMPHONY_IMAGE}:${SYMPHONY_TAG}}"
SPIFFE_ALLOWLIST_PATH="${SPIFFE_ALLOWLIST_PATH:-"${HOME}/symphony/api/mis/authorized-clients.json"}"

export REDIS_VERSION="7.0.15"
export REDIS_CONTAINER_NAME="redis-wfm-db-container"

WFM_COMPOSE_CMD="docker compose -f margo-docker-compose.yaml"
if [[ "${CI}" == "true" && -n "${RUNNER_IP}" ]]; then
  WFM_COMPOSE_CMD="$WFM_COMPOSE_CMD -f margo-docker-compose-ci.yaml"
fi

# Load shared library
source "${SCRIPT_DIR}/lib/common.sh"

# Load all WFM modules
source "${SCRIPT_DIR}/modules/docker.sh"
source "${SCRIPT_DIR}/modules/go.sh"
source "${SCRIPT_DIR}/modules/helm.sh"
source "${SCRIPT_DIR}/modules/redis.sh"
source "${SCRIPT_DIR}/modules/oras.sh"
source "${SCRIPT_DIR}/modules/repositories.sh"
source "${SCRIPT_DIR}/modules/k3s.sh"
source "${SCRIPT_DIR}/modules/harbor.sh"
source "${SCRIPT_DIR}/modules/certificates.sh"
source "${SCRIPT_DIR}/modules/symphony.sh"
source "${SCRIPT_DIR}/modules/observability.sh"
source "${SCRIPT_DIR}/modules/packages.sh"
source "${SCRIPT_DIR}/modules/manage-spiffe-ids.sh"


confirm_prerequisites_setup() {
  local warnings=()

  # Check if Harbor is running (docker compose project)
  if docker ps --format '{{.Names}}' 2>/dev/null | grep -qi "harbor"; then
    warnings+=("Harbor registry appears to be running")
  fi

  # Check if Symphony API container is running
  if docker ps --format '{{.Names}}' 2>/dev/null | grep -q "symphony-api-container"; then
    warnings+=("Symphony API container is currently running")
  fi


  # If any signs detected, warn the user
  if [ ${#warnings[@]} -gt 0 ]; then
    echo ""
    echo "======================================================================="
    echo "⚠️  WARNING: Prerequisites Setup Seems Out of Place!"
    echo "======================================================================="
    echo ""
    echo "  The following signs indicate Option 1 may have already been run:"
    echo ""
    for w in "${warnings[@]}"; do
      echo "    ⚡ $w"
    done
    echo ""
    echo "  Running Option 1 again will perform ALL of the following:"
    echo ""
    echo "    1.  Install basic utilities (curl, jq, build-essential, gcc, etc.) (If not present)"
    echo "    2.  Install Go runtime (If not present)"
    echo "    3.  Install Docker and Docker Compose (If not present)"
    echo "    4.  Set up k3s (Kubernetes) (If not present)"
    echo "    5.  Install Redis (If not present)"
    echo "    6.  Install ORAS CLI"
    echo "    7.  Clone Symphony and sandbox repositories (may overwrite existing)"
    echo "    8.  Create Symphony API directories (may overwrite existing)" 
    echo "    9.  Set up Harbor OCI registry (Generates new harbor CA, fails previously generated)"
    echo "    10. Trust Harbor TLS certificate (Generates new harbor CA, fails previously generated)"
    echo "    11. Build custom OpenTelemetry container images"
    echo "    12. Push Nextcloud, custom OTel, and Nextcloud Compose packages to OCI"
    echo ""
    echo "  ⚠️  This may cause conflicts, duplicate installations, or data loss."
    echo "  👉  Consider running Option 2 (Cleanup) first."
    echo ""
    echo "======================================================================="
    echo ""
    read -p "  Do you still want to proceed? (yes/no): " confirm
    echo ""
    if [[ "$confirm" != "yes" ]]; then
      echo "  ❌ Aborted. No changes were made."
      echo ""
      return 1
    fi
    echo "  ✅ Proceeding with prerequisites setup..."
    echo ""
  fi

  return 0
}


# Main orchestration
install_prerequisites() {
  confirm_prerequisites_setup || return 1 
  echo "Running all pre-req setup tasks..."
  install_basic_utilities
  install_go
  install_docker_and_compose
  setup_k3s
  install_redis
  install_oras
  clone_symphony_repo
  clone_dev_repo
  create_symphony_api_dirs    
              

  setup_harbor
  trust_harbor_certificate
  build_custom_otel_container_images

  echo ""
  echo "-----------------------------------------------------------------------"
  echo "📦 Pushing pre-existing test-bed application packages to OCI Registry..."
  push_nextcloud_to_oci
  push_custom_otel_to_oci
  push_nextcloud_compose_to_oci
  echo "✅ Setup completed!"
  echo "-----------------------------------------------------------------------"

}

install_basic_utilities() {
  local PACKAGES="curl dos2unix build-essential gcc libc6-dev jq"

  echo "🔄 Installing Basic utilities..."
  INSTALLATION_NEEDED="false"
  for pkg in $PACKAGES ; do
    if ! package_installed $pkg; then
      INSTALLATION_NEEDED="true"
      break
    fi
  done

  if [[ "${INSTALLATION_NEEDED}" == "true" ]] ; then
    sudo apt update && sudo apt install -y $PACKAGES
    echo "✅ Basic utilities installed"
  else
    echo "⚡️ Basic utilities already installed"
  fi

  install_helm
}

enable_tls_in_symphony_api() {
  cd $HOME
  echo "Enabling tls in symphony API server (will generate certs and seed their settings in symphony-api-margo.json)..."
  collect_certs_info
  generate_server_certs
  # replace value of "tls": false, to "tls": true
  sed -i "s|\"tls\": false|\"tls\": true|" "$HOME/symphony/api/symphony-api-margo.json"
  echo "TLS Config is setup and seeded in symphony-api-margo.json"
}


observability_stack_install(){
  echo "Observability stack installation started"

  create_observability_namespace
  install_jaeger
  install_prometheus
  install_grafana
  install_loki
  echo "Observability stack installation completed"
}

observability_stack_uninstall(){
    echo "Observability stack uninstall started"
    cd "$HOME/sandbox/scripts/observability" || { echo '❌ observability dir missing'; exit 1; }

    # Uninstall helm releases only if they exist
    for release in $PROM_RELEASE $JAEGER_RELEASE $GRAFANA_RELEASE $LOKI_RELEASE; do
        if helm status $release -n "$NAMESPACE_OBSERVABILITY" >/dev/null 2>&1; then
            echo "🗑️ Uninstalling $release..."
            helm uninstall $release --namespace "$NAMESPACE_OBSERVABILITY"
        else
            echo "⏭️ $release not found, skipping..."
        fi
    done

    # Wait for pods to be completely terminated
    echo "Waiting for pods to be terminated..."
    kubectl wait --for=delete pods -l app.kubernetes.io/instance=jaeger --timeout=300s || true
    kubectl wait --for=delete pods -l app.kubernetes.io/instance=grafana --timeout=300s || true
    kubectl wait --for=delete pods -l app.kubernetes.io/instance=loki --timeout=300s || true
    kubectl wait --for=delete pods -l app.kubernetes.io/instance=prometheus --timeout=300s || true

    # CHANGED: Remove only prometheus-values.yaml and loki-values.yaml
    rm -f prometheus-values.yaml loki-values.yaml

    echo "Observability stack uninstall completed"
}

manage_spiffe_ids() {
  _manage_spiffe_ids_menu "$SPIFFE_ALLOWLIST_PATH" "wfmclient"
}

# ----------------------------
# Uninstall Functions (Reverse Chronological Order)
# ----------------------------
uninstall_prerequisites() {
  echo "Running complete uninstallation in reverse chronological order..."

  # Step 1: Remove Symphony binaries and builds
  cleanup_symphony_builds

  # Step 2: Remove cloned repositories
  remove_cloned_repositories

  # Step 3: Uninstall Rust
  uninstall_rust

  # Step 4: Uninstall Docker and Docker Compose
  uninstall_docker_compose

  # Step 5: Uninstall Go
  uninstall_go

  # Step 6: Stop harbor service
  stop_harbor_service

  # Step 7: Remove basic utilities and cleanup
  cleanup_basic_utilities
  # Step 8: Uninstall Redis
  uninstall_redis

  echo "Complete uninstallation finished"
}


cleanup_symphony_builds() {
  echo "1. Cleaning up Symphony builds..."

  # Remove built binaries
  [ -f "$HOME/symphony/api/symphony-api" ] && rm -f "$HOME/symphony/api/symphony-api" && echo "✅ Removed symphony-api binary"
  [ -f "$HOME/symphony/cli/maestro" ] && rm -f "$HOME/symphony/cli/maestro" && echo "✅ Removed maestro CLI binary"

  # Clean Rust build artifacts
  RUST_DIR="$HOME/symphony/api/pkg/apis/v1alpha1/providers/target/rust"
  if [ -d "$RUST_DIR/target" ]; then
    rm -rf "$RUST_DIR/target" && echo "✅ Removed Rust build artifacts"
  fi

  # remove the generated server cerificates as well
  rm -rf $CERT_DIR

  # Clean Go build cache
  if command -v go >/dev/null 2>&1; then
    go clean -cache -modcache 2>/dev/null && echo "✅ Cleaned Go build cache"
  fi
}


remove_cloned_repositories() {
  echo "2. Removing cloned repositories..."

  # Remove sandbox
  [ -d "$HOME/sandbox" ] && sudo rm -rf "$HOME/sandbox" && echo "✅ Removed sandbox repository"

  # Remove symphony repo
  [ -d "$HOME/symphony" ] && sudo rm -rf "$HOME/symphony" && echo "✅ Removed symphony repository"
}

uninstall_rust() {
  echo "3. Uninstalling Rust..."

  if [ -d "$HOME/.cargo" ]; then
    # Remove Rust installation
    if command -v rustup >/dev/null 2>&1; then
      rustup self uninstall -y && echo "✅ Uninstalled Rust via rustup"
    else
      rm -rf "$HOME/.cargo" "$HOME/.rustup" && echo "✅ Removed Rust directories manually"
    fi

    # Remove from PATH in shell profiles
    sed -i '/\.cargo\/env/d' "$HOME/.bashrc" "$HOME/.profile" 2>/dev/null
    echo "✅ Removed Rust from shell profiles"
  else
    echo "ℹ️ Rust was not installed"
  fi
}

uninstall_docker_compose() {
  echo "4. Uninstalling Docker and Docker Compose..."

  # Stop Docker daemon
  systemctl stop docker 2>/dev/null && echo "✅ Stopped Docker daemon"
  systemctl disable docker 2>/dev/null && echo "✅ Disabled Docker daemon"

  # Remove Docker Compose
  [ -f "/usr/local/bin/docker-compose" ] && rm -f "/usr/local/bin/docker-compose" && echo "✅ Removed Docker Compose"

  # Remove Docker (optional - uncomment if you want complete removal)
  # apt-get remove -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  # rm -rf /var/lib/docker /etc/docker
  # groupdel docker 2>/dev/null
  # echo "✅ Completely removed Docker"

  echo "⚠️ Docker engine left installed (remove manually if needed)"
}

uninstall_go() {
  echo "5. Uninstalling Go..."

  # Remove Go installation
  [ -d "/usr/local/go" ] && rm -rf "/usr/local/go" && echo "✅ Removed Go from /usr/local/go"
  rm -f /usr/local/bin/go /usr/local/bin/gofmt

  # Remove Go from PATH in shell profiles
  sed -i '/\/usr\/local\/go\/bin/d' "$HOME/.bashrc" "$HOME/.profile" 2>/dev/null

  # Remove GOPATH and other Go environment variables
  sed -i '/GOPATH\|GOROOT\|GOPRIVATE/d' "$HOME/.bashrc" "$HOME/.profile" 2>/dev/null

  # Clear Go environment for current session
  unset GOPATH GOROOT GOPRIVATE

  echo "✅ Removed Go installation and environment variables"
}


cleanup_basic_utilities() {
  echo "7. Final cleanup of basic utilities..."

  # Remove temporary files
  rm -f /tmp/go.tar.gz /tmp/resp.json /tmp/headers.txt get-docker.sh 2>/dev/null && echo "✅ Removed temporary files"

  # Clear exported variables
  unset EXPOSED_HARBOR_HOST EXPOSED_HARBOR_PORT EXPOSED_SYMPHONY_HOST EXPOSED_SYMPHONY_PORT

  # Note: Not removing curl as it might be needed by system
  echo "⚠️ Basic utilities (curl) left installed as they may be system dependencies"

  echo "✅ Environment cleanup completed"

  cleanup_docker_resources

  echo ""
  echo "🔄 Please restart your shell or run 'source ~/.bashrc' to apply PATH changes"
}

cleanup_docker_resources() {
    if ! command -v docker >/dev/null 2>&1; then
        echo "Docker is not installed. Skipping cleanup."
        return 0
    fi

    echo "Removing exited containers..."
    docker container prune -f >/dev/null 2>&1

    echo "Removing unused volumes..."
    docker volume prune -f >/dev/null 2>&1

    echo "Docker cleanup completed."
}



# ── Validate required certificate & static trust bundle files ──────────────────────────────────────
validate_certificate_files() {
  local cert_dir="${HOME}/symphony/api/certificates"
  local mis_dir="${HOME}/symphony/api/mis"
  local required_files=("${mis_dir}/trust-bundle.json" "${cert_dir}/payload-cert.pem" "${cert_dir}/payload-key.pem")
  local missing=()
  local empty=()

  for file in "${required_files[@]}"; do
    local filepath="${file}"
    if [[ ! -f "${filepath}" ]]; then
      missing+=("${file}")
    elif [[ ! -s "${filepath}" ]]; then
      empty+=("${file}")
    fi
  done

  if [[ ${#missing[@]} -gt 0 || ${#empty[@]} -gt 0 ]]; then
    echo ""
    echo "======================================================================="
    echo "❌ Certificate Validation Failed"
    echo "======================================================================="
    echo ""
    for f in "${missing[@]}"; do
      echo "  🔴 Missing : ${f}"
    done
    for f in "${empty[@]}"; do
      echo "  🟡 Empty   : ${f}"
    done
    echo ""
    echo "  Ensure all the files are present and non-empty before starting Symphony installation."
    echo "  → To know where do above files originate from, please refer to setup guide."
    echo "======================================================================="
    return 1
  fi

  echo "✅ Certificate files validated successfully."
  return 0
}

# ── Sync trust pins from file into symphony-api-margo.json ───────────────────
sync_trust_pins() {
  local trust_pin_file="${HOME}/symphony/api/mis/https-ca-trust-pin.txt"
  local json_file="${HOME}/symphony/api/symphony-api-margo.json"

  # If file doesn't exist or is empty — strip any pre-existing trustPins from JSON
  if [[ ! -f "${trust_pin_file}" ]] || [[ ! -s "${trust_pin_file}" ]]; then
    if [[ -f "${json_file}" ]]; then
      echo "[INFO] Trust pin file absent or empty. Removing trustPins from '${json_file}' if present..."
      local tmp
      tmp=$(mktemp)
      jq 'del(.bindings[].config.miaf.mis.trustPins)' "${json_file}" > "${tmp}" \
        || { rm -f "${tmp}"; echo "[ERROR] jq failed to remove trustPins from '${json_file}'"; return 1; }
      mv "${tmp}" "${json_file}" \
        || { rm -f "${tmp}"; echo "[ERROR] Failed to overwrite '${json_file}'"; return 1; }
      echo "[INFO] trustPins key removed (or was already absent)."
    fi
    return 0
  fi

  echo "[INFO] Trust pin file found. Syncing trust pins into symphony-api-margo.json..."

  if [[ ! -f "${json_file}" ]]; then
    echo "[ERROR] JSON config file not found: ${json_file}"
    return 1
  fi

  # Read non-empty lines into a JSON array — safe for sha256/...= format
  local trust_pins_json
  trust_pins_json=$(grep -v '^\s*$' "${trust_pin_file}" | jq -R . | jq -s .)

  if [[ -z "${trust_pins_json}" || "${trust_pins_json}" == "[]" ]]; then
    echo "[INFO] No valid trust pins found after parsing. Removing trustPins key if present..."
    local tmp
    tmp=$(mktemp)
    jq 'del(.bindings[].config.miaf.mis.trustPins)' "${json_file}" > "${tmp}" \
      || { rm -f "${tmp}"; echo "[ERROR] jq failed to remove trustPins from '${json_file}'"; return 1; }
    mv "${tmp}" "${json_file}" \
      || { rm -f "${tmp}"; echo "[ERROR] Failed to overwrite '${json_file}'"; return 1; }
    echo "[INFO] trustPins key removed (or was already absent)."
    return 0
  fi

  local match_count
  match_count=$(jq '[.bindings[] | select(.config.miaf != null)] | length' "${json_file}" 2>/dev/null)

  if [[ -z "${match_count}" || "${match_count}" -eq 0 ]]; then
    echo "[WARN] No bindings with '.config.miaf' found in '${json_file}'. Trust pins NOT applied."
    return 0
  fi

  local tmp
  tmp=$(mktemp)

  jq --argjson pins "${trust_pins_json}" \
    '.bindings |= map(
      if .config.miaf != null
      then .config.miaf.mis.trustPins = $pins
      else .
      end
    )' \
    "${json_file}" > "${tmp}" \
    || { rm -f "${tmp}"; echo "[ERROR] jq failed to update trustPins in '${json_file}'"; return 1; }

  mv "${tmp}" "${json_file}" \
    || { rm -f "${tmp}"; echo "[ERROR] Failed to overwrite '${json_file}'"; return 1; }

  local pin_count
  pin_count=$(echo "${trust_pins_json}" | jq 'length')
  echo "[INFO] ✅ Synced ${pin_count} trust pin(s) into '.bindings[].config.miaf.mis.trustPins'."
}

# ── Extract host (without scheme, port, path, credentials) from a URL ────────
extract_host_from_url() {
  local url="$1"
  local hostport="${url#*://}"
  hostport="${hostport%%/*}"
  hostport="${hostport##*@}"
  if [[ "${hostport}" == \[* ]]; then
    # IPv6 literal in brackets, e.g. [::1]:8443
    hostport="${hostport#[}"
    echo "${hostport%%]*}"
  else
    echo "${hostport%%:*}"
  fi
}

# ── Returns 0 if host is an IPv4 or IPv6 address ─────────────────────────────
is_ip_address() {
  local host="$1"
  [[ "${host}" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] && return 0
  [[ "${host}" == *:* ]] && return 0
  return 1
}

# ── Validate MIS_DISCOVERY_URL / MIS_TRUSTBUNDLE_URI prerequisites ───────────
validate_mis_endpoints() {
  local ca_file="${HOME}/symphony/api/mis/https-ca.crt"
  local pin_file="${HOME}/symphony/api/mis/https-ca-trust-pin.txt"
  local need_ca="false"
  local need_pin="false"
  local errors=()

  for var in MIS_DISCOVERY_URL MIS_TRUSTBUNDLE_URI; do
    local url="${!var:-}"
    [[ -z "${url}" ]] && continue

    local host
    host="$(extract_host_from_url "${url}")"
    if is_ip_address "${host}"; then
      need_pin="true"
      echo "[INFO] ${var} uses IP address (${host}): trust pin required."
    else
      need_ca="true"
      echo "[INFO] ${var} uses domain name (${host}): CA certificate required."
    fi
  done


  if [[ "${need_ca}" == "true" && ! -s "${ca_file}" ]]; then
    errors+=("Missing or empty CA certificate (required for domain name): ${ca_file}")
  fi
  if [[ "${need_pin}" == "true" && ! -s "${pin_file}" ]]; then
    errors+=("Missing or empty trust pin file (required for IP address): ${pin_file}")
  fi

  if [[ ${#errors[@]} -gt 0 ]]; then
    echo ""
    echo "======================================================================="
    echo "❌ MIS Endpoint Validation Failed"
    echo "======================================================================="
    for e in "${errors[@]}"; do
      echo "  🔴 ${e}"
    done
    echo "======================================================================="
    return 1
  fi

    # ── Remove trustAnchor when no domain-name endpoint is configured ────────
    local json_file="${HOME}/symphony/api/symphony-api-margo.json"
  
    if [[ "${need_ca}" == "false" ]]; then
      if [[ ! -f "${json_file}" ]]; then
        echo "[ERROR] JSON config file not found: ${json_file}"
        return 1
      fi
  
      local tmp
      tmp=$(mktemp)
      jq 'del(.bindings[].config.miaf.mis.trustAnchor)' "${json_file}" > "${tmp}" \
        || { rm -f "${tmp}"; echo "[ERROR] jq failed to remove 'trustAnchor' from '${json_file}'"; return 1; }
  
      mv "${tmp}" "${json_file}" \
        || { rm -f "${tmp}"; echo "[ERROR] Failed to overwrite '${json_file}'"; return 1; }
  
      echo "[INFO] Removed 'trustAnchor' from '.bindings[].config.miaf.mis' (if present)."
    fi
    # ────────────────────────────────────────────────────────────────────────

  echo "✅ MIS endpoint files validated successfully."
  return 0
}

# ── Update MIS endpoints in symphony-api-margo.json (only bindings with config.miaf) ─
update_mis_endpoints_json() {
  local json_file="${HOME}/symphony/api/symphony-api-margo.json"
  local disc="${MIS_DISCOVERY_URL:-}"
  local trust="${MIS_TRUSTBUNDLE_URI:-}"

  if [[ ! -f "${json_file}" ]]; then
    echo "[ERROR] JSON config file not found: ${json_file}"
    return 1
  fi

  local tmp
  tmp=$(mktemp)
  jq --arg disc "${disc}" --arg trust "${trust}" '
    .bindings |= map(
      if .config.miaf != null then
        (if $disc != ""
         then .config.miaf.mis.discoveryDocumentURL = $disc
         else del(.config.miaf.mis.discoveryDocumentURL)
         end)
        | (if $trust != ""
           then .config.miaf.mis.trustBundle.uri = $trust
           else del(.config.miaf.mis.trustBundle.uri)
           end)
      else
        .
      end
    )' "${json_file}" > "${tmp}" \
    || { rm -f "${tmp}"; echo "[ERROR] jq failed to update MIS endpoints in '${json_file}'"; return 1; }

  mv "${tmp}" "${json_file}" \
    || { rm -f "${tmp}"; echo "[ERROR] Failed to overwrite '${json_file}'"; return 1; }

  if [[ -n "${disc}" ]]; then
    echo "[INFO] ✅ Set discoveryDocumentURL in '.bindings[].config.miaf.mis'."
  else
    echo "[INFO] discoveryDocumentURL removed from '.bindings[].config.miaf.mis' (MIS_DISCOVERY_URL not set)."
  fi
  if [[ -n "${trust}" ]]; then
    echo "[INFO] ✅ Set trustBundle.uri in '.bindings[].config.miaf.mis.trustBundle'."
  else
    echo "[INFO] trustBundle.uri removed from '.bindings[].config.miaf.mis.trustBundle' (MIS_TRUSTBUNDLE_URI not set)."
  fi
  return 0
}

start_symphony() {
  echo "Starting Symphony API server. NBI Serving on port $EXPOSED_SYMPHONY_PORT, Margo Management Interface serving on port 8084 ..."

  # ── Certificate files validation ─────────────────────────────────────────
  validate_certificate_files || return 1
  # ────────────────────────────────────────────────────────────────────────

  # ── MIS endpoint validation ──────────────────────────────────────────────
  validate_mis_endpoints || return 1
  # ────────────────────────────────────────────────────────────────────────

  # ── SPIFFE allowlist validation ──────────────────────────────────────────
  validate_spiffe_json "$SPIFFE_ALLOWLIST_PATH" || return 1
  # ────────────────────────────────────────────────────────────────────────

  # Fallback in case the /usr/local/bin symlink (created by install_go) is missing
  if ! command -v go >/dev/null 2>&1; then
    export PATH="$PATH:/usr/local/go/bin"
  fi

  export GOINSECURE='github.com/margo/*'
  export GONOPROXY='github.com/margo/*'
  export GONOSUMDB='github.com/margo/*'
  export GOPRIVATE='github.com/margo/*'
  export SYMPHONY_IMAGE_REF=${SYMPHONY_IMAGE_REF}

  if [[ -n "$GITHUB_USER" && -n "$GITHUB_TOKEN" ]]; then
    git config --global url."https://${GITHUB_USER}:${GITHUB_TOKEN}@github.com/".insteadOf "https://github.com/";
    echo "Using GitHub credentials for user: $GITHUB_USER"
  fi

  go env -w GOPRIVATE="github.com/margo/*";

  # Build phase
  build_maestro_cli
  enable_tls_in_symphony_api
  update_mis_endpoints_json || return 1
  sync_trust_pins
  start_symphony_api_container
}

stop_symphony() {
  cd $HOME/symphony/api
  echo "Stopping and removing Symphony API container..."
  export SYMPHONY_IMAGE_REF=${SYMPHONY_IMAGE_REF}
  # Stop the container if running
  if docker ps --format '{{.Names}}' | grep -q "symphony-api-container"; then
    $WFM_COMPOSE_CMD down
    echo "✅ Symphony API container stopped successfully."
  else
    echo "ℹ️ Symphony API container not found, nothing to stop. Moving on..."
  fi


  # Prompt user to delete Redis data
  echo ""
  echo "⚠️  Warning: Deleting Redis data will require device re-onboarding"
  read -p "Do you want to delete Redis data? (y/n): " delete_redis

  if [[ "$delete_redis" =~ ^[Yy]$ ]]; then
    echo "Flushing Redis data..."
    if docker exec ${REDIS_CONTAINER_NAME} redis-cli flushall; then
      echo '✅ Redis data deleted successfully'
      echo 'ℹ️ Device re-onboarding will be required'
    else
      echo '❌ Failed to delete Redis data'
    fi
  else
    echo 'ℹ️ Redis data preserved'
  fi
}

generate_private_key_and_csr() {
  local certs_dir="${HOME}/wfm-identity"
  local csr_gen_script="${SCRIPT_DIR}/lib/mis/csr_gen.sh"

  # Verify csr_gen.sh exists and is executable
  if [[ ! -f "${csr_gen_script}" ]]; then
    echo "❌ csr_gen.sh not found at: ${csr_gen_script}"
    return 1
  fi
  chmod +x "${csr_gen_script}"

  echo ""
  echo "======================================================================="
  echo "🔐 Generate Private Key & CSR for WFM"
  echo "======================================================================="
  echo ""
  echo "  The SPIFFE ID is optional at this stage."
  echo "  Per MIAF §3, the SPIFFE ID in the CSR is advisory —"
  echo "  the MIS (CA) is authoritative and assigns the final identity"
  echo "  at SVID minting time."
  echo ""
  echo "  If provided, the SPIFFE ID must follow this format:"
  echo "    spiffe://<trust-domain>/margo/wfm/<wfm-id>"
  echo "  Example:"
  echo "    spiffe://margo.org/margo/wfm/my-wfm"
  echo ""

  # ── SPIFFE ID prompt (optional) ───────────────────────────────────────────
  local spiffe_id=""
  local spiffe_args=()

  while true; do
    read -p "  Enter SPIFFE ID (or press Enter to skip): " spiffe_id

    # User skipped — no SPIFFE ID
    if [[ -z "${spiffe_id// /}" ]]; then
      echo "  ℹ️  No SPIFFE ID provided. The MIS will prompt for it at the time of identity minting.."
      spiffe_args=()
      break
    fi

    # Validate scheme
    if [[ "${spiffe_id}" != spiffe://* ]]; then
      echo "  ⚠️  SPIFFE ID must start with 'spiffe://'. Got: '${spiffe_id}'"
      continue
    fi

    # Validate expected path structure: /margo/wfm/<wfm-id>
    if [[ ! "${spiffe_id}" =~ ^spiffe://[a-z0-9._-]+/margo/wfm/[a-zA-Z0-9._-]+$ ]]; then
      echo "  ⚠️  SPIFFE ID does not match expected format:"
      echo "       spiffe://<trust-domain>/margo/wfm/<wfm-id>"
      echo "       Example: spiffe://margo.org/margo/wfm/my-wfm"
      continue
    fi

    echo "  ⚠️  Note: This SPIFFE ID is advisory. The MIS may override it at minting."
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
    echo "   SPIFFE ID  : not set (CA assigns at minting)"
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
  echo "    • Place the returned SVID & Private key (check path above) at: ${HOME}/symphony/api/certificates/"
  echo "======================================================================="
}

create_symphony_api_dirs() {
    local base_dir="${HOME}/symphony/api"

    for dir in mis certificates; do
        mkdir -p "${base_dir}/${dir}" || {
            echo "❌ Failed to create required directory: ${base_dir}/${dir}" >&2
            return 1
        }
        echo "✅ Created directory: ${base_dir}/${dir}"
    done

    # creating empty authorized-clients.json file
    echo "[]" >  "${base_dir}/mis/authorized-clients.json"
}

# Update the show_menu function to include uninstall option
show_menu() {
  clear
  load_wfm_env || true
  echo "Choose an option:"
  echo "1) PreRequisites: Setup"
  echo "2) PreRequisites: Cleanup"
  echo "3) Symphony: Start"
  echo "4) Symphony: Stop"
  echo "5) ObservabilityStack: Start"
  echo "6) ObservabilityStack: Stop"
  echo "7) Manage SPIFFE ID allowlist"
  echo "8) Generate Private Key & CSR (Enrolled Mode)"
  echo "9) Generate SVID certificate & key (Installed Mode)"
  echo "10) Exit"
  read -p "Enter choice [1-10]: " choice
  case $choice in
    1) install_prerequisites ;;
    2) uninstall_prerequisites ;;
    3) start_symphony ;;
    4) stop_symphony ;;
    5) observability_stack_install ;;
    6) observability_stack_uninstall ;;
    7) manage_spiffe_ids ;;
    8) generate_private_key_and_csr ;;
    9) show_svid_instructions "wfm" ;;
    10) echo "👋 Goodbye!"; exit 0 ;;
    *) echo "⚠️ Invalid choice"; sleep 2 ;;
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
  main_loop
else
  load_wfm_env || true
  case "$1" in
    install) install_prerequisites ;;
    uninstall) uninstall_prerequisites ;;
    start) start_symphony ;;
    stop) stop_symphony ;;
    obs-install) observability_stack_install ;;
    obs-uninstall) observability_stack_uninstall ;;
    manage-spiffe-ids) manage_spiffe_ids ;;
    generate-csr) generate_private_key_and_csr ;;
    *)
      echo "Usage: $0 {install|uninstall|start|stop|obs-install|obs-uninstall|manage-spiffe-ids}"
      exit 1
      ;;
  esac
fi
