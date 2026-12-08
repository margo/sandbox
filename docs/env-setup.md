##### [Back To Main](../README.md)

## Environment Variables Setup

Before running any script, update the environment variable files for your system. The files are located in `$HOME/workspace/sandbox/scripts`.

> **Note:**
>
> - All hostnames must be lowercase.
> - Separate hostnames for Symphony and Harbor are recommended. If you use the same hostname, avoid duplicate DNS entries to ensure proper CoreDNS operation.

### Margo Identity Service (`mis.sh`)

Environment file: `$HOME/workspace/sandbox/scripts/mis.env`

Most users can keep the defaults. Update only the variables you need:

```bash
export MIS_TRUSTDOMAIN=margo.org # Trust domain. MIS is reachable at mis.<MIS_TRUSTDOMAIN>.
export EXPOSED_MIS_PORT=9443 # Host port on which MIS is served. Change only if 9443 is in use.
export MIS_TRUSTBUNDLEURI=".well-known/spiffe/bundle.json" # Trust bundle path. Keep the default unless you need a custom path.
export SANDBOX_REPO_BRANCH=main # Sandbox branch or tag used for deployment.
# export MIS_IPADDRESS=<ip-address> # Leave commented on single-NIC VMs. Uncomment only on multi-NIC VMs.
```

- `MIS_TRUSTDOMAIN`: Add a `hosts` entry that maps `mis.<MIS_TRUSTDOMAIN>` to the MIS IP address. Setting this variable does not create a DNS record.
- `MIS_IPADDRESS`: If unset, MIS uses the first address from `hostname -I`. Set it only if you know which interface MIS should use.

_Once your environment is configured, return to the [MIS setup guide](./setup-guides/mis-setup-guide.md#11-install-prerequisites) to continue your setup._

### Workload Fleet Manager (`wfm.sh`)

Environment file: `$HOME/workspace/sandbox/scripts/wfm.env`

Most users can keep the defaults. Update only the hostnames and the MIS URLs if they differ for your setup:

```bash
export EXPOSED_SYMPHONY_HOST=symphony.machine # Hostname or IP at which WFM (Symphony) is reachable. Must match the hosts entry in Step 2.
export EXPOSED_HARBOR_HOST=harbor.machine # Hostname or IP at which Harbor is reachable. Must match the hosts entry in Step 2.
export EXPOSED_HARBOR_PORT=8443 # Harbor registry port. Change only if 8443 is in use.
export EXPOSED_SYMPHONY_PORT=8082 # Symphony NBI port. Change only if the Symphony configuration changes. 
export MIS_DISCOVERY_URL="https://mis.margo.org:9443/.well-known/margo" # Full Discovery URL of the MIS. Leave empty or commented if your MIS does not expose it.
export MIS_TRUSTBUNDLE_URI="https://mis.margo.org:9443/.well-known/spiffe/bundle.json" # Full Trust Bundle URL. Used only if Discovery is unavailable. Recommended to set if known.
export SYMPHONY_BRANCH=main # Branch of the Symphony deployment files. Not the Symphony image tag.
export SANDBOX_REPO_BRANCH=main # Branch of the sandbox deployment files for Symphony. Not the Symphony image tag.
# GITHUB_USER and GITHUB_TOKEN can be left empty because the Margo repositories are public.
```

- `EXPOSED_SYMPHONY_HOST` and `EXPOSED_HARBOR_HOST`: These are the hostnames you added to `/etc/hosts` in Step 2. If you change them, update the `/etc/hosts` entries to match.
- `MIS_DISCOVERY_URL` and `MIS_TRUSTBUNDLE_URI`: These are full URLs, unlike `MIS_TRUSTBUNDLEURI` in `mis.env`, which is a path. If you use a domain name in either URL, make sure your `hosts` file or DNS resolves it.
- `MIS_DISCOVERY_URL`: MIS uses this URL first to find the Trust Bundle URL. If it is unavailable, MIS uses `MIS_TRUSTBUNDLE_URI`.
- `SYMPHONY_BRANCH` and `SANDBOX_REPO_BRANCH`: These select the repository branches used for deployment files only.

_Once your environment is configured, return to the [WFM setup guide](./setup-guides/wfm-setup-guide.md#12-install-prerequisites) to continue your setup._

### Device Agent (`device-agent.sh`)

Environment file: `$HOME/workspace/sandbox/scripts/device-agent.env`

Most users can keep the defaults. Update only the hostnames and the MIS URLs if they differ for your setup:

```bash
export MIS_DISCOVERY_URL="https://mis.margo.org:9443/.well-known/margo" # Full Discovery URL of the MIS. Same value as in wfm.env.
export MIS_TRUSTBUNDLE_URI="https://mis.margo.org:9443/.well-known/spiffe/bundle.json" # Full Trust Bundle URL. Same value as in wfm.env.
export SANDBOX_REPO_BRANCH=main # Branch of the sandbox deployment files for the Device Agent. Not the image tag.
export WFM_HOST=symphony.machine # Hostname or IP at which WFM (Symphony) is reachable. Same value as EXPOSED_SYMPHONY_HOST in wfm.env.
export EXPOSED_HARBOR_HOST=harbor.machine # Hostname or IP at which Harbor is reachable. Same value as EXPOSED_HARBOR_HOST in wfm.env.
# GITHUB_USER and GITHUB_TOKEN can be left empty because the Margo repositories are public.
```

- `MIS_DISCOVERY_URL` and `MIS_TRUSTBUNDLE_URI`: The Device Agent is a WFM client principal, so use the same values as in `wfm.env`.
- `WFM_HOST` and `EXPOSED_HARBOR_HOST`: Use the same values as in `wfm.env`. If you change them there, change them here too.
- `SANDBOX_REPO_BRANCH`: Selects the sandbox deployment files used to deploy the Device Agent (Compose or Helm). Not the image tag.

_Once your environment is configured, return to the [Device Agent setup guide](./setup-guides/device-agent-setup-guide.md#12-prepare-the-identity-folder) to continue your setup._

## Examples: Using a Custom MIS

Use these examples when your MIS is not the sandbox MIS. Set the values in `wfm.env` and `device-agent.env`. Leave `mis.env` unchanged unless you run MIS from this sandbox.

Enter the complete URL for each value, including the scheme, host, port, and path. The path can differ between MIS implementations, so copy it exactly from your MIS.

### Case 1: Discovery URL and Trust Bundle URI are known

Set both values. This is the same configuration as the default example above.

```bash
export MIS_DISCOVERY_URL="<complete-discovery-url>"
export MIS_TRUSTBUNDLE_URI="<complete-trust-bundle-uri>"
```

### Case 2: Discovery URL is not available, Trust Bundle URI is known

Comment out `MIS_DISCOVERY_URL`. Set `MIS_TRUSTBUNDLE_URI` to the complete URL.

```bash
# export MIS_DISCOVERY_URL="<complete-discovery-url>"
export MIS_TRUSTBUNDLE_URI="<complete-trust-bundle-uri>"
```

### Case 3: Neither Discovery URL nor Trust Bundle URI is known

Use this case when you only have a static trust bundle. Comment out both variables.

```bash
# export MIS_DISCOVERY_URL="<complete-discovery-url>"
# export MIS_TRUSTBUNDLE_URI="<complete-trust-bundle-uri>"
```

> **Note:**
>
> - Apply the same choice in both `wfm.env` and `device-agent.env`.
> - If you use a domain name in any URL, make sure your `hosts` file or DNS resolves it.
> - MIS checks `MIS_DISCOVERY_URL` first. If it is not set, MIS uses `MIS_TRUSTBUNDLE_URI`.
