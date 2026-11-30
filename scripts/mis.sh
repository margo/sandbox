#!/bin/bash
set -e

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load environment
load_mis_env() {
  local env_file="$SCRIPT_DIR/mis.env"
  if [[ ! -f "$env_file" ]]; then
    echo "[WARN] mis.env not found at: $env_file"
    return 1
  fi
  echo "[INFO] Loading environment from: $env_file"
  set -a
  source "$env_file"
  set +a
}
load_mis_env || true

SANDBOX_REPO_BRANCH="${SANDBOX_REPO_BRANCH:-main}"
# Set MIS_IPADDRESS: use exported value if present, otherwise first IP from hostname -I
MIS_IPADDRESS="${MIS_IPADDRESS:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
EXPOSED_MIS_HOST="mis.${MIS_TRUSTDOMAIN:-margo.org}"
MIS_TRUSTBUNDLEURI="${MIS_TRUSTBUNDLEURI}"
EXPOSED_MIS_PORT="${EXPOSED_MIS_PORT:-9443}"

# ----------------------------
# GHCR Image References
# ----------------------------
GHCR_REGISTRY="ghcr.io"
GHCR_ORG="margo"
mis_IMAGE="margo-identity-service"
mis_IMAGE_TAG="latest"
mis_IMAGE_REF="${GHCR_REGISTRY}/${GHCR_ORG}/${mis_IMAGE}:${mis_IMAGE_TAG}"
deploy_dir="$HOME/mis-deployment"
certs_dir="$deploy_dir/certs"



# Load shared library
source "${SCRIPT_DIR}/lib/common.sh"
source "${SCRIPT_DIR}/modules/repositories.sh"
source "${SCRIPT_DIR}/modules/go.sh"
source "${SCRIPT_DIR}/modules/docker.sh"

# ----------------------------
# Install Pre-requisites 
# ----------------------------

install_prerequisites() {
  echo "Running all pre-req setup tasks..."
  install_basic_utilities
  install_go
  install_docker_and_compose
}

install_basic_utilities() {
  local PACKAGES="curl dos2unix build-essential gcc libc6-dev jq make"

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

}

# ----------------------------
# Uninstall Functions (Reverse Chronological Order)
# ----------------------------
uninstall_prerequisites() {
  echo "Running complete uninstallation in reverse chronological order..."

  # Step 1: Remove cloned repositories
  remove_cloned_repositories

  # Step 2: Uninstall Docker and Docker Compose
  uninstall_docker_compose

  # Step 3: Uninstall Go
  uninstall_go

  # Step 4: Remove basic utilities and cleanup
  cleanup_basic_utilities

  echo "Complete uninstallation finished"
}


remove_cloned_repositories() {
  echo "1. Removing mis-deployment directory..."

  rm -rf ${deploy_dir}

}

uninstall_docker_compose() {
  echo "2. Uninstalling Docker and Docker Compose..."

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
  echo "3. Uninstalling Go..."

  # Remove Go installation
  [ -d "/usr/local/go" ] && rm -rf "/usr/local/go" && echo "✅ Removed Go from /usr/local/go"

  # Remove Go from PATH in shell profiles
  sed -i '/\/usr\/local\/go\/bin/d' "$HOME/.bashrc" "$HOME/.profile" 2>/dev/null

  # Remove GOPATH and other Go environment variables
  sed -i '/GOPATH\|GOROOT\|GOPRIVATE/d' "$HOME/.bashrc" "$HOME/.profile" 2>/dev/null

  # Clear Go environment for current session
  unset GOPATH GOROOT GOPRIVATE

  echo "✅ Removed Go installation and environment variables"
}

