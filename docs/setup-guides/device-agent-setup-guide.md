##### [Back To Setup Guide](./setup-guide.md)

# Device Agent Setup Guide

This guide installs, operates, and cleans up the Device Agent on a device VM. The Device Agent runs on K3s (Helm-capable device) or Docker (Compose-capable device). It uses an X.509-SVID issued by MIS to identify itself to WFM through a WFM Client.

> **Before you start:**
> - MIS and WFM are running on the main VM. See the [WFM Setup Guide](./wfm-setup-guide.md).
> - The WFM Client SPIFFE ID is authorized in WFM.
> - Steps 1 and 2 of the [Setting Up the Code First Sandbox](./setup-guide.md) guide are complete on this device VM.

## Section 1: Installation

### 1.1 Set Environment Variables for the Device Agent

Set the Device Agent variables in `device-agent.env` before you run `device-agent.sh`. The defaults work for most setups.

1. Open the [Device Agent (`device-agent.sh`)](../env-setup.md#device-agent-device-agentsh) section of the environment setup guide. It lists the Device Agent variables and explains each one.
2. Open the Device Agent environment file and review the values:
   ```bash
   nano $HOME/workspace/sandbox/scripts/device-agent.env
   ```
3. Change only the values that you modified in earlier steps. Typical changes are:
   - `WFM_HOST` and `EXPOSED_HARBOR_HOST`: these must match the values used on the main VM.
   - `MIS_DISCOVERY_URL` and `MIS_TRUSTBUNDLE_URI`: use the same values as in `wfm.env`, as obtained from MIS installation.
4. Save the file, then return to this guide.

> **End of step 1.1.** The Device Agent environment variables are set.

### 1.2 Prepare the Identity Folder

The Device Agent identity files are stored on the device VM in a directory for its device type.

1. Create the folder for your device type:

   **Compose-capable device (Docker):**
   ```bash
   mkdir -p $HOME/certs/compose-identity
   ```

   **Helm-capable device (K3s):**
   ```bash
   mkdir -p $HOME/certs/helm-identity
   ```

> **End of step 1.2.** The identity folder exists.

### 1.3 Obtain the Device Agent Identity

The Device Agent needs an X.509-SVID and a private key. Choose one mode:

| Mode | Who generates the private key | Use when |
|------|------------------------------|----------|
| **Installed** | MIS generates the key and the certificate together | The private key can leave the device VM. |
| **Enrolled** | The Device Agent generates its own key and CSR | The private key must stay on the device VM, for example in an HSM. |

#### Option A: Installed Mode

Use Installed mode when MIS should generate the private key for the Device Agent.

1. On the **main VM**, follow [Generate an X.509 SVID](./svid-generation.md#generate-an-svid) using **Installed mode**. You can use the following values as defaults:
   - WFM ID: `wfm1`
   - WFM Client ID: `compose-client` (Compose device) or `helm-client` (Helm device)

2. On the **device VM**, copy the generated files into the identity folder. If you use `scp`, run the command for your device type. Replace `<user>` and `<ip of main vm>` with your values.

   **Compose-capable device:**
   ```bash
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-compose-client/payload-cert.pem $HOME/certs/compose-identity
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-compose-client/payload-key.pem $HOME/certs/compose-identity
   ```

   **Helm-capable device:**
   ```bash
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-helm-client/payload-cert.pem $HOME/certs/helm-identity
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-helm-client/payload-key.pem $HOME/certs/helm-identity
   ```

   > **Note:** The paths change if you use a different WFM ID or WFM Client ID. Adapt the paths to match your values.

3. Keep `payload-key.pem` secure.

#### Option B: Enrolled Mode

Use Enrolled mode when the Device Agent private key must stay on the device VM.

1. On the **device VM**, open the Device Agent menu:
   ```bash
   cd $HOME/workspace/sandbox/scripts
   sudo -E bash device-agent.sh
   ```
2. Select **11) Generate Private Key & CSR (Enrolled Mode)**. The script asks for an optional SPIFFE ID. It creates the private key and CSR in `$HOME/certs/compose-identity` or `$HOME/certs/helm-identity`, based on the device type you selected.

   > **Note (renewal):** If a valid private key already exists in the identity folder, the script reuses it and creates only a fresh CSR. The key pair does not change.

3. Copy the CSR to the main VM. Run these commands on the **device VM**. Replace `<user>` and `<ip of main vm>` with your values.

   **Compose-capable device:**
   ```bash
   ssh <user>@<ip of main vm> "mkdir -p $HOME/workspace/sandbox/scripts/compose-identity" && scp $HOME/certs/compose-identity/payload-req.csr <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/compose-identity/
   ```

   **Helm-capable device:**
   ```bash
   ssh <user>@<ip of main vm> "mkdir -p $HOME/workspace/sandbox/scripts/helm-identity" && scp $HOME/certs/helm-identity/payload-req.csr <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/helm-identity/
   ```

4. On the **main VM**, note the full path of the copied CSR file. Then follow [Generate an X.509 SVID](./svid-generation.md#generate-an-svid) using **Enrolled mode**. Provide the CSR path when prompted. Use the following values:
   - WFM ID: `wfm1`
   - WFM Client ID: `compose-client` (Compose device) or `helm-client` (Helm device)

5. On the **device VM**, copy the signed certificate back. Run the command for your device type:

   **Compose-capable device:**
   ```bash
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-compose-client/payload-cert.pem $HOME/certs/compose-identity
   ```

   **Helm-capable device:**
   ```bash
   scp <user>@<ip of main vm>:$HOME/workspace/sandbox/scripts/x509svid-wfm1-helm-client/payload-cert.pem $HOME/certs/helm-identity
   ```

> **End of step 1.3.** The Device Agent identity files are in the identity folder.

### 1.4 Copy Shared Trust Material (Both Modes)

Run these steps on the **device VM** for both Installed and Enrolled modes. Replace `<user>` and `<IP of main VM>` with your values.

```bash
scp <user>@<IP of main VM>:$HOME/mis-deployment/certs/https-ca.crt $HOME/certs/
scp <user>@<IP of main VM>:$HOME/mis-deployment/certs/trust-bundle.json $HOME/certs/
scp <user>@<IP of main VM>:$HOME/sandbox/scripts/harbor/certs/harbor.crt $HOME/certs/
scp <user>@<IP of main VM>:$HOME/mis-deployment/certs/https-ca-trust-pin.txt $HOME/certs/
```

| File | Purpose | Required |
|------|---------|----------|
| `https-ca.crt` | Connects to MIS by domain name | Optional |
| `trust-bundle.json` | Static trust bundle | Yes |
| `harbor.crt` | Connects to the OCI registry | Yes |
| `https-ca-trust-pin.txt` | Connects to MIS by IP address | Optional |

**Optional: trust pin file.** Copy `https-ca-trust-pin.txt` only if you connect to MIS by IP address. You can omit it if your MIS URLs use a domain name, or you do not use MIS HTTPS URLs.

**Optional: trust anchor file.** Copy `https-ca.crt` only if you connect to MIS by Domain name. You can omit it if your MIS URLs use a IP Address, or you do not use MIS HTTPS URLs.


> **End of step 1.4.** All required trust material is in `$HOME/certs`.

### 1.5 Generate Labels for the Device (Optional)

   If you want device to inherit user-defined labels, first create the required labels using the provided helper script.

   Run on **device VM**:

   ```bash
   cd $HOME/workspace/sandbox/scripts
   sudo -E bash create-device-labels.sh
   ```
   and follow on screen instructions to create user defined labels. Prefixing with an organization domain is RECOMMENDED for supplier-specific labels.

   Alternatively, if you have labels prepared & just want to use them without using above helper script, you can:
   - Create a labels.json file in `$HOME/workspace/sandbox/`
   - Paste your labels as a json object in labels.json, finally file should look like this: 
      ```json
      {
        "northstarida.com/hypervisor": "hyper-v",
        "northstarida.com/wasm.runtime": [
            "wamr"
        ],
        "northstarida.com/wasm.package.format": [
            ".wasm",
            ".aot"
        ],
        "northstarida.com/os": "zephyr"
      }
      ```


### 1.6 Install Pre-Requisites

1. Go to the scripts folder:
   ```bash
   cd $HOME/workspace/sandbox/scripts
   ```
2. Open the Device Agent menu:
   ```bash
   sudo -E bash device-agent.sh
   ```
3. Select **1) Install-prerequisites**.

> ⚠️ If the script says `🚨 User added to group 'docker'! You need to restart the installation from a new bash session.`, then open a new bash session and run option 1 again.

> **End of step 1.6.** Pre-requisites are installed.

### 1.7 Start the Device Agent

From the Device Agent menu, select the option for your device type:

- **3) WFM-Client-Start(docker-compose-device)** for a Compose-capable device
- **5) WFM-Client-Start(k3s-device)** for a Helm-capable device

