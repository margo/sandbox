##### [Back To Setup Guide](./setup-guide.md)

# Margo Identity Service (MIS)

This guide installs, operates & cleans up the Margo Identity Service (MIS) on the main VM. MIS issues the X.509-SVIDs for WFM and WFM Client, and serves the Trust Bundle that peers validate against.

> **Before you start:** Steps 1 and 2 of the [Setting Up the Code First Sandbox](./setup-guide.md) guide must be complete on the main VM. If you have not done them, go to the setup guide and complete them first. 
> - [Step 1: Get the Setup Files](./setup-guide.md#step-1-get-the-setup-files) 
> - [Step 2: Set Up the Environment](./setup-guide.md#step-2-set-up-the-environment) 


## Prerequisite: Setup Environment Variables for MIS

Set the MIS variables before you run `mis.sh`. The script uses them to derive the Trust Domain, the MIS host name, and the port. WFM and Device Agent use the same values, so set them once and keep them consistent.

1. Open the MIS environment file:
   ```bash
   nano $HOME/workspace/sandbox/scripts/mis.env   # Open the MIS environment file in a text editor.
   ```
2. Review the values. Most users can keep the defaults. See [Setup Environment Variables for MIS](../env-setup.md#margo-identity-service-missh) for how to set each variable.

> **Return here:** Once you have completed the environment variable setup, come back to this guide and continue with Section 1.

## Section 1: MIS Installation

### 1.1 Install Prerequisites

Installs the basic tools, Go, and Docker with Docker Compose.

1. Go to the scripts folder:
   ```bash
   cd $HOME/workspace/sandbox/scripts   # Move to the folder that contains mis.sh.
   ```
2. Open the MIS menu:
   ```bash
   sudo -E bash mis.sh   # Run the MIS menu with the environment variables preserved.
   ```
3. Select **1) PreRequisites: Setup**.

This takes 1 to 5 minutes.
> ⚠️ If the script says `🚨 User added to group 'docker'! You need to restart the installation from a new bash session.` then you must run: Option 1 again to complete the setup.

> **End of step 1.1.** Prerequisites are installed.

### 1.2 Set Up the PKI

Generates the initial certificate authorities, the server certificate, and the trust pin used to bootstrap trust in MIS.

1. Open the MIS menu if it is not already open:
   ```bash
   sudo -E bash mis.sh   # Run the MIS menu with the environment variables preserved.
   ```
2. Select **3) Factory Bootstrap: Generate Root CAs**.

The script writes these files to `$HOME/mis-deployment/certs`:

| File | Purpose |
|------|---------|
| `https-ca.key` | Private key of the HTTPS CA. Keep it secret. |
| `https-ca.crt` | Certificate of the HTTPS CA. Used as an initial trust anchor. |
| `ca.key` | Private key of the minter CA, which signs SVIDs. Keep it secret. |
| `ca.crt` | Certificate of the minter CA. |
| `https-server.key` | Private key of the MIS HTTPS server. |
| `https-server.crt` | Certificate of the MIS HTTPS server, signed by the HTTPS CA. |
| `https-ca-trust-pin.txt` | SPKI SHA-256 trust pin of the HTTPS CA, in `sha256/<base64>` format. |

#### Understanding the Initial Bootstrap Trust Anchor

A principal (WFM or WFM Client) must trust MIS before it can fetch anything from MIS. The trust anchor for that first connection cannot be fetched from MIS, so the operator provides it through the provisioning channel. You can use either of these two items:

- **`https-ca.crt`:** The CA certificate that signs the MIS server certificate.
- **`https-ca-trust-pin.txt`:** A pin of the HTTPS CA's public key. Use this when the principal reaches MIS by IP address instead of a domain name.

The trust pin is the SHA-256 hash of the CA's public key info, encoded in base64. It is taken from the CA, not the server certificate, so it stays valid when the server certificate is renewed. Pre-distribute a successor pin before the CA expires.

> **Important:** Copy `https-ca.crt` or `https-ca-trust-pin.txt` and keep them handy. You need one of them when you install WFM and Device Agent.

> **End of step 1.2.** The PKI is generated.

### 1.3 Install MIS

Deploys MIS as a Docker container and prints the URLs that WFM and Device Agent need.

1. Open the MIS menu if it is not already open:
   ```bash
   sudo -E bash mis.sh   # Run the MIS menu with the environment variables preserved.
   ```
2. Select **4) Margo Identity Service: Install**.
3. Wait for the deployment to finish. The script prints the Principal Setup Notice at the end.