cleanup_basic_utilities() {
  echo "4. Final cleanup of basic utilities..."

  # Remove temporary files
  rm -f /tmp/go.tar.gz /tmp/resp.json /tmp/headers.txt get-docker.sh 2>/dev/null && echo "✅ Removed temporary files"

  # Clear exported variables
  # unset EXPOSED_MIS_HOST EXPOSED_MIS_PORT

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

# ----------------------------
# Setup Initial Trust 
# ----------------------------

setup_factory() {
    invoke_pki_gen
    mkdir -p "$deploy_dir"
    cp -r ./certs "$deploy_dir"
    echo "placed certificates in $certs_dir"
}

invoke_pki_gen() {
  local script_path="$SCRIPT_DIR/lib/mis/pki_gen.sh"

  if [[ -z "$script_path" ]]; then
      echo "Error: No script path provided."
      return 1
  fi

  if [[ ! -f "$script_path" ]]; then
      echo "Error: Script not found at '$script_path'."
      return 1
  fi

  if [[ ! -x "$script_path" ]]; then
      echo "Warning: Script is not executable. Attempting to run with bash..."
      bash "$script_path" --automated --dns ${EXPOSED_MIS_HOST} --ip-address ${MIS_IPADDRESS}
  else
      "$script_path" --automated --dns ${EXPOSED_MIS_HOST} --ip-address ${MIS_IPADDRESS}
  fi
}


# ----------------------------
# MIS Installation 
# ----------------------------

install_mis() {
  setup_mis_deployment
  update_config "${MIS_TRUSTDOMAIN}" "${MIS_IPADDRESS}" "${EXPOSED_MIS_PORT}" "${MIS_TRUSTBUNDLEURI}" "$deploy_dir/configuration.json"
  start_mis_deployment
}

update_config() {
    local trust_domain="$1"
    local advertised_ip="$2"
    local port="$3"
    local trust_bundle_uri="$4"
    local config_path="$5"

    # Validate inputs
    if [[ -z "$trust_domain" || -z "$advertised_ip" || -z "$port" || -z "$trust_bundle_uri" || -z "$config_path" ]]; then
        echo "Error: Missing arguments."
        echo "Usage: update_config <trust_domain> <ip> <port> <trust_bundle_uri> <config_path>"
        return 1
    fi

    # Validate trust domain (e.g., margo.org, lab.example.com)
    local domain_regex='^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$'
    if [[ ! "$trust_domain" =~ $domain_regex ]]; then
        echo "Error: Invalid trust domain '$trust_domain'. Expected format: example.com"
        return 1
    fi

    # Validate advertised IPv4 address (e.g., 10.139.2.60)
    local ip_regex='^((25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$'
    if [[ ! "$advertised_ip" =~ $ip_regex ]]; then
        echo "Error: Invalid IP address '$advertised_ip'. Expected format: IPv4 (e.g., 10.139.2.60)"
        return 1
    fi

    # Validate port (numeric, 1-65535)
    local port_regex='^[0-9]{1,5}$'
    if [[ ! "$port" =~ $port_regex ]]; then
        echo "Error: Invalid port '$port'. Expected a numeric value."
        return 1
    fi
    if (( 10#$port < 1 || 10#$port > 65535 )); then
        echo "Error: Port '$port' is out of range (1-65535)."
        return 1
    fi

    # Check if config file exists
    if [[ ! -f "$config_path" ]]; then
        echo "Error: Configuration file not found at '$config_path'."
        return 1
    fi

    # Check if jq is installed
    if ! command -v jq &>/dev/null; then
        echo "Error: 'jq' is required but not installed."
        return 1
    fi

    # Update the config file using jq
    local tmp_file
    tmp_file=$(mktemp)

    if jq --arg trust_domain "$trust_domain" \
          --arg advertised "${advertised_ip}:${port}" \
          --arg addr ":${port}" \
          --arg port "${port}" \
          --arg trust_bundle_uri "$trust_bundle_uri" \
          '.trustDomain = $trust_domain | .https.advertisedAddress = $advertised | .https.addr = $addr | .trustBundleURI = $trust_bundle_uri' \
          "$config_path" > "$tmp_file"; then
        mv "$tmp_file" "$config_path"
        echo "Configuration updated successfully:"
        echo "  https.advertisedAddress => ${advertised_ip}:${port}"
        echo "  https.addr              => :${port}"
        echo "  trustDomain             => ${trust_domain}"
        echo "  trustBundleURI          => ${trust_bundle_uri}"
    else
        echo "Error: Failed to update configuration."
        rm -f "$tmp_file"
        return 1
    fi
}

start_mis_deployment() {

    echo "[INFO] Changing directory to: $deploy_dir"
    cd "$deploy_dir" || { echo "[ERROR] Failed to change directory to '$deploy_dir'. Aborting."; return 1; }

    echo "[INFO] Checking for docker-compose.yaml in $deploy_dir"
    if [[ ! -f "docker-compose.yaml" ]]; then
        echo "[ERROR] docker-compose.yaml not found in '$deploy_dir'. Aborting."
        return 1
    fi
    echo "[INFO] docker-compose.yaml found."

    if [[ -d "$certs_dir" ]]; then
        echo "[INFO] Certs directory found, validating certificates..."

        local crt_pair_count
        local key_pair_count
        local standalone_crt_count

        crt_pair_count=$(find "$certs_dir" -maxdepth 1 -name "*.crt" | wc -l)
        key_pair_count=$(find "$certs_dir" -maxdepth 1 -name "*.key" | wc -l)
        standalone_crt_count=$crt_pair_count

        if [[ "$crt_pair_count" -lt 2 ]] || [[ "$key_pair_count" -lt 2 ]] || [[ "$standalone_crt_count" -lt 1 ]]; then
            echo "[ERROR] Certs directory exists but required certificates are missing."
            echo "[ERROR] Expected: at least 2 .crt files, 2 .key files, and 1 standalone .crt. Aborting."
            return 1
        fi

        echo "[INFO] Certificate check passed (found $crt_pair_count .crt, $key_pair_count .key files)."
    else
        echo "[ERROR] No certs directory found, Aborting."
        return 1
    fi

    setup_mis_image || return 1 # returns mis_IMAGE_REF based on the execution environment 
    
    echo "[INFO] Starting Margo Identity Service Docker Container"
    if ! docker compose -f docker-compose.yaml up -d; then
        echo "[ERROR] 'docker compose up -d' failed. Check Docker logs for details."
        return 1
    fi

    echo "[INFO] Margo Identity Service started successfully."
    print_principal_setup_notice
}

# ----------------------------
# Principal Setup Notice
# ----------------------------
print_principal_setup_notice() {
  local disc_domain="https://${EXPOSED_MIS_HOST}:${EXPOSED_MIS_PORT}/.well-known/margo"
  local disc_ip="https://${MIS_IPADDRESS}:${EXPOSED_MIS_PORT}/.well-known/margo"
  local bundle_domain="https://${EXPOSED_MIS_HOST}:${EXPOSED_MIS_PORT}/${MIS_TRUSTBUNDLEURI}"
  local bundle_ip="https://${MIS_IPADDRESS}:${EXPOSED_MIS_PORT}/${MIS_TRUSTBUNDLEURI}"

  echo ""
  echo "╔══════════════════════════════════════════════════════════════════════════╗"
  echo "║                    📋  PRINCIPAL SETUP NOTICE                            ║"
  echo "╠══════════════════════════════════════════════════════════════════════════╣"
  echo "║  An operator can set up a principal using any of the following methods:  ║"
  echo "║                                                                          ║"
  echo "║  1. Discovery Document URL                                               ║"
  echo "║     (domain) : ${disc_domain}"
  echo "║     (IP)     : ${disc_ip}"
  echo "║                                                                          ║"
  echo "║  2. Trust Bundle URI                                                     ║"
  echo "║     (domain) : ${bundle_domain}"
  echo "║     (IP)     : ${bundle_ip}"
  echo "║                                                                          ║"
  echo "║  TLS verification:                                                       ║"
  echo "║   • Domain URLs : use '${certs_dir}/https-ca.crt'                        ║"
  echo "║   • IP URLs     : use '${certs_dir}/https-ca-trust-pin.txt' (SPKI pin)   ║"
  echo "╚══════════════════════════════════════════════════════════════════════════╝"
  echo ""
}

setup_mis_image() {
    if [[ "${CI:-false}" == "true" ]]; then
        echo "🔧 CI mode: Using locally built MIS image"
        export mis_IMAGE_REF="mis:ci-test"

        if ! docker images --format "{{.Repository}}:{{.Tag}}" | grep -q "^${mis_IMAGE_REF}$"; then
            echo "❌ Local CI image not found: ${mis_IMAGE_REF}"
            return 1
        fi

        echo "✅ Local CI image found: ${mis_IMAGE_REF}"
    else
        export mis_IMAGE_REF="${mis_IMAGE_REF}"
        echo "📦 Using GHCR image: ${mis_IMAGE_REF}"
    fi
}


# ----------------------------
# SVID Generation
# ----------------------------
generate_svid() {
  local svid_script="$SCRIPT_DIR/lib/mis/svid-gen.sh"

  if [[ ! -f "$svid_script" ]]; then
    echo "[ERROR] ❌ svid-gen.sh not found at: $svid_script"
    return 1
  fi
  
  echo "[INFO] 🔐 Launching SVID generator..."
  local exit_code=0
  bash "$svid_script" --interactive || exit_code=$?

  case $exit_code in
    0)
      echo "[INFO] ✅ SVID generation completed successfully."
      ;;
    2)
      echo "[WARN] ⚠️  SVID generation was aborted by the user. No certificates were generated."
      ;;
    *)
      echo "[ERROR] ❌ SVID generation failed (exit code: $exit_code)."
      ;;
  esac
}


