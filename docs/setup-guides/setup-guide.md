##### [Back To Main](../../README.md)

# Setting Up the Code First Sandbox

This guide is an entry point for setting up the Code First Sandbox. It covers the shared prerequisites and base configuration for all virtual machines (VMs). Component-specific steps are covered in the sections below.

## Contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
  - [Operating System](#operating-system)
  - [Virtualization](#virtualization)
  - [Network](#network)
  - [Virtual Machines](#virtual-machines)
- [Step 1: Get the Setup Files](#step-1-get-the-setup-files)
- [Step 2: Set Up the Environment](#step-2-set-up-the-environment)
- [Step 3: Margo Identity Service (MIS)](#step-3-margo-identity-service-mis)
  - [Choose Your MIS](#choose-your-mis)
  - [Install the Sandbox MIS](#install-the-sandbox-mis)
  - [Bring Your Own MIS](#bring-your-own-mis)
- [Step 4: Workload Fleet Manager (WFM)](#step-4-workload-fleet-manager-wfm)
  - [Choose Your WFM](#choose-your-wfm)
  - [Install the Sandbox WFM (Symphony)](#install-the-sandbox-wfm-symphony)
  - [Bring Your Own WFM](#bring-your-own-wfm)
- [Step 5: WFM Client](#step-5-wfm-client)
  - [Choose Your WFM Client](#choose-your-wfm-client)
  - [Install the Sandbox WFM Client](#install-the-sandbox-wfm-client)
  - [Bring Your Own WFM Client](#bring-your-own-wfm-client)
- [Operation](#operation)
- [Cleanup](#cleanup)
- [Troubleshooting](#troubleshooting)
  - [429 Too Many Requests When Pulling Images](#429-too-many-requests-when-pulling-images)
  - [Hostname Does Not Resolve](#hostname-does-not-resolve)
- [Reference Guides](#reference-guides)
- [Starting Fresh](#starting-fresh)


## Overview

The sandbox runs these components along with observability stack across three VMs:

- **Margo Identity Service (MIS)** & **Workload Fleet Manager (WFM)**: MIS issues X.509-SVIDs and serves the Trust Bundle. WFM manages workloads and devices.
- **Compose based WFM Client**: runs on Workload Target VM 1 and connects to WFM.
- **helm based WFM Client**: runs on Workload Target VM 2 and connects to WFM.

MIS and WFM run on the main VM. Each Workload Target VM runs one Workload Target type.

> **Bring your own component:** Each component section can be followed on its own. If you already run your own MIS, WFM, or WFM Client, you only need the section for the component you are replacing, plus the shared steps in this guide.

## Prerequisites

### Operating System

- Ubuntu 24.04.3 Desktop or Server (`ubuntu-24.04.3-desktop-amd64` or `ubuntu-24.04.3-live-server-amd64`)
- To check your version, run:
  ```bash
  cat /etc/os-release
  ```

### Virtualization

- Virtual Machine Manager 4.1.0 (tested)

### Network

- An internet connection on all VMs.
- All VMs must reach each other on the same network, with static IP addresses.
- VM hostnames must be lowercase.

> **Warning:** If you deploy on corporate machines or within a corporate network, you must address any special networking requirements to allow internet access. This may include proxy configuration, certificates, or firewall rules. These are outside the scope of this documentation. This warning applies to the main VM and every Workload Target VM when running the setup scripts (`mis.sh`, `wfm.sh`, and `device-agent.sh`).

### Virtual Machines

You need three VMs:

| VM | Role | vCPU | Memory | Storage | Hosts |
|----|------|------|--------|---------|-------|
| **Main VM (WFM, MIS, Observability Stack)** | Runs Workload Fleet Manager, Margo Identity Service and Observability stack | 8 | 16 GB | 100 GB | WFM, MIS |
| **Workload Target VM 1 (Helm-capable Workload Target with WFM Client, OTEL collector)** | 	Runs Kubernetes-based Workload Target (k3s) with WFM Client and OTEL Collector | 4 | 4-8 GB | 50 GB | WFM Client (K3s) |
| **Workload Target VM 2 (Compose-capable Workload Target with WFM Client, OTEL collector)** | Runs Docker-based Workload Target with WFM Client and OTEL Collector | 4 | 4-8 GB | 50 GB | WFM Client (Docker) |

> **Note:** MIS can run on a separate VM. The steps in this sandbox assume it runs on the main VM.

> 🔴 **UPGRADE FROM PREVIOUS RELEASE IS NOT SUPPORTED:** To proceed, clean up the previous release first, then start from [Step 1: Get the Setup Files](#step-1-get-the-setup-files).

## Step 1: Get the Setup Files

Run these steps on **each VM**.

1. **Install Git** (if not already installed):
   ```bash
   sudo apt-get update
   sudo apt-get install git -y
   ```

2. **Create a workspace directory:**
   ```bash
   mkdir -p $HOME/workspace
   cd $HOME/workspace
   ```

3. **Download the setup files:**
   ```bash
   git clone --filter=blob:none --sparse https://github.com/margo/sandbox.git
   cd sandbox
   git sparse-checkout init --no-cone
   git sparse-checkout set \
      scripts/*
   git checkout main
   ```

## Step 2: Set Up the Environment

Run these steps on **each VM** before starting any component.

1. **Configure hostname resolution:**
   This step enables domain-based resolution on each VM, without the need to set up DNS separately.
   1. Open `/etc/hosts`. Create the file if it does not exist.
   2. Append the following entries, replacing each placeholder with the IP address of that VM:
      ```bash
      <ip-address-of-the-wfm-machine> symphony.machine
      <ip-address-of-the-harbor-machine> harbor.machine
      <ip-address-of-the-mis-machine> mis.margo.org
      ```
      > **Note:** The MIS entry is `mis.<MIS_TRUSTDOMAIN>`. The default `MIS_TRUSTDOMAIN` is `margo.org`, which gives `mis.margo.org`. If you change `MIS_TRUSTDOMAIN` in `mis.env` at the time of installation, update this entry to match.

      Your file should look similar to this:
      ```bash
      127.0.0.1 localhost
      # The following lines are desirable for IPv6 capable hosts
      ::1 ip6-localhost ip6-loopback
      fe00::0 ip6-localnet
      ff00::0 ip6-mcastprefix
      ff02::1 ip6-allnodes

      192.11.11.11 symphony.machine
      192.11.11.11 harbor.machine
      192.11.11.11 mis.margo.org
      ```

> **Important:** Complete Steps 1 and 2 on all three VMs before you start any component.

## Step 3: Margo Identity Service (MIS)

The Margo Identity Service (MIS) issues the X.509-SVIDs for WFM and WFM Client, and serves the Trust Bundle that peers validate against. You can use the sandbox MIS, or bring your own.

### Choose Your MIS

MIS is required. Choose one of the following options:

- **Use the sandbox MIS:** Follow the [Install the Sandbox MIS](#install-the-sandbox-mis) subsection below, then follow the [Margo Identity Service (MIS) guide](./mis-setup-guide.md) (Section 1: MIS Installation). Return to this guide to set up WFM and the WFM Client.
- **Bring your own MIS:** Follow the [Bring Your Own MIS](#bring-your-own-mis) subsection below. Skip the sandbox MIS steps.


### Install the Sandbox MIS

To use the sandbox MIS, complete the following two stages of the [Margo Identity Service (MIS) guide](./mis-setup-guide.md):

1. **Installation (Section 1):** Covers prerequisites, PKI setup, and MIS installation.
2. **Obtain Static Trust Bundle (Section 2.1):** Saves the Trust Bundle to disk as `$HOME/mis-deployment/certs/trust-bundle.json`. WFM as well as the WFM Client needs this file for its static trust bundle.

When both stages are complete, return to this guide to continue with WFM and the WFM Client installation.

### Bring Your Own MIS

Your MIS can be any implementation, as long as it provides the following. For the full description of the MIS role, see [The MIS Role](https://docs.margo.org/specification/identity/identity-framework#the-mis-role) in the Margo specification.

1. **Discovery URL** (optional): an endpoint that returns a useful Trust Domain and Trust Bundle location.
2. **Trust Bundle URI** (optional): an endpoint that returns the Trust Domain's Trust Bundle.
3. **Static Trust Bundle** (required): the Trust Bundle as a JWK Set in a JSON file on disk, readable by WFM and WFM Client.
4. **Initial trust anchors** (required where WFM or WFM Client fetches material from MIS over HTTPS): the PKI material needed to connect to MIS. Provide either:
   - the CA certificate that signs the MIS server certificate, or
   - trust pins, if MIS is reached by IP address instead of a domain name.
5. **SVID issuance** (required): the ability to issue SVIDs in **enrolled mode** (the principal generates its key and sends a certificate signing request), **installed mode** (the operator generates the key and SVID), or both.

> **Note:** Items 1 and 2 are optional because the Trust Bundle can be supplied statically (item 3). Item 4 is needed only when a component fetches material from MIS over HTTPS.

## Step 4: Workload Fleet Manager (WFM)

The Workload Fleet Manager (WFM) manages workloads and devices. It runs on the main VM and requires an X.509-SVID issued by MIS, a connection to MIS to obtain the Trust Bundle (optional), and a static Trust Bundle for operator fallback (required). You can use the sandbox WFM (Symphony), or bring your own.

### Choose Your WFM

WFM is required. Choose one of the following options:

- **Use the sandbox WFM:** Follow the [Install the Sandbox WFM](#install-the-sandbox-wfm-symphony) subsection below.
- **Bring your own WFM:** Follow the [Bring Your Own WFM](#bring-your-own-wfm) subsection below. Skip the sandbox WFM steps.

### Install the Sandbox WFM (Symphony)

To use the sandbox WFM, follow the **Installation** section of the [Workload Fleet Manager (WFM) guide](./wfm-setup-guide.md). That guide covers prerequisites, SVID placement, WFM Client authorization, and WFM startup. When it is complete, return to this guide to continue with the WFM Client. 

### Bring Your Own WFM

If you are a WFM vendor and want to test your WFM with the sandbox, your WFM must:

1. **Consume the MIS artifacts** from the [MIS section](#step-3-margo-identity-service-mis):
   - **Discovery URL** (optional), or **Trust Bundle URI** (optional).
   - **Initial trust anchors**: the HTTPS root CA, or the SPKI trust pins if MIS is reached by IP address.
   - **A valid SVID identity**: a certificate and private key in PEM format.
   - **A valid static trust bundle**: a JWK Set Trust Bundle is required. Acts as a static operator fallback even when MIS HTTPS Endpoints are not reachable. 
2. **Expose the Margo Management Interface.** WFM Clients use this interface to communicate with WFM.

Your WFM replaces the sandbox WFM. Use the sandbox MIS for the artifacts. Confirm that WFM Clients can reach your WFM's Margo Management Interface at the address configured in `device-agent.env`.


## Step 5: WFM Client

The WFM Client runs on the Workload Target VMs and connects to WFM. You can use the sandbox WFM Client, or bring your own.

### Choose Your WFM Client

The WFM Client is required on each Workload Target VM. Choose one of the following options:

- **Use the sandbox WFM Client:** Follow the [Install the Sandbox WFM Client](#install-the-sandbox-wfm-client) subsection below.
- **Bring your own WFM Client:** Follow the [Bring Your Own WFM Client](#bring-your-own-wfm-client) subsection below. Skip the sandbox WFM Client steps.

### Install the Sandbox WFM Client

To use the sandbox WFM Client, follow the **Installation** section of the [WFM Client guide](./device-agent-setup-guide.md). That guide covers the security file copy, runtime prerequisites for K3s (Workload Target VM 1) and Docker (Workload Target VM 2), WFM authorization, and WFM Client startup. When it is complete, return to this guide to continue with Operation.
 

### Bring Your Own WFM Client

If you are a WFM Client or Workload Target vendor and want to test your Workload Target with the sandbox, your WFM Client must:

1. **Consume the MIS artifacts** from the [MIS section](#step-3-margo-identity-service-mis):
   - **Discovery URL** (optional), or **Trust Bundle URI** (optional).
   - **Initial trust anchors**: the HTTPS root CA, or the SPKI trust pins if MIS is reached by IP address.
   - **A valid SVID identity**: a certificate and private key in PEM format.
   - **A valid static trust bundle**: a JWK Set Trust Bundle is required. It acts as a static operator fallback even when MIS HTTPS endpoints are not reachable.
2. **Consume the Margo Management Interface** exposed by WFM. Configure the WFM endpoint in the WFM Client's environment settings.

Your WFM Client replaces the sandbox WFM Client. Use the sandbox WFM as the management endpoint.

## Operation

After installation, see the [Operations Guide](../operations-guide.md) for:

- EasyCLI commands to deploy and manage workloads
- Monitoring dashboards
- Sample applications

For renewing, reissuing, or revoking SVIDs, see the [Identity Lifecycle](./identity-lifecycle.md) guide.

## Cleanup

Run the cleanup steps in reverse order: WFM Client, then WFM, then MIS. Complete each step on the VM listed before you move to the next one.

1. **Clean up the WFM Client** on each Workload Target VM. Follow the same steps for both the Compose-capable Workload Target and the Helm-capable device:
   1. On the Workload Target VM, follow the [WFM Client Cleanup](./device-agent-setup-guide.md#section-2-cleanup) section of the [WFM Client guide](./device-agent-setup-guide.md).
   2. Optional: remove the Workload Target identity and trust material as described in [Remove the Workload Target Identity and Trust Material](./device-agent-setup-guide.md#22-remove-the-device-identity-and-trust-material-manual-optional).

   > **End of step 1.** The WFM Client is removed from all Workload Target VMs.

2. **Clean up WFM** on the main VM:
   1. Follow the [WFM Cleanup](./wfm-setup-guide.md#section-3-cleanup) section of the [WFM guide](./wfm-setup-guide.md). Run the steps in order: stop Symphony, uninstall the observability stack, then uninstall the WFM prerequisites.

   > **End of step 2.** WFM is removed from the main VM.

3. **Clean up MIS** on the main VM:
   1. Follow the [MIS Cleanup](./mis-setup-guide.md#section-3-cleanup) section of the [MIS guide](./mis-setup-guide.md). Run the steps in order: uninstall MIS, then uninstall the MIS prerequisites.

   > **End of step 3.** MIS is removed from the main VM.

> **End of Cleanup.** The sandbox is removed from all three VMs.
## Troubleshooting

### `429 Too Many Requests` When Pulling Images

```
ERROR: 429 Too Many Requests
toomanyrequests: You have reached your unauthenticated pull rate limit.
```

Docker limits the number of anonymous image pulls per day. Log in with your Docker Hub account, then retry the step:

```bash
docker login -u <your-dockerhub-account-name>
```

Enter your password when prompted.

### Hostname Does Not Resolve

Check the entries in `/etc/hosts` on the VM that reports the error. Confirm that each hostname points to the correct VM IP address. If you changed `MIS_TRUSTDOMAIN`, `EXPOSED_SYMPHONY_HOST`, or `EXPOSED_HARBOR_HOST`, update the matching `/etc/hosts` entry.

## Reference Guides

- [Environment Variables Setup](../env-setup.md): variable reference for all VMs.
- [SVID Generation Methods](./svid-generation.md): installed mode (SPIFFE ID flow) and enrolled mode (CSR flow).
- [Identity Lifecycle](../identity-lifecycle.md): renewal, reissuance, revocation, and Root CA replacement.
- [Operations Guide](../operations-guide.md): EasyCLI, monitoring dashboards, and sample applications.

## Starting Fresh

To remove the sandbox and start over, run the [Cleanup](#cleanup) steps, then start again from [Step 1](#step-1-get-the-setup-files).

> **Security note:** If you are cleaning up because of a security event or identity compromise, review the [Identity Lifecycle](../identity-lifecycle.md) guide first. Trust Bundle revocation and identity reissuance may be required.