**Example output** 

```text
╔══════════════════════════════════════════════════════════════════════════╗
║                    📋  PRINCIPAL SETUP NOTICE                            ║
╠══════════════════════════════════════════════════════════════════════════╣
║  An operator can set up a principal using any of the following methods:  ║
║                                                                          ║
║  1. Discovery Document URL                                               ║
║     (domain) : https://mis.margo.org:9443/.well-known/margo
║     (IP)     : https://192.168.1.102:9443/.well-known/margo
║                                                                          ║
║  2. Trust Bundle URI                                                     ║
║     (domain) : https://mis.margo.org:9443/.well-known/spiffe/bundle.json
║     (IP)     : https://192.168.1.102:9443/.well-known/spiffe/bundle.json
║                                                                          ║
║  TLS verification:                                                       ║
║   • Domain URLs : use '/root/mis-deployment/certs/https-ca.crt'                        ║
║   • IP URLs     : use '/root/mis-deployment/certs/https-ca-trust-pin.txt' (SPKI pin)   ║
╚══════════════════════════════════════════════════════════════════════════╝

```

> **Important:** Copy the Discovery Document URL, the Trust Bundle URI, and the trust anchor (`https-ca.crt` or `https-ca-trust-pin.txt`). Keep them handy. You need them to set `wfm.env` and `device-agent.env` during WFM and Device Agent installation.

> **End of step 1.3.** MIS is installed and running.

### 1.4 Verify the Installation

1. Check that the MIS container is running:
   ```bash
   docker ps --filter "name=margo-identity-service"   # List the running MIS container.
   ```
2. Check the Discovery endpoint. The `-k` flag skips verification of the local CA, so use it only for this test:
   ```bash
   curl -k https://mis.margo.org:9443/.well-known/margo   # Request the Discovery document from MIS.
   ```
   Output will look something like this:
   ```json
    {
        "trustBundleUri": "https://mis.margo.org:9443/.well-known/spiffe/bundle.json",
        "trustDomain": "margo.org"
    }
   
   ```
3. Check the Trust Bundle endpoint:
   ```bash
   curl -k https://mis.margo.org:9443/.well-known/spiffe/bundle.json   # Request the Trust Bundle from MIS.
   ```
   Output will look something like this:
   ```json
    {
        "keys": [
        {
            "use": "x509-svid",
            "kty": "EC",
            "crv": "P-256",
            "x": "1z7XEcnHBMbCf7uwY5qj1S5JCX8zwfRpCdpb9cLapxA",
            "y": "SbyLxJEI1g1gp372ryeU9ToDeB6lmop-WuJ0IgdMsdM",
            "x5c": ["MIICnTCCAkOgAwIBAgIUOR49TklQDugzV1ySHE1m0jXvPvgwCgYIKoZIzj0EAwIwgZsxCzAJBgNVBAYTAklOMRAwDgYDVQQIDAdIYXJ5YW5hMREwDwYDVQQHDAhHdXJ1Z3JhbTESMBAGA1UECgwJQ2FwZ2VtaW5pMRswGQYDVQQLDBJNYXJnbyBTYW5kYm94IFRlYW0xEjAQBgNVBAMMCW1hcmdvLm9yZzEiMCAGCSqGSIb3DQEJARYTYWRtaW5AY2FwZ2VtaW5pLmNvbTAeFw0yNjExMzAxNDE1MzVaFw0zNjExMjcxNDE1MzVaMIGbMQswCQYDVQQGEwJJTjEQMA4GA1UECAwHSGFyeWFuYTERMA8GA1UEBwwIR3VydWdyYW0xEjAQBgNVBAoMCUNhcGdlbWluaTEbMBkGA1UECwwSTWFyZ28gU2FuZGJveCBUZWFtMRIwEAYDVQQDDAltYXJnby5vcmcxIjAgBgkqhkiG9w0BCQEWE2FkbWluQGNhcGdlbWluaS5jb20wWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAATXPtcRyccExsJ/u7BjmqPVLkkJfzPB9GkJ2lv1wtqnEEm8i8SRCNYNYKd+9q8nlPU6A3gepZqKflridCIHTLHTo2MwYTAfBgNVHSMEGDAWgBQRko1rptq+fOOh3rxSfgB2wfFWiDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUEZKNa6bavnzjod68Un4AdsHxVogwCgYIKoZIzj0EAwIDSAAwRQIgYlocJjoruDnLKD8sZO5jETo0V76dveQrKGJUTrOvutICIQDcDDyC/k7lYZA3prjTRj0tNuuJ9fbKxXoUnjmtCjRXxg=="]
        }
    ],
        "spiffe_sequence": 1,
        "spiffe_refresh_hint": 500
    }
   ```