# ----------------------------
# Static Trust Bundle Download
# ----------------------------
download_trust_bundle() {
  local host="$EXPOSED_MIS_HOST"
  local port="$EXPOSED_MIS_PORT"
  local ca_cert="$certs_dir/https-ca.crt"
  local output_file="$certs_dir/trust-bundle.json"
  local discovery_url="https://${host}:${port}/.well-known/margo"
  local max_retries=10
  local retry_delay=5

  # --- Pre-flight checks ---
  if ! command -v curl &>/dev/null; then
    echo "[ERROR] ❌ 'curl' is required but not found in PATH. Please install curl and retry."
    return 1
  fi

  if ! command -v jq &>/dev/null; then
    echo "[ERROR] ❌ 'jq' is required but not found in PATH. Please install jq and retry."
    return 1
  fi

  if [[ -z "$host" || -z "$port" ]]; then
    echo "[ERROR] ❌ EXPOSED_MIS_HOST and EXPOSED_MIS_PORT must be set. Check mis.env."
    return 1
  fi

  if [[ ! -d "$certs_dir" ]]; then
    echo "[ERROR] ❌ Certs directory not found at '$certs_dir'. Run 'Factory Bootstrap' and 'MIS Install' first."
    return 1
  fi

  # Determine curl TLS option: prefer CA cert, fall back to -k
  local curl_tls_opt
  if [[ -f "$ca_cert" ]]; then
    echo "[INFO] 🔒 Using CA certificate for TLS verification: $ca_cert"
    curl_tls_opt="--cacert $ca_cert"
  else
    echo "[WARN] ⚠️  https-ca.crt not found at '$ca_cert'. Falling back to -k (insecure)."
    curl_tls_opt="-k"
  fi

  # Warn if trust-bundle.json already exists
  if [[ -f "$output_file" ]]; then
    echo "[WARN] ⚠️  Existing trust-bundle.json found at '$output_file'. It will be overwritten."
  fi

  # --- Step 1: Fetch discovery document with retry ---
  echo "[INFO] 🌐 Fetching MIS discovery document from: $discovery_url"
  local discovery_response
  local attempt=1

  while true; do
    local http_code
    local body
    body=$(curl -s -o /tmp/mis_discovery_body.json -w "%{http_code}" \
      $curl_tls_opt \
      --connect-timeout 5 \
      "$discovery_url" 2>/dev/null) || true
    http_code="$body"

    if [[ "$http_code" == "200" ]]; then
      discovery_response=$(cat /tmp/mis_discovery_body.json)
      echo "[INFO] ✅ Discovery document received (HTTP 200)."
      break
    fi

    if [[ "$attempt" -ge "$max_retries" ]]; then
      echo "[ERROR] ❌ Failed to reach '$discovery_url' after $max_retries attempts (last HTTP status: $http_code). Aborting."
      rm -f /tmp/mis_discovery_body.json
      return 1
    fi

    echo "[WARN] ⏳ Attempt $attempt/$max_retries failed (HTTP status: $http_code). Retrying in ${retry_delay}s..."
    sleep "$retry_delay"
    (( attempt++ ))
  done

  rm -f /tmp/mis_discovery_body.json

  # --- Step 2: Parse trustBundleUri from discovery response ---
  local trust_bundle_uri
  trust_bundle_uri=$(echo "$discovery_response" | jq -r '.trustBundleUri // empty')

  if [[ -z "$trust_bundle_uri" ]]; then
    echo "[ERROR] ❌ 'trustBundleUri' not found in discovery response. Response was:"
    echo "$discovery_response"
    return 1
  fi

  echo "[INFO] 🔗 Trust Bundle URI: $trust_bundle_uri"

  # --- Step 3: Fetch trust bundle with retry ---
  echo "[INFO] 📥 Fetching trust bundle from: $trust_bundle_uri"
  attempt=1

  while true; do
    local http_code
    http_code=$(curl -s -o /tmp/mis_trust_bundle.json -w "%{http_code}" \
      $curl_tls_opt \
      --connect-timeout 5 \
      "$trust_bundle_uri" 2>/dev/null) || true

    if [[ "$http_code" == "200" ]]; then
      echo "[INFO] ✅ Trust bundle received (HTTP 200)."
      break
    fi

    if [[ "$attempt" -ge "$max_retries" ]]; then
      echo "[ERROR] ❌ Failed to fetch trust bundle from '$trust_bundle_uri' after $max_retries attempts (last HTTP status: $http_code). Aborting."
      rm -f /tmp/mis_trust_bundle.json
      return 1
    fi

    echo "[WARN] ⏳ Attempt $attempt/$max_retries failed (HTTP status: $http_code). Retrying in ${retry_delay}s..."
    sleep "$retry_delay"
    (( attempt++ ))
  done

  # --- Step 4: Validate it is a JWK Set (must contain "keys" array) ---
  if ! jq -e '.keys | arrays' /tmp/mis_trust_bundle.json >/dev/null 2>&1; then
    echo "[ERROR] ❌ Response from '$trust_bundle_uri' does not appear to be a valid JWK Set (missing 'keys' array). Aborting."
    echo "[ERROR]    Response body:"
    cat /tmp/mis_trust_bundle.json
    rm -f /tmp/mis_trust_bundle.json
    return 1
  fi

  # --- Step 5: Save to certs directory ---
  mv /tmp/mis_trust_bundle.json "$output_file"
  echo "[INFO] 💾 Trust bundle saved to: $output_file"

  # --- Step 6: User notice ---
  echo ""
  echo "╔══════════════════════════════════════════════════════════════════════════╗"
  echo "║                        📋  DEPLOYMENT NOTICE                           ║"
  echo "╠══════════════════════════════════════════════════════════════════════════╣"
  echo "║  The following files in '$certs_dir'"
  echo "║  are required when deploying a WFM or WFM Client:                      ║"
  echo "║                                                                          ║"
  echo "║   • https-ca.crt        — HTTPS CA certificate for MIS TLS trust       ║"
  echo "║   • https-ca-trust-pin.txt — CA trust pin for certificate pinning       ║"
  echo "║   • trust-bundle.json   — SPIFFE/SVID trust bundle (JWK Set) used      ║"
  echo "║                           as a fallback trust source                    ║"
  echo "║                                                                          ║"
  echo "║  Provide these to your WFM / WFM Client configuration so they can:     ║"
  echo "║   ✔ Contact MIS over HTTPS with proper TLS verification                ║"
  echo "║   ✔ Bootstrap trust using the static trust bundle as a fallback        ║"
  echo "╚══════════════════════════════════════════════════════════════════════════╝"
  echo ""
} 


