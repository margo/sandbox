##### [Back To Setup Guide](./setup-guide.md)

# Workload Fleet Manager (WFM) Setup Guide

This guide installs, operates & cleans up the Workload Fleet Manager (WFM) on the main VM. WFM runs Symphony, the WFM API, and the observability stack. WFM uses X.509-SVIDs issued by MIS to identify itself & local authorization policy to authorize connections with WFM Client(s).

> **Before you start:** Steps 1, 2, and 3 of the [Setting Up the Code First Sandbox](./setup-guide.md) guide must be complete on the main VM. If you have not done them, go to the setup guide and complete them first.
> - [Step 1: Get the Setup Files](./setup-guide.md#step-1-get-the-setup-files)
> - [Step 2: Set Up the Environment](./setup-guide.md#step-2-set-up-the-environment)
> - [Step 3: Margo Identity Service (MIS)](./setup-guide.md#step-3-margo-identity-service-mis)

## Section 1: WFM Installation

### 1.1 Set Environment Variables for WFM

Set the WFM variables in `wfm.env` before you run `wfm.sh`. The defaults work for most setups.

1. Open the [Workload Fleet Manager](../env-setup.md#workload-fleet-manager-wfmsh) section of the environment setup guide. It lists every WFM variable and explains each one.
2. Open the WFM environment file and review the values:
   ```bash
   nano $HOME/workspace/sandbox/scripts/wfm.env   # Open the WFM environment file in a text editor.
   ```
3. Change only the values that you modified in earlier steps. Typical changes are:
   - `EXPOSED_SYMPHONY_HOST` and `EXPOSED_HARBOR_HOST`: these must match the `/etc/hosts` entries from Step 2 of Setup Guide.
   - `MIS_DISCOVERY_URL` and `MIS_TRUSTBUNDLE_URI`: use the URLs from the **Principal Setup Notice** at the end of [MIS step 1.3](./mis-setup-guide.md#13-install-mis). If you use your own MIS, use its URLs instead.
4. Save the file, then return to this guide.

> **Trust domain:** `margo.org` is the default trust domain. If you changed the trust domain during MIS setup, use your trust domain in every SPIFFE ID in this guide.

> **End of step 1.1.** The WFM environment variables are set.
### 1.2 Install Prerequisites

Option 1 installs the tools and repositories that WFM needs. 
This takes 1 to 5 minutes.

1. Go to the scripts folder:
   ```bash
   cd $HOME/workspace/sandbox/scripts   # Move to the folder that contains wfm.sh.
   ```
2. Open the WFM menu:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
3. Select **1) PreRequisites: Setup**.

> ⚠️ If the script says `🚨 User added to group 'docker'! You need to restart the installation from a new bash session.` then you must run: Option 1 again to complete the setup.

**Example output:**

```text
<<-- Truncated logs -->>
✅ Nextcloud package pushed to OCI Registry (HTTPS)
📍 Location: https://harbor.machine:8443/library/nextcloud-compose-app-package:latest
📦 Pushing Custom OTEL application package to OCI Registry (HTTPS)...
Login Succeeded
Pushing files: margo.yaml:application/vnd.margo.app.description.v1+yaml resources/license.txt:application/vnd.margo.app.licenseFile.v1+plain resources/opentelemtry-logo.png:application/vnd.margo.app.icon.v1+png resources/description.md:application/vnd.margo.app.descriptionFile.v1+markdown resources/release-notes.md:application/vnd.margo.app.releaseNotes.v1+markdown
Exists    38a6886332c9 resources/description.md
Exists    3050d064e09b resources/license.txt
Exists    50ff2f44c90e margo.yaml
Exists    e3b0c44298fc resources/opentelemtry-logo.png
Exists    0690d1b7e750 resources/release-notes.md
Pushed [registry] harbor.machine:8443/library/custom-otel-helm-app-package:latest
Digest: sha256:9b46dee42f08023beb2986d657540adf991804e815f3891426ac786b0c51ccfe
✅ Custom OTEL package pushed to OCI Registry (HTTPS)
📍 Location: https://harbor.machine:8443/library/custom-otel-helm-app-package:latest
📦 Packaging Compose component...
Login Succeeded
📤 Pushing Compose Archive to OCI Registry...
Uploading 12e1fa86d701 nextcloud-stack-1.0.0-compose.tar.gz
Uploaded  12e1fa86d701 nextcloud-stack-1.0.0-compose.tar.gz
Uploading faa960f89f87 nextcloud-stack
Uploaded  faa960f89f87 nextcloud-stack
Pushed [registry] harbor.machine:8443/library/nextcloud-compose-archive:1.0.0
Digest: sha256:faa960f89f872f7bcd666691913ba295b281d1ec3ba4381c482127b962d27389
✅ Compose Archive published to oci://harbor.machine:8443/library/nextcloud-compose-archive:1.0.0
✅ Setup completed!
-----------------------------------------------------------------------

Press Enter to continue...
```

> **End of step 1.2.** Prerequisites are installed.

### 1.3 Obtain the WFM Identity

WFM needs an X.509-SVID from MIS. Choose one mode:

| Mode | Who generates the private key | Use when |
|------|------------------------------|----------|
| **Installed** | The operator generates the key pair and certificate, using MIS | The private key can leave the host. |
| **Enrolled** | WFM generates its own key and CSR | The private key must stay on the host, for example in an HSM. |

#### Option A: Installed Mode

Use Installed mode when MIS should generate the private key for WFM.

1. Follow [Generate an X.509 SVID](./svid-generation.md#generate-an-x509-svid) using **Installed mode** to generate the certificate and key for WFM.

   **Example output:**

   ```bash
   ========================================
      Done [WFM — Installed mode]
   ========================================
   [INFO]  X.509 SVID certificates are available at: /root/workspace/sandbox/scripts/x509svid-wfm1
   [INFO] ✅ SVID generation completed successfully.
   ```

2. Note the output directory that the script reports. In the default setup, it is `$HOME/workspace/sandbox/scripts/x509svid-wfm1`.

   **Example output:**

   ```bash
   ➜  x509svid-wfm1 git:(main)  ls
   payload-cert.pem  payload-key.pem
   ➜  x509svid-wfm1 git:(main)  pwd
   /root/workspace/sandbox/scripts/x509svid-wfm1
   ```

#### Option B: Enrolled Mode

Use Enrolled mode when the WFM private key must stay on this host.

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **8) Generate Private Key & CSR (Enrolled Mode)**. The script creates the private key and CSR in `$HOME/wfm-identity`.

   **Example output:**

   ```text
   =============================================
    Mode        : FRESH ISSUANCE (new key generated)
    SPIFFE ID   : not set (CA assigns at minting)
    Private Key : /root/wfm-identity/payload-key.pem
    CSR         : /root/wfm-identity/payload-req.csr

    Next steps:
        • Submit /root/wfm-identity/payload-req.csr to your MIS to mint an SVID
        • Place the returned SVID and this key at your configured certPath/keyPath
    =============================================

    =======================================================================
    ✅ Generation complete!
    🔑 Private Key : /root/wfm-identity/payload-key.pem
    📄 CSR         : /root/wfm-identity/payload-req.csr

    Next steps:
        • Submit /root/wfm-identity/payload-req.csr to your MIS to mint an SVID
        • The MIS will prompt & assign the final SPIFFE ID at minting time
        • Place the returned SVID & Private key (check path above) at: /root/symphony/api/certificates/
    =======================================================================
   ```

> **Note (renewal):** If a valid private key already exists in `$HOME/wfm-identity`, the script reuses it and creates only a fresh CSR. The key pair does not change. The first run is fresh issuance. Later runs are renewal.

3. Note the CSR path reported by the script. WFM and MIS run on the same VM, so the CSR is available locally.
4. Follow [Generate an X.509 SVID](./svid-generation.md#generate-an-x509-svid) using **Enrolled mode**. Provide the CSR path when prompted.

   **Example output:**

   ```text
    ========================================
        Done [WFM — Enrolled mode]
    ========================================
    [INFO]  X.509 SVID certificates are available at: /root/workspace/sandbox/scripts/x509svid-wfm1
    [INFO] ✅ SVID generation completed successfully.
   ```

5. Note the path of `payload-cert.pem` reported by the script. 
> If default wfm-id `wfm1` is used, then it can be found at `$HOME/workspace/sandbox/scripts/x509svid-wfm1/payload-cert.pem`

### 1.4 Copy Trust Material and Identity Files

Run these steps after the SVID is generated.

#### Trust material (both modes)

Copy the trust files from MIS into the WFM configuration folder.

```bash
cp $HOME/mis-deployment/certs/https-ca.crt $HOME/symphony/api/mis          # Root CA for connecting to MIS by domain name (optional).
cp $HOME/mis-deployment/certs/https-ca-trust-pin.txt $HOME/symphony/api/mis  # SPKI trust pin for connecting to MIS by IP address (optional).
cp $HOME/mis-deployment/certs/trust-bundle.json $HOME/symphony/api/mis     # Static trust bundle (required).
```

- `https-ca.crt` is required only when WFM connects to MIS over HTTPS. Copy it if you use the domain name.
- `https-ca-trust-pin.txt` is required only when WFM connects to MIS by IP address. Copy it if you use the IP address.
- `trust-bundle.json` is the static trust bundle used as a fallback trust source.

Your configuration can use any valid combination of these files. Copying all 3 is also a valid combination.

#### Identity files (mode-specific)

The examples below use `wfm-id` = `wfm1`. If you use a different WFM ID, change the source paths.

**Enrolled mode:**

```bash
cp $HOME/wfm-identity/payload-key.pem $HOME/symphony/api/certificates    # Private key generated in step 1.3.
cp $HOME/workspace/sandbox/scripts/x509svid-wfm1/payload-cert.pem $HOME/symphony/api/certificates              # Certificate path reported in step 1.3.
```

**Installed mode:**

```bash
cp $HOME/workspace/sandbox/scripts/x509svid-wfm1/payload-key.pem $HOME/symphony/api/certificates
cp $HOME/workspace/sandbox/scripts/x509svid-wfm1/payload-cert.pem $HOME/symphony/api/certificates
```


> **Keep `payload-key.pem` secure.** Do not share it or copy it off this host unless your deployment requires it.

> **End of step 1.4.** The trust material and identity files are in place.

### 1.5 Authorize WFM Clients

Add the SPIFFE IDs of the WFM Clients that WFM accepts. You can change this list later in [Operation](#section-2-wfm-operation).

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **7) Authorize SPIFFE IDs**.
3. Enter the SPIFFE IDs of your WFM Clients.

Example SPIFFE IDs with the default trust domain `margo.org`:

| Workload Target | SPIFFE ID |
|--------|-----------|
| Docker Workload Target (Workload Target VM 2) | `spiffe://margo.org/margo/wfm/wfm1/client/compose-client` |
| K3s Workload Target (Workload Target VM 1) | `spiffe://margo.org/margo/wfm/wfm1/client/helm-client` |

> **Important:** If you changed the trust domain during MIS setup, replace `margo.org` in each SPIFFE ID with your trust domain. The SPIFFE ID must match the trust domain that MIS uses.

These are examples. You can use your own `wfm-id` and `wfm-client-id` values.

**Example output:**

```text
[INFO] ✅ Added:   spiffe://margo.org/margo/wfm/wfm1/client/compose-client

[INFO] 📊 Summary — Added: 1 | Skipped (duplicates): 0

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Current SPIFFE IDs in: /root/symphony/api/mis/authorized-clients.json
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   1. spiffe://plugfest.margo.org/margo/wfm/wfm1/client/helm-client
   2. spiffe://plugfest.margo.org/margo/wfm/wfm1/client/compose-client
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

What would you like to do?
  1) ➕ Add SPIFFE IDs
  2) 🗑️  Remove SPIFFE IDs
  3) 🔙 Back
```

> **End of step 1.5.** The WFM Client SPIFFE IDs are authorized.

### 1.6 Start WFM and Add Monitoring

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **3) Symphony: Start**.

   **Example output:**

   ```text
   <<-- Truncated Output -->>
   TLS Config is setup and seeded in symphony-api-margo.json
   [INFO] ✅ Set discoveryDocumentURL in '.bindings[].config.miaf.mis'.
   [INFO] ✅ Set trustBundle.uri in '.bindings[].config.miaf.mis.trustBundle'.
   [INFO] Trust pin file found. Syncing trust pins into symphony-api-margo.json...
   [INFO] ✅ Synced 1 trust pin(s) into '.bindings[].config.miaf.mis.trustPins'.
   Stopping and removing existing symphony-api-container if present...
   WARN[0000] Warning: No resource found to remove for project "api".
   ✅ Harbor CA copied to Symphony certificates
   Checking GHCR image: ghcr.io/margo/margo-symphony-api:csr-enabled8
   Pulling image: ghcr.io/margo/margo-symphony-api:csr-enabled8
   csr-enabled8: Pulling from margo/margo-symphony-api
   Digest: sha256:74f0af65562391c89d30f3e74ad680145caf25af9c74aed43caf942587389517
   Status: Image is up to date for ghcr.io/margo/margo-symphony-api:csr-enabled8
   ghcr.io/margo/margo-symphony-api:csr-enabled8
   🚀 Starting Symphony API container...
   [+] up 1/1
   ✔ Container symphony-api-container Started                                                                                                             0.3s
   Updating certificates in /etc/ssl/certs...
   1 added, 0 removed; done.
   Running hooks in /etc/ca-certificates/update.d...
   done.
   ✅ Harbor CA trusted in Symphony container
   ✅ Symphony API container started successfully
   📡 Container is running on port 8082 (host network), for NBI (Easy-CLI)
   📡 Container is running on port 8084 (host network), for Margo Management Interface
   ```

3. Select **5) ObservabilityStack: Start**.

   **Example output:**

   ```text
   <<-- Truncated Output -->>
   ***********************************************************************
   Sending logs to Loki
   ***********************************************************************

   Loki has been configured with a gateway (nginx) to support reads and writes from a single component.

   You can send logs from inside the cluster using the cluster DNS:

   http://loki-gateway.observability.svc.cluster.local/loki/api/v1/push

   You can test to send data from outside the cluster by port-forwarding the gateway to your local machine:

   kubectl port-forward --namespace observability svc/loki-gateway 3100:80 &

   And then using http://127.0.0.1:3100/loki/api/v1/push URL as shown below:

   ```
   curl -H "Content-Type: application/json" -XPOST -s "http://127.0.0.1:3100/loki/api/v1/push"  \
   --data-raw "{\"streams\": [{\"stream\": {\"job\": \"test\"}, \"values\": [[\"$(date +%s)000000000\", \"fizzbuzz\"]]}]}"
   ```

   Then verify that Loki did receive the data using the following command:

   ```
   curl "http://127.0.0.1:3100/loki/api/v1/query_range" --data-urlencode 'query={job="test"}' | jq .data.result
   ```

   ***********************************************************************
   Connecting Grafana to Loki
   ***********************************************************************

   If Grafana operates within the cluster, you'll set up a new Loki datasource by utilizing the following URL:

   http://loki-gateway.observability.svc.cluster.local/
   🔧 Patching Loki service to expose via NodePort 32100...
   service/loki patched
   ✅ Loki installed and exposed at NodePort 32100
   Observability stack installation completed
   ```

> **End of step 1.6.** WFM and the observability stack are running.

### 1.7 Verify the Installation

1. Check the WFM containers:
   ```bash
   docker ps   # List the running WFM containers.
   ```

   **Example output:**

   ```text
   CONTAINER ID   IMAGE                                               COMMAND                  CREATED             STATUS                    PORTS                                         NAMES
   ff2a93fc455c   ghcr.io/margo/margo-symphony-api:csr-enabled8       "/bin/sh -c 'sh -c '…"   4 minutes ago       Up 4 minutes                                                            symphony-api-container
   c256a80495c7   goharbor/harbor-jobservice:v2.16.0                  "/harbor/entrypoint.…"   40 minutes ago      Up 39 minutes (healthy)                                                 harbor-jobservice
   aeadfb14b8a3   goharbor/nginx-photon:v2.16.0                       "nginx -g 'daemon of…"   40 minutes ago      Up 39 minutes (healthy)   0.0.0.0:8443->8443/tcp, [::]:8443->8443/tcp   nginx
   80cb0c3ea1dd   goharbor/harbor-core:v2.16.0                        "/harbor/entrypoint.…"   40 minutes ago      Up 39 minutes (healthy)                                                 harbor-core
   aec6b105e434   goharbor/harbor-db:v2.16.0                          "/docker-entrypoint.…"   40 minutes ago      Up 39 minutes (healthy)                                                 harbor-db
   ec093a02bd9c   goharbor/harbor-registryctl:v2.16.0                 "/home/harbor/start.…"   40 minutes ago      Up 39 minutes (healthy)                                                 registryctl
   8548ae2ccd53   goharbor/registry-photon:v2.16.0                    "/home/harbor/entryp…"   40 minutes ago      Up 39 minutes (healthy)                                                 registry
   d570356cce43   goharbor/valkey-photon:v2.16.0                      "valkey-server /etc/…"   40 minutes ago      Up 39 minutes (healthy)                                                 redis
   72945f59f243   goharbor/harbor-portal:v2.16.0                      "nginx -g 'daemon of…"   40 minutes ago      Up 39 minutes (healthy)                                                 harbor-portal
   a6580d91ab7a   goharbor/harbor-log:v2.16.0                         "/bin/sh -c /usr/loc…"   40 minutes ago      Up 39 minutes (healthy)   127.0.0.1:1514->10514/tcp                     harbor-log
   fe7e8b1519f3   redis:7.0.15                                        "docker-entrypoint.s…"   40 minutes ago      Up 39 minutes             0.0.0.0:6379->6379/tcp, [::]:6379->6379/tcp   redis-wfm-db-container
   1caf13495267   ghcr.io/margo/margo-identity-service:csr-enabled7   "./mis-cli start --c…"   About an hour ago   Up 39 minutes (healthy)   0.0.0.0:9443->9443/tcp, [::]:9443->9443/tcp   margo-identity-service
   ```

2. Check the Symphony logs. Press `Ctrl+C` to exit.
   ```bash
   docker logs -f symphony-api-container   # Follow the Symphony logs.
   ```

   **Example output:**

   ```text
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/bindings/http.(*HttpBinding).Launch:390","instance":"ecovm2060","level":"debug","msg":"H (HttpBinding): Server started on port: 8082","scope":"http","time":"2026-12-08T05:20:59.719249898Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*TrustMaterialCacher).Start:177","instance":"ecovm2060","level":"debug","msg":"TrustMaterialCacher: starting, endpoint: https://10.139.2.60:9443/.well-known/margo interval: 1m0s","scope":"http","time":"2026-12-08T05:20:59.720192642Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*TrustMaterialCacher).Start:211","instance":"ecovm2060","level":"debug","msg":"TrustMaterialCacher: initial fetch succeeded, trustDomain: margo.org etag: \"601e443880bb63a1915b39a28d7e0f75461e35d795b0eeef34afbc431f000f7a\" bundleLen: 1112","scope":"http","time":"2026-12-08T05:20:59.743609037Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*TrustMaterialCacher).Start:222","instance":"ecovm2060","level":"debug","msg":"TrustMaterialCacher: using spiffe_refresh_hint from bundle. hint_seconds: 500 previous_interval: 1m0s","scope":"http","time":"2026-12-08T05:20:59.743657284Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*TrustMaterialCacher).Start:240","instance":"ecovm2060","level":"debug","msg":"TrustMaterialCacher: background refresh goroutine started","scope":"http","time":"2026-12-08T05:20:59.74369324Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.NewAuthClientCacher:136","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: performing initial read of authorized-clients file. path: ./mis/authorized-clients.json","scope":"http","time":"2026-12-08T05:20:59.743757728Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.parseAndValidate:280","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: parsed authorized-clients file.  valid_clients: 2","scope":"http","time":"2026-12-08T05:20:59.74380546Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.NewAuthClientCacher:149","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: initial cache seeded. client_count: 2","scope":"http","time":"2026-12-08T05:20:59.743827967Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*AuthClientCatcher).Start:168","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: starting file watcher. path: ./mis/authorized-clients.json","scope":"http","time":"2026-12-08T05:20:59.743876936Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*AuthClientCatcher).Start:194","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: file watcher started; background goroutine running","scope":"http","time":"2026-12-08T05:20:59.743969014Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/margo/mis/cacher.(*AuthClientCatcher).watchLoop:237","instance":"ecovm2060","level":"debug","msg":"AuthClientCatcher: watch loop started","scope":"http","time":"2026-12-08T05:20:59.744067638Z","type":"log","ver":"unknown"}
   {"caller":"github.com/eclipse-symphony/symphony/coa/pkg/apis/v1alpha2/bindings/http.(*HttpBinding).Launch:390","instance":"ecovm2060","level":"debug","msg":"H (HttpBinding): Server started on port: 8084","scope":"http","time":"2026-12-08T05:21:09.744628965Z","type":"log","ver":"unknown"}
   ```

> **Note:** Services start automatically after a reboot. If they do not, select the start options again from the WFM menu.

> **End of step 1.7.** The WFM installation is verified.

---

**Next:** Installation is complete. Return to the [Setting Up the Code First Sandbox](./setup-guide.md#step-5-wfm-client) guide to set up the WFM Client, or continue to [Section 2: WFM Operation](#section-2-wfm-operation).

## Section 2: WFM Operation

For day-to-day operations, such as managing workloads, devices, and authorized WFM Clients, see the [WFM Operations Guide](../operations-guide.md).

---

**Next:** Return to the [Setting Up the Code First Sandbox](./setup-guide.md#operation) guide, or continue to [Section 3: Cleanup](#section-3-cleanup).

## Section 3: Cleanup

Run these steps in order to remove WFM from the main VM.

### 3.1 Stop Symphony

Stops the Symphony service. It asks for flushing redis data as well.

1. Open the WFM menu:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **4) Symphony: Stop**.
   When prompted about Redis data, choose whether to delete it:
      - Enter **y** to delete the Redis data. All WFM workload and Workload Target data is lost.
      - Enter **n** to keep the Redis data.

   **Example output:**

   ```text
   Enter choice [1-10]: 4
   Stopping and removing Symphony API container...
   [+] down 1/1
   ✔ Container symphony-api-container Removed                                                                                                                                            10.2s
   ✅ Symphony API container stopped successfully.

   ⚠️  Warning: Deleting Redis data will require Workload Target re-onboarding
   Do you want to delete Redis data? (y/n): y
   Flushing Redis data...
   OK
   ✅ Redis data deleted successfully
   ℹ️ Workload Target re-onboarding will be required

   Press Enter to continue...
   ```

> **End of step 3.1.** Symphony is stopped.

### 3.2 Uninstall the Observability Stack

Stops and removes the WFM observability stack.

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **6) ObservabilityStack: Stop**. 

   **Example output:**

   ```text
   Enter choice [1-10]: 6
   Observability stack uninstall started
   🗑️ Uninstalling prometheus...
   release "prometheus" uninstalled
   🗑️ Uninstalling jaeger...
   release "jaeger" uninstalled
   🗑️ Uninstalling grafana...
   release "grafana" uninstalled
   🗑️ Uninstalling loki...
   release "loki" uninstalled
   Waiting for pods to be terminated...
   Observability stack uninstall completed

   Press Enter to continue...
   ```

> **End of step 3.2.** The observability stack is removed.

### 3.3 Uninstall Prerequisites

Removes the WFM prerequisites that `wfm.sh` installed.

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **2) PreRequisites: Cleanup**.

   **Example output:**

   ```text
   Enter choice [1-10]: 2
   Running complete uninstallation in reverse chronological order...
   1. Cleaning up Symphony builds...
   ✅ Removed maestro CLI binary
   ✅ Cleaned Go build cache
   2. Removing cloned repositories...
   ✅ Removed sandbox repository
   ✅ Removed symphony repository
   3. Uninstalling Rust...
   ℹ️ Rust was not installed
   4. Uninstalling Docker and Docker Compose...
   ✅ Stopped Docker daemon
   ✅ Disabled Docker daemon
   ⚠️ Docker engine left installed (remove manually if needed)
   5. Uninstalling Go...
   ✅ Removed Go from /usr/local/go
   ✅ Removed Go installation and environment variables
   6. Stopping and removing Harbor service...
   harbor-jobservice
   harbor-core
   harbor-db
   harbor-portal
   harbor-log
   ✅ Removed Harbor compose directory
   7. Final cleanup of basic utilities...
   ✅ Removed temporary files
   ⚠️ Basic utilities (curl) left installed as they may be system dependencies
   ✅ Environment cleanup completed
   Removing exited containers...
   Removing unused volumes...
   Docker cleanup completed.

   🔄 Please restart your shell or run 'source ~/.bashrc' to apply PATH changes
   🔄 Uninstalling Redis...
   [+] down 3/3
   ✔ Container redis-wfm-db-container Removed                                                                                                                                             0.3s
   ✔ Network compose-files_default    Removed                                                                                                                                             0.1s
   ✔ Volume compose-files_redis-data  Removed                                                                                                                                             0.0s
   ✅ Redis container stopped and removed (along with related volume)
   Complete uninstallation finished

   Press Enter to continue...
   ```

> **End of step 3.3.** The WFM prerequisites are removed.

---

**Next:** Cleanup is complete. Return to the [Setting Up the Code First Sandbox](./setup-guide.md#cleanup) guide.