If the container is not running, check its logs:

```bash
docker logs margo-identity-service   # Show the MIS container logs.
```

> **End of step 1.4.** The MIS installation is verified.

---

## Section 2: MIS Operation

Each operation below runs from the MIS menu. Open it first:

```bash
sudo -E bash mis.sh   # Run the MIS menu with the environment variables preserved.
```

### 2.1 Obtain Static Trust Bundle

Downloads the Trust Bundle as a file on disk. Principals need this file for static configuration, which is mandatory according to Margo MIAF specification (setting up the bundle floor).

1. Open the MIS menu, as shown above.
2. Select **7) Obtain Static Trust Bundle**.
3. The file is saved to the path shown in the script output (`$HOME/mis-deployment/certs/trust-bundle.json`). 


The script output looks like this:
```text
╔══════════════════════════════════════════════════════════════════════════╗
║                        📋  DEPLOYMENT NOTICE                           ║
╠══════════════════════════════════════════════════════════════════════════╣
║  The following files in '/root/mis-deployment/certs'
║  are required when deploying a WFM or WFM Client:                      ║
║                                                                          ║
║   • https-ca.crt        — HTTPS CA certificate for MIS TLS trust       ║
║   • https-ca-trust-pin.txt — CA trust pin for certificate pinning       ║
║   • trust-bundle.json   — SPIFFE trust bundle (JWK Set) used      ║
║                           as a fallback trust source                    ║
║                                                                          ║
║  Provide these to your WFM / WFM Client configuration so they can:     ║
║   ✔ Contact MIS over HTTPS with proper TLS verification                ║
║   ✔ Bootstrap trust using the static trust bundle as a fallback        ║
╚══════════════════════════════════════════════════════════════════════════╝
```

The json file content looks like this: 

```json
{
    "keys": [
    {
        "use": "x509-svid",
        "kty": "EC",
        "crv": "P-256",
        "x": "1z7XEcnHBMbCf7uwY5qj1S5JCX8zwfRpCdpb9cLapxA",
        "y": "SbyLxJEI1g1gp372ryeU9ToDeB6lmop-WuJ0IgdMsdM",
        "x5c": ["MIICnTCCAkOgAwIBAgIUOR49TklQDugzV1ySHE1m0jXvPvgwCgYIKoZIzj0EAwIwgZsxCzAJBgNVBAYTAklOMRAwDgYDVQQIDAdIYXJ5YW5hMREwDwYDVQQHDAhHdXJ1Z3JhbTESMBAGA1UECgwJQ2FwZ2VtaW5pMRswGQYDVQQLDBJNYXJnbyBTYW5kYm94IFRlYW0xEjAQBgNVBAMMCW1hcmdvLm9yZzEiMCAGCSqGSIb3DQEJARYTYWRtaW5AY2FwZ2VtaW5pLmNvbTAeFw0yNjExMzAxNDE1MzVaFw0zNjExMjcxNDE1MzVaMIGbMQswCQYDVQQGEwJJTjEQMA4GA1UECAwHSGFyeWFuYTERMA8GA1UEBwwIR3VydWdyYW0xEjAQBgNVBAoMCUNhcGdlbWluaTEbMBkGA1UECwwSTWFyZ28gU2FuZGJveCBUZWFtMRIwEAYDVQQDDAltYXJnby5vcmcxIjAgBgkqhkiG9w0BCQEWE2FkbWluQGNhcGdlbWluaS5jb20wWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAATXPtcRyccExsJ/u7BjmqPVLkkJfzPB9GkJ2lv1wtqnEEm8i8SRCNYNYKd+9q8nlPU6A3gepZqKflridCIHTLHTo2MwYTAfBgNVHSMEGDAWgBQRko1rptq+fOOh3rxSfgB2wfFWiDAPBgNVHRMBAf8EBTADAQH/MA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUEZKNa6bavnzjod68Un4AdsHxVogwCgYIKoZIzj0EAwIDSAAwRQIgYlocJjoruDnLKD8sZO5jETo0V76dveQrKGJUTrOvutICIQDcDDyC/k7lYZA3prjTRj0tNuuJ9fbKxXoUnjmtCjRXxg=="]
    }],
    "spiffe_sequence": 1,
    "spiffe_refresh_hint": 500
}
```

