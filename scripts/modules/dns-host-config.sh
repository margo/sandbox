#!/bin/bash

#------------------------------------------------------------------------------
# Returns the IPv4 address of the specified hostname from /etc/hosts.
#------------------------------------------------------------------------------
get_ip_from_hosts() {
    local hostname="$1"
    local hosts_file="/etc/hosts"
    local ip

    if [[ ! -r "$hosts_file" ]]; then
        echo "[ERROR] Unable to read ${hosts_file}." >&2
        return 1
    fi

    ip=$(
        awk -v host="$hostname" '
            /^[[:space:]]*#/ { next }
            NF >= 2 && $2 == host {
                print $1
                exit
            }
        ' "$hosts_file"
    )

    if [[ -z "$ip" ]]; then
        echo "[ERROR] Host '${hostname}' not found in ${hosts_file}." >&2
        return 1
    fi


    if [[ ! "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        echo "[ERROR] Invalid IPv4 address '${ip}' for '${hostname}'." >&2
        return 1
    fi

    printf '%s\n' "$ip"
}

#------------------------------------------------------------------------------
# Returns 0 if the given string is an IP literal (IPv4 or IPv6), else 1.
#------------------------------------------------------------------------------
is_ip_literal() {
    local host="$1"

    if [[ "$host" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        return 0
    fi

    # IPv6 literals always contain ':'
    if [[ "$host" == *:* ]]; then
        return 0
    fi

    return 1
}

#------------------------------------------------------------------------------
# Extracts the host (without scheme, userinfo, port, or path) from a URL.
# Prints the host, or nothing if no host can be extracted.
#------------------------------------------------------------------------------
extract_host_from_url() {
    local url="$1"
    local rest="$url"
    local host

    # Strip scheme (e.g. https://)
    rest="${rest#*://}"

    # Strip path, query, and fragment
    rest="${rest%%/*}"
    rest="${rest%%\?*}"
    rest="${rest%%#*}"

    # Strip userinfo (e.g. user:pass@)
    if [[ "$rest" == *@* ]]; then
        rest="${rest##*@}"
    fi

    if [[ "$rest" == \[* ]]; then
        # Bracketed IPv6 literal, e.g. [2001:db8::1]:8443
        host="${rest#[}"
        host="${host%%]*}"
    else
        # Strip port
        host="${rest%%:*}"
    fi

    printf '%s\n' "$host"
}

#------------------------------------------------------------------------------
# Prints the unique MIS domain names (one per line) derived from
# MIS_DISCOVERY_URL and MIS_TRUSTBUNDLE_URI. IP-based URLs and unset
# variables are ignored.
#------------------------------------------------------------------------------
get_mis_domain_hosts() {
    local url
    local host
    local -A seen=()

    for url in "${MIS_DISCOVERY_URL:-}" "${MIS_TRUSTBUNDLE_URI:-}"; do
        if [[ -z "$url" ]]; then
            continue
        fi

        host=$(extract_host_from_url "$url")

        if [[ -z "$host" ]]; then
            continue
        fi

        if is_ip_literal "$host"; then
            continue
        fi

        if [[ -z "${seen[$host]:-}" ]]; then
            seen["$host"]=1
            printf '%s\n' "$host"
        fi
    done
}

configure_coredns_hosts() (
    set -euo pipefail

    local namespace="kube-system"
    local yaml_file="custom-coredns-hosts.yaml"

    # Use defaults if env variables are not exported
    local harbor_host="${EXPOSED_HARBOR_HOST:-harbor.machine}"
    local symphony_host="${WFM_HOST:-symphony.machine}"

    local harbor_ip
    local symphony_ip
    local mis_domain
    local mis_domain_ip
    local mis_ip_list=""
    local zone_list
    local hosts_entries
    local -a mis_domains=()

    echo "[INFO] Validating dependencies..."

    for cmd in kubectl; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "[ERROR] Required command '$cmd' is not installed." >&2
            return 1
        fi
    done

    echo "[INFO] Determining MIS domain entries from MIS_DISCOVERY_URL / MIS_TRUSTBUNDLE_URI..."

    mapfile -t mis_domains < <(get_mis_domain_hosts)

    echo "[INFO] Reading IP addresses from /etc/hosts for ($harbor_host, $symphony_host)..."

    harbor_ip=$(get_ip_from_hosts "$harbor_host") || return 1
    symphony_ip=$(get_ip_from_hosts "$symphony_host") || return 1

    zone_list="${symphony_host}:53 ${harbor_host}:53"
    hosts_entries="${harbor_ip} ${harbor_host}"$'\n'"          ${symphony_ip} ${symphony_host}"

    if (( ${#mis_domains[@]} == 0 )); then
        echo "[INFO] No MIS domain names found; skipping MIS CoreDNS entries."
    else
        for mis_domain in "${mis_domains[@]}"; do
            mis_domain_ip=$(get_ip_from_hosts "$mis_domain") || return 1
            zone_list+=" ${mis_domain}:53"
            hosts_entries+=$'\n'"          ${mis_domain_ip} ${mis_domain}"
            mis_ip_list+=" | ${mis_domain}: ${mis_domain_ip}"
        done
    fi

    echo "[INFO] Resolved IPs — $harbor_host: $harbor_ip | $symphony_host: $symphony_ip${mis_ip_list}"

    echo "[INFO] Generating $yaml_file..."

    cat > "$yaml_file" <<EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: coredns-custom
  namespace: ${namespace}
data:
  custom.server: |
    ${zone_list} {
        hosts {
          ${hosts_entries}
          fallthrough
        }
        cache 30
        log
        errors
    }
EOF

    echo "[INFO] $yaml_file created successfully."

    echo "[INFO] Applying $yaml_file to cluster..."

    if ! kubectl apply -f "$yaml_file"; then
        echo "[ERROR] Failed to apply $yaml_file." >&2
        return 1
    fi

    echo "[INFO] ConfigMap 'coredns-custom' applied successfully."

    echo "[INFO] Restarting CoreDNS deployment..."

    if ! kubectl -n "$namespace" rollout restart deployment/coredns; then
        echo "[ERROR] Failed to restart CoreDNS deployment." >&2
        return 1
    fi

    echo "[INFO] Waiting for CoreDNS rollout to complete (timeout: 60s)..."

    if ! kubectl -n "$namespace" rollout status deployment/coredns --timeout=60s; then
        echo "[ERROR] CoreDNS rollout did not complete within 60 seconds." >&2
        return 1
    fi

    echo "[INFO] CoreDNS restarted and running successfully."
    echo "[INFO] Custom host entries are now active for: $zone_list"
)