# ----------------------------
# MIS Uninstallation 
# ----------------------------

uninstall_mis(){
  echo "[INFO] Changing directory to: $deploy_dir"
  cd "$deploy_dir" || { echo "[ERROR] Failed to change directory to '$deploy_dir'. Aborting."; return 1; }

  echo "[INFO] Checking for docker-compose.yaml in $deploy_dir"
  if [[ ! -f "docker-compose.yaml" ]]; then
      echo "[ERROR] docker-compose.yaml not found in '$deploy_dir'. Aborting."
      return 1
  fi
  echo "[INFO] docker-compose.yaml found."

  echo "[INFO] Starting Margo Identity Service Docker Container"
  if ! docker compose -f docker-compose.yaml down; then
      echo "[ERROR] 'docker compose down' failed. Check Docker logs for details."
      return 1
  fi

  echo "[INFO] Margo Identity Service stopped successfully."

 # Cleanup (Not Certificates, just deployment related files)
  rm -rf $deploy_dir/docker-compose.yaml
  rm -rf $deploy_dir/configuration.json
  
}

# ----------------------------
# Main Menu 
# ----------------------------


show_menu() {
  clear
  load_mis_env || true
  validate_mis_host $EXPOSED_MIS_HOST 
  echo "Choose an option:"
  echo "1) PreRequisites: Setup"
  echo "2) PreRequisites: Cleanup"
  echo "3) Factory Bootstrap: Generate Root CAs"
  echo "4) Margo Identity Service: Install"
  echo "5) Margo Identity Service: Uninstall"
  echo "6) Generate SVID"
  echo "7) Obtain Static Trust Bundle"
  echo "8) Exit"
  read -p "Enter choice [1-8]: " choice
  case $choice in
    1) install_prerequisites ;;
    2) uninstall_prerequisites ;;
    3) setup_factory ;;
    4) install_mis ;;
    5) uninstall_mis ;;
    6) generate_svid ;;
    7) download_trust_bundle ;;
    8) echo "👋 Goodbye!"; exit 0 ;;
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
  load_mis_env || true
  validate_mis_host $EXPOSED_MIS_HOST
  case "$1" in
    install) install_prerequisites ;;
    uninstall) uninstall_prerequisites ;;
    setup-factory) setup_factory ;;
    mis-install) install_mis ;;
    mis-uninstall) uninstall_mis ;;
    generate-svid) generate_svid ;;
    download-trust-bundle) download_trust_bundle ;;
    *)
      echo "Usage: $0 {install|uninstall|setup-factory|mis-install|mis-uninstall|generate-svid|download-trust-bundle}"
      exit 1
      ;;
  esac
fi