> **End of step 2.1.** The Static Trust Bundle is saved to disk.

**Next:** Return to the [WFM and Device Agent installation steps](./setup-guide.md#step-4-workload-fleet-manager-wfm) in the setup guide, or continue to the next operation.

### 2.2 Generate SVID

Issues an X.509-SVID for a principal (WFM or WFM Client). The SVID identifies the principal to its peers.

You can follow this step as many times as required to generate SVIDs for different principals.

1. Open the MIS menu, as shown above.
2. Select **6) Generate SVID**.
3. Choose a mode when prompted:
   - **Installed mode:** MIS generates the private key and the certificate together. Use this when the key may leave the host.
   - **Enrolled mode:** The principal generates its own key and sends a certificate signing request (CSR). MIS signs it. Use this when the private key must stay on the host, for example with an HSM.

For step-by-step instructions for both modes, see [Generate an X.509 SVID](./svid-generation.md#generate-an-x509-svid).


**Next:** Return to the [WFM and Device Agent installation steps](./setup-guide.md) in the setup guide, or generate another SVID for a different principal.
> **End of step 2.2.** The SVID is generated for the selected principal.

### 2.3 Identity Lifecycle

Covers the operator tasks that follow installation: checking SVID expiry, renewing identities, re-issuing identities to replacement principals, revoking access, and replacing the Root CA. For the full lifecycle model and specification mapping, see [Identity Lifecycle and Operator Playbooks](../identity-lifecycle.md).

#### SVID Lifetime and Expiry

By default, MIS issues every SVID with a 7-day (604800 seconds) lifetime. When you run **6) Generate SVID**, you can enter a different TTL in seconds. After expiry, the principal can no longer authenticate.

Check the expiry date of a certificate:

```bash
openssl x509 -in $HOME/workspace/sandbox/scripts/x509svid-<id>/payload-cert.pem -noout -enddate   # Show the expiry date of the SVID.
```

Schedule renewal before the SVID expires. Expiry depends on accurate clocks on the issuing host and the verifier. If the clocks are not reliable, use allowlist removal or a trust bundle reset instead. For details, see [SVID Lifetime and Expiry](../identity-lifecycle.md#svid-lifetime-and-expiry).

#### Renewal

Renewal replaces the certificate for an existing SPIFFE ID before it expires. The SPIFFE ID does not change.

1. Open the MIS menu, as shown above.
2. Select **6) Generate SVID** and use the same SPIFFE ID as the principal you are renewing.
3. Replace the identity files on the principal. For Installed mode, replace `payload-cert.pem` and `payload-key.pem`. For Enrolled mode, replace only `payload-cert.pem`, and keep the existing private key.
4. Restart the principal so it loads the new identity. Replacing the files alone does not reload them.
5. Verify that the principal reconnects to WFM.

