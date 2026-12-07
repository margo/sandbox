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

1. Open the [Workload Fleet Manager (`wfm.sh`)](../env-setup.md#workload-fleet-manager-wfmsh) section of the environment setup guide. It lists every WFM variable and explains each one.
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
<!-- Placeholder: paste live output of wfm.sh option 1 here. -->
```

> **End of step 1.2.** Prerequisites are installed.

### 1.3 Obtain the WFM Identity

WFM needs an X.509-SVID from MIS. Choose one mode:

| Mode | Who generates the private key | Use when |
|------|------------------------------|----------|
| **Installed** | MIS generates the key and the certificate together | The private key can leave the host. |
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

4. Note the output directory that the script reports. In the default setup, it is `$HOME/workspace/sandbox/scripts/x509svid-wfm1`.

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
mkdir -p $HOME/symphony/api/mis   # Create the folder for MIS trust material.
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

| Device | SPIFFE ID |
|--------|-----------|
| Docker device (Device VM 2) | `spiffe://margo.org/margo/wfm/wfm1/client/compose-client` |
| K3s device (Device VM 1) | `spiffe://margo.org/margo/wfm/wfm1/client/helm-client` |

> **Important:** If you changed the trust domain during MIS setup, replace `margo.org` in each SPIFFE ID with your trust domain. The SPIFFE ID must match the trust domain that MIS uses.

These are examples. You can use your own `wfm-id` and `wfm-client-id` values.

**Example output:**

```text
[INFO] ✅ Added:   spiffe://margo.org/margo/wfm1/wfm/client/compose-client

[INFO] 📊 Summary — Added: 1 | Skipped (duplicates): 0

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Current SPIFFE IDs in: /root/symphony/api/mis/authorized-clients.json
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
   1. spiffe://plugfest.margo.org/margo/wfm1/symphony1/client/helm-client
   2. spiffe://plugfest.margo.org/margo/wfm1/symphony1/client/compose-client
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
2. Select **<!-- TODO: confirm menu option --> Start Symphony**.

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of starting Symphony here. -->
   ```

3. Select **<!-- TODO: confirm menu option --> Install Observability Stack**.

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of observability stack install here. -->
   ```

> **End of step 1.6.** WFM and the observability stack are running.

### 1.7 Verify the Installation

1. Check the WFM containers:
   ```bash
   docker ps   # List the running WFM containers.
   ```

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of docker ps here. -->
   ```

2. Check the Symphony logs. Press `Ctrl+C` to exit.
   ```bash
   docker logs -f <symphony-container-name>   # Follow the Symphony logs.
   ```

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of Symphony logs here. -->
   ```

> **Note:** Services start automatically after a reboot. If they do not, select the start options again from the WFM menu.

> **End of step 1.7.** The WFM installation is verified.

---

**Next:** Installation is complete. Return to the [Setting Up the Code First Sandbox](./setup-guide.md) guide to set up the Device Agent, or continue to [Section 2: WFM Operation](#section-2-wfm-operation).

## Section 2: WFM Operation

For day-to-day operations, such as managing workloads, devices, and authorized WFM Clients, see the [WFM Operations Guide](../operations-guide.md).

---

**Next:** Return to the [Setting Up the Code First Sandbox](./setup-guide.md#operation) guide, or continue to [Section 3: Cleanup](#section-3-cleanup).

## Section 3: Cleanup

Run these steps in order to remove WFM from the main VM.

### 3.1 Stop Symphony

Stops the Symphony service.

1. Open the WFM menu:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **4) Symphony: Stop**.

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of wfm.sh option 4 here. -->
   ```

> **End of step 3.1.** Symphony is stopped.

### 3.2 Uninstall the Observability Stack

Stops and removes the WFM observability stack.

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **6) ObservabilityStack: Stop**. <!-- TODO: confirm menu option number. -->

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of wfm.sh option 6 here. -->
   ```

> **End of step 3.2.** The observability stack is removed.

### 3.3 Uninstall Prerequisites

Removes the WFM prerequisites that `wfm.sh` installed.

1. Open the WFM menu if it is not already open:
   ```bash
   sudo -E bash wfm.sh   # Run the WFM menu with the environment variables preserved.
   ```
2. Select **2) PreRequisites: Cleanup**.
3. When prompted about Redis data, choose whether to delete it:
   - Enter **y** to delete the Redis data. All WFM workload and device data is lost.
   - Enter **n** to keep the Redis data.

   **Example output:**

   ```text
   <!-- Placeholder: paste live output of wfm.sh option 2 here, including the Redis data prompt. -->
   ```

> **Warning:** Deleting Redis data removes all WFM state. Back up the data first if you need it.

> **End of step 3.3.** The WFM prerequisites are removed.

---

**Next:** Cleanup is complete. Return to the [Setting Up the Code First Sandbox](./setup-guide.md#cleanup) guide.