The script checks the identity files and trust material before it starts. If it reports a missing file, return to Section 1.3 or 1.4.

> **End of step 1.7.** The Device Agent is running.

### 1.8 Verify the Device Agent

1. From the Device Agent menu, select **7) WFM-Client-Status** to check that the Device Agent is running.
2. Review the logs. The Device Agent should report that it connected to WFM through the WFM Client. Press `Ctrl+C` to exit the log view.

> **End of step 1.8.** The Device Agent is verified.

### 1.9 Add Monitoring (Observability)

From the Device Agent menu, select **8) OTEL-collector-promtail-installation**. This option installs the OTEL Collector and Promtail on the device VM.

The observability stack pushes data to the following ports on the main VM:

| Service | Port |
|---------|------|
| Jaeger | 30417 |
| Prometheus | 30909 |
| Loki | 32100 |

> **End of step 1.9.** Monitoring is configured.

> **End of Section 1.** The Device Agent installation is complete. Follow same guide to install for compose-client OR helm-client.
>
> Next, choose one of the following:
> - **Continue operations:** Return to the [Setting Up the Code First Sandbox - Operations](./setup-guide.md#operation) guide to interact with the Sandbox.
> - **Clean up:** Read [Section 2: Cleanup](#section-2-cleanup) to learn how to remove the Device Agent and, optionally, reset the device identity.


## Section 2: Cleanup

Run the steps in order. Each step depends on the previous one.

### 2.1 Remove the Device Agent

1. Go to the scripts folder:
   ```bash
   cd $HOME/workspace/sandbox/scripts
   ```
2. Open the Device Agent menu:
   ```bash
   sudo -E bash device-agent.sh
   ```
3. Uninstall the observability stack. Select **9) OTEL-collector-promtail-uninstallation**. This option removes the OTEL Collector and Promtail installed in step 1.9.
4. Stop the WFM Client for your device type:
   - **4) WFM-Client-Stop (docker-compose-device)** for a Compose-capable device
   - **6) WFM-Client-Stop (k3s-device)** for a Helm-capable device

   The script stops the service and prompts you to clean up its data. Confirm the cleanup prompt to remove the device agent data.
5. Uninstall the prerequisites. Select **2) Uninstall-prerequisites**. This option removes some of the prerequisites installed in step 1.6.
6. Remove the installation files. Select **10) cleanup-residual**. This option removes the `$HOME/sandbox` and `$HOME/symphony` directories.
7. Select **13) Exit** to close the menu.

> **End of step 2.1.** The Device Agent and its installation files are removed.

### 2.2 Remove the Device Identity and Trust Material (Manual, Optional)

The cleanup in step 2.1 does not remove `$HOME/certs`. Remove this directory manually only when you want to reset the entire identity, including the SVID, private key, and trust material.

> ⚠️ **Warning:** This deletes the Device Agent certificate, private key, and trust material. You must generate a new identity (Section 1.3) and copy the trust material again (Section 1.4) before the next installation.

```bash
rm -rf $HOME/certs
```

> **End of step 2.2.** The device identity is reset.
---

**Next:** Return to the [Setting Up the Code First Sandbox - Cleanup](./setup-guide.md#cleanup) guide.