Generated files are written to `./x509svid-<id>/` in the folder from which you ran `mis.sh`. For per-principal copy and restart commands, see [Renewal](../identity-lifecycle.md#renewal).

> **Note:** If you renew the WFM identity, you must also regenerate the WFM Client SVIDs. WFM Client identities are bound to a specific WFM ID.

#### Re-issuance

Re-issuance gives an SVID to a replacement principal, for example after a device is replaced. Unlike renewal, it creates a new principal.

1. Choose a fresh SPIFFE ID for the replacement. Reuse the original SPIFFE ID only if the retired principal's private key is destroyed, or if the overlap with its old SVID is acceptable.
2. Generate the SVID with **6) Generate SVID**, as described in [2.2 Generate SVID](#22-generate-svid).
3. For a WFM Client, make sure the SPIFFE ID contains the ID of the target WFM. For a WFM Client, add the new SPIFFE ID to the WFM allowlist.
4. Install the new identity on the replacement principal and start it.
5. Remove the retired principal's SPIFFE ID from the WFM allowlist, as described in [Revocation](#revocation).

For the full procedure, see [Re-issuance](../identity-lifecycle.md#re-issuance).

#### Revocation

MIS does not provide certificate-level revocation. Access is withdrawn in one of the following ways:

| Method | Effect | Scope |
|--------|--------|-------|
| Allowlist removal | Withdraws authorization at the application layer. The SVID stays valid until it expires. | One principal |
| Trust bundle reset | Invalidates every SVID that chains to the replaced Root CA. | All principals |
| Expiry | The SVID stops working when it expires. | One principal, after expiry |

> **Note:** The WFM allowlist must keep at least one entry. An empty allowlist stops all communication. To replace a client, add the new SPIFFE ID before you remove the old one.

For allowlist steps and propagation behavior, see [Revocation](../identity-lifecycle.md#revocation) and [Session Behavior and Propagation](../identity-lifecycle.md#session-behavior-and-propagation).

#### Trust Bundle and Root CA Replacement

Use a hard reset only when the Root CA is compromised. It affects all principals.

1. Replace the Root CA files in `$HOME/mis-deployment/certs`. Keep the names `ca.crt` and `ca.key`.
2. Restart MIS:

   ```bash
   sudo docker restart margo-identity-service   # Restart MIS to load the new Root CA.
   ```

3. Generate new SVIDs for WFM and every WFM Client, then distribute and restart each principal.

MIS does not hot-reload the Root CA. Staged rotation is planned for a future release. For the full procedure, see [Trust Bundle and Root CA Replacement](../identity-lifecycle.md#trust-bundle-and-root-ca-replacement).

> **End of step 2.3.**

**Next:** Return to the [WFM and Device Agent installation steps](./setup-guide.md) in the setup guide, or continue to cleanup.

## Section 3: Cleanup

### 3.1 Uninstall MIS

Stops the MIS service and removes its deployment files. The generated PKI is kept.

1. Open the MIS menu, as shown above.
2. Select **5) Margo Identity Service: Uninstall**.

This removes `docker-compose.yaml` and `configuration.json`. The certificates in `$HOME/mis-deployment/certs` remain.

> **End of step 3.1.** MIS is uninstalled and the PKI is kept.

### 3.2 Uninstall Prerequisites

Removes the MIS deployment folder and the components installed by `mis.sh`.

1. Open the MIS menu, as shown above.
2. Select **2) PreRequisites: Cleanup**.

> **Warning:** This deletes `$HOME/mis-deployment`, including the PKI and the trust material. Any principal that relies on the old trust anchor must be re-provisioned with the new one. Back up `certs` first if you need it.

> **End of step 3.2.** The MIS prerequisites are removed.

---

**Next:** Cleanup is complete. Return to the [cleanup step](./setup-guide.md) in the setup guide.

## Reference

### Files in `$HOME/mis-deployment`

| Path | Description |
|------|-------------|
| `certs/` | PKI files generated in 1.2, including `https-ca-trust-pin.txt`. |
| `docker-compose.yaml` | MIS deployment definition, created at install. |
| `configuration.json` | MIS runtime configuration, created at install. |

### MIS Variables (`mis.env`)

| Variable | Purpose |
|----------|---------|
| `MIS_TRUSTDOMAIN` | Trust domain. MIS is reachable at `mis.<MIS_TRUSTDOMAIN>`. |
| `EXPOSED_MIS_PORT` | Host port for MIS. Default: `9443`. |
| `MIS_TRUSTBUNDLEURI` | Path of the Trust Bundle. Default: `.well-known/spiffe/bundle.json`. |
| `MIS_IPADDRESS` | IP address MIS uses. If unset, the first address from `hostname -I` is used. |
| `SANDBOX_REPO_BRANCH` | Branch or tag used for deployment. Default: `main`. |

For full details, see [Setup Environment Variables for MIS](../env-setup.md#margo-identity-service-missh).

### URL Patterns

| Endpoint | Pattern |
|----------|---------|
| Discovery | `https://mis.<MIS_TRUSTDOMAIN>:<EXPOSED_MIS_PORT>/.well-known/margo` |
| Trust Bundle | `https://mis.<MIS_TRUSTDOMAIN>:<EXPOSED_MIS_PORT>/<MIS_TRUSTBUNDLEURI>` |