##### [Back To Main](../README.md) | [← Setup Guide](./setup-guides/setup-guide.md)

# Operations Guide

This guide covers day-to-day operations of the Margo sandbox environment once setup is complete. It assumes you have successfully completed all steps in the [Setup Guide](./setup-guides/setup-guide.md).

---

### Use the EasyCLI

On the WFM VM:

1. **Navigate to the scripts folder**
   ```bash
   cd $HOME/workspace/sandbox/scripts
   ```

2. **Run the Easy CLI script**
   ```bash
    sudo -E bash wfm-cli.sh
   ```

3. **Interactive Menu Interface**

   ```
   🎛️  WFM CLI Interactive Interface
   =================================
   Choose an option:
   1) 📦 List Application Package
   2) 🖥️ List Workload Targets
   3) 🚀 List Deployment
   4) 📋 List All
   5) 📤 Upload Application Package
   6) 🗑️ Delete Application Package
   7) 🚀 Deploy Instance
   8) 🗑️ Delete Instance
   9) 🚪 Exit

   Enter choice [1-9]:
   ```

#### Menu Options Reference

| Option | Function | What It Shows | When to Use |
|--------|----------|---------------|-------------|
| **1** | List app-pkg | All available application packages | Check what apps are available to deploy |
| **2** | List Workload Targets | All connected workloadTargets | Verify workloadTargets are connected and onboarded |
| **3** | List Deployment | All active deployments | See what's currently deployed on workloadTarget |
| **4** | List All | Packages + WorkloadTargets + Deployments | Get complete system overview |
| **5** | Upload App-Package | Upload menu (Custom OTEL/Nextcloud) | Add new applications to WFM |
| **6** | Delete App-Package | Prompts for package ID to delete | Remove unused packages |
| **7** | Deploy Instance | Prompts for package and workloadTargets | Deploy app to a workladTarget |
| **8** | Delete Instance | Prompts for deployment ID to delete | Remove deployment from workloadTarget |
| **9** | Exit | Closes the CLI | Exit the interface |

#### Sandbox WFM User Guide

**Option 1: List App Packages**

Select this option to display the app packages that were uploaded to the sandbox WFM. These are ready to deploy to an onboarded edge node.

> Note: Below is a example snippet showing the expected output of the selection. You will need to use option 5 (see below) to load the app packages first.
```
Enter choice [1-9]: 1
📦 Listing all app packages from WFM...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| ID                                   | NAME                 | VERSION | OPERATION | STATE     | SOURCE TYPE | SOURCE                              | CREATED          | UPDATED          |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| ff243803-dc91-4fa8-8c56-52ab2417a519 | custom-otel-helm-... | latest  | ONBOARD   | ONBOARDED | OCI_REPO    | {"authentication":{"password":"Harb | 2026-10-28 07:28 | 2026-10-28 07:28 |
|                                      |                      |         |           |           |             | or12345","type":"basic","username": |                  |                  |
|                                      |                      |         |           |           |             | "admin"},"registryUrl":"https://har |                  |                  |
|                                      |                      |         |           |           |             | bor.machine:8443","repository":"lib |                  |                  |
|                                      |                      |         |           |           |             | rary/custom-otel-helm-app-package", |                  |                  |
|                                      |                      |         |           |           |             | "tag":"latest"}                     |                  |                  |
| 84da2cf9-77f7-4872-b73a-1ccd35d2f55f | nextcloud-compose... | latest  | ONBOARD   | ONBOARDED | OCI_REPO    | {"authentication":{"password":"Harb | 2026-10-28 07:28 | 2026-10-28 07:28 |
|                                      |                      |         |           |           |             | or12345","type":"basic","username": |                  |                  |
|                                      |                      |         |           |           |             | "admin"},"registryUrl":"https://har |                  |                  |
|                                      |                      |         |           |           |             | bor.machine:8443","repository":"lib |                  |                  |
|                                      |                      |         |           |           |             | rary/nextcloud-compose-app-package" |                  |                  |
|                                      |                      |         |           |           |             | ,"tag":"latest"}                    |                  |                  |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
|                                      |                      |         |           |           |             |                                     | PAGE 1/1         | TOTAL: 1         |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+

Press Enter to continue...
```

**Option 2: List Workload Targets**

Select this option to display the workloadTargets that have onboarded to the sandbox WFM.

> Note: Below is an example snippet showing the expected output of the selection. WorkloadTargetId displayed here are the workload target IDs (`workloadTargetId`) defined in `profiles.json` for each workloadTarget.
```
Enter choice [1-9]: 2
🖥️  Listing all WorkloadTargets from WFM...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+
| WORKLOAD TARGET ID           | CLIENT SPIFFEID   | CHARACTERISTICS              | DEPLOYMENT TYPE              | STATE     | CREATEDAT        |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+
| northstarida.xtapro.k8s.edge | .../docker-client | [{margo.org/resource/cpu map | margo.org/deployment/compose | ONBOARDED | 2026-12-08 04:30 |
|                              |                   | [cpus:[map[architecture:amd6 |                              |           |                  |
|                              |                   | 4 cores:24]]]} {margo.org/re |                              |           |                  |
|                              |                   | source/memory map[available: |                              |           |                  |
|                              |                   | 10]} {margo.org/resource/sto |                              |           |                  |
|                              |                   | rage map[available:1862]} {m |                              |           |                  |
|                              |                   | argo.org/peripherals map[per |                              |           |                  |
|                              |                   | ipherals:[map[manufacturer:N |                              |           |                  |
|                              |                   | VIDIA type:gpu]]]} {margo.or |                              |           |                  |
|                              |                   | g/interfaces map[interfaces: |                              |           |                  |
|                              |                   | [map[type:ethernet] map[type |                              |           |                  |
|                              |                   | :bluetooth]]]} {margo.org/de |                              |           |                  |
|                              |                   | ployment/compose map[]}]     |                              |           |                  |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+
|                              |                   |                              |                              | PAGE 1/1  | TOTAL: 1         |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+

Press Enter to continue...

```

**Option 3: List Deployments**

Select this option to display the current app deployments configured in the sandbox WFM.

> Note: Below is a example snippet showing the expected output of the selection.
```

Enter choice [1-9]: 3
🚀 Listing all deployments from WFM...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| DEPLOYMENT ID                        | NAME       | PKG        | WORKLOAD TARGET ID           | OP     | RUNNINGSTATE | UPDATED          |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| 9e592988-c34e-4372-a421-a63facd6e5d6 | nextclo... | 38a8d5d... | northstarida.xtapro.k8s.edge | DEPLOY | INSTALLED    | 2026-12-08 04:34 |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
|                                      |            |            |                              |        |              | TOTAL: 1         |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+

Press Enter to continue...


```

**Option 4: List All Resources**

Select this option to display the combined view of packages, workloadTargets, and deployments (see individual examples above for format).

**Option 5: Upload App-Package**

Select this option to upload an application package from the pre-configured harbor OCI registry to WFM for deployment. Also user can upload new application packges to local harbor OCI registry which can be discovered here and listed as an option to upload to WFM. Refer [upload instructions.](./upload-package.md)

> Note: Below is a example snippet showing the expected output of the selection.

```
Enter choice [1-9]: 5
📦 Upload App Package
====================
🔍 Discovering app packages from Harbor OCI Registry...
Select one of the packages:
1) nginx-helm-app-package
2) wordpress-compose-app-package
3) custom-otel-helm-app-package
4) nextcloud-compose-app-package
5) Exit


Enter choice [1-6]: 3
📤 Uploading custom-otel-helm-app-package to WFM...

✅ Custom OTEL Helm App uploaded successfully!

Press Enter to continue...
```

**Option 6: Delete App-Package**

Select this option to delete previously uploaded application packages from the sandbox WFM.

> Note: Below is a example snippet showing the expected output of the selection.
> Note: the id of the application package needs to be copied from the output shown below 'current packages'.
```
Enter choice [1-9]: 6
🗑️  Delete App Package
====================
📦 Current packages:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| ID                                   | NAME                 | VERSION | OPERATION | STATE     | SOURCE TYPE | SOURCE                              | CREATED          | UPDATED          |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| ff243803-dc91-4fa8-8c56-52ab2417a519 | custom-otel-helm-... | latest  | ONBOARD   | ONBOARDED | OCI_REPO    | {"authentication":{"password":"Harb | 2026-10-28 07:28 | 2026-10-28 07:28 |
|                                      |                      |         |           |           |             | or12345","type":"basic","username": |                  |                  |
|                                      |                      |         |           |           |             | "admin"},"registryUrl":"https://har |                  |                  |
|                                      |                      |         |           |           |             | bor.machine:8443","repository":"lib |                  |                  |
|                                      |                      |         |           |           |             | rary/custom-otel-helm-app-package", |                  |                  |
|                                      |                      |         |           |           |             | "tag":"latest"}                     |                  |                  |
| 84da2cf9-77f7-4872-b73a-1ccd35d2f55f | nextcloud-compose... | latest  | ONBOARD   | ONBOARDED | OCI_REPO    | {"authentication":{"password":"Harb | 2026-10-28 07:28 | 2026-10-28 07:28 |
|                                      |                      |         |           |           |             | or12345","type":"basic","username": |                  |                  |
|                                      |                      |         |           |           |             | "admin"},"registryUrl":"https://har |                  |                  |
|                                      |                      |         |           |           |             | bor.machine:8443","repository":"lib |                  |                  |
|                                      |                      |         |           |           |             | rary/nextcloud-compose-app-package" |                  |                  |
|                                      |                      |         |           |           |             | ,"tag":"latest"}                    |                  |                  |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
|                                      |                      |         |           |           |             |                                     | PAGE 1/1         | TOTAL: 1         |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+

Enter the package name/ID to delete: 84da2cf9-77f7-4872-b73a-1ccd35d2f55f
Are you sure you want to delete app-pkg '84da2cf9-77f7-4872-b73a-1ccd35d2f55f'? (y/N): y
🗑️  Deleting package '84da2cf9-77f7-4872-b73a-1ccd35d2f55f'...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
appPkgIdto be deleted 84da2cf9-77f7-4872-b73a-1ccd35d2f55f
app Pkg deletion request has been accepted!

Application Pkg 84da2cf9-77f7-4872-b73a-1ccd35d2f55f deleted successfully

✅ Package '84da2cf9-77f7-4872-b73a-1ccd35d2f55f' deleted successfully!

Press Enter to continue...
```

**Option 7: Deploy Instance**

Select this option to deploy an instance of an uploaded application package within the sandbox WFM.

Configuration Notes:
- Below is a example snippet showing the expected output of the selection.
- The id of the application package needs to be copied from the output shown below 'Available packages'.
- The id of the workloadTarget needs to be copied from the output shown below 'Available workload targets'.
- While selecting workloadTarget, `ELIGIBLE` indicates whether a particular workload target is eligible to run the application or not, based on [Workload Eligibility Checks against a particular application](https://docs.margo.org/specification/applications/application-description#placementconstraints-attributes) 

```
Enter choice [1-9]: 7
🚀 Deploy Instance
==================
📦 Available packages:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| ID                                   | NAME                 | VERSION | OPERATION | STATE     | SOURCE TYPE | SOURCE                              | CREATED          | UPDATED          |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
| 38a8d5d6-1768-4adb-a875-ad7f361331b1 | nextcloud-compose... | latest  | ONBOARD   | ONBOARDED | OCI_REPO    | {"authentication":{"password":"Harb | 2026-12-08 04:31 | 2026-12-08 04:31 |
|                                      |                      |         |           |           |             | or12345","type":"basic","username": |                  |                  |
|                                      |                      |         |           |           |             | "admin"},"registryUrl":"https://har |                  |                  |
|                                      |                      |         |           |           |             | bor.machine:8443","repository":"lib |                  |                  |
|                                      |                      |         |           |           |             | rary/nextcloud-compose-app-package" |                  |                  |
|                                      |                      |         |           |           |             | ,"tag":"latest"}                    |                  |                  |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+
|                                      |                      |         |           |           |             |                                     | PAGE 1/1         | TOTAL: 1         |
+--------------------------------------+----------------------+---------+-----------+-----------+-------------+-------------------------------------+------------------+------------------+

Enter the package name/ID to deploy: 38a8d5d6-1768-4adb-a875-ad7f361331b1

🖥️  Available workload targets:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+----------+
| WORKLOAD TARGET ID           | CLIENT SPIFFEID   | CHARACTERISTICS              | DEPLOYMENT TYPE              | STATE     | CREATEDAT        | ELIGIBLE |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+----------+
| northstarida.xtapro.k8s.edge | .../docker-client | [{margo.org/resource/cpu map | margo.org/deployment/compose | ONBOARDED | 2026-12-08 04:30 | true     |
|                              |                   | [cpus:[map[architecture:amd6 |                              |           |                  |          |
|                              |                   | 4 cores:24]]]} {margo.org/re |                              |           |                  |          |
|                              |                   | source/memory map[available: |                              |           |                  |          |
|                              |                   | 10]} {margo.org/resource/sto |                              |           |                  |          |
|                              |                   | rage map[available:1862]} {m |                              |           |                  |          |
|                              |                   | argo.org/peripherals map[per |                              |           |                  |          |
|                              |                   | ipherals:[map[manufacturer:N |                              |           |                  |          |
|                              |                   | VIDIA type:gpu]]]} {margo.or |                              |           |                  |          |
|                              |                   | g/interfaces map[interfaces: |                              |           |                  |          |
|                              |                   | [map[type:ethernet] map[type |                              |           |                  |          |
|                              |                   | :bluetooth]]]} {margo.org/de |                              |           |                  |          |
|                              |                   | ployment/compose map[]}]     |                              |           |                  |          |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+----------+
|                              |                   |                              |                              | PAGE 1/1  | TOTAL: 1         |          |
+------------------------------+-------------------+------------------------------+------------------------------+-----------+------------------+----------+

Enter the WorkloadTarget ID for deployment: northstarida.xtapro.k8s.edge

🚀 Deploying '38a8d5d6-1768-4adb-a875-ad7f361331b1' to workloadTarget 'northstarida.xtapro.k8s.edge'...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
deploymentId 9e592988-c34e-4372-a421-a63facd6e5d6 deploymentName nextcloud-stack-instance

Application configuration applied successfully

✅ Instance deployment request sent successfully!

📋 Updated deployments:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| DEPLOYMENT ID                        | NAME       | PKG        |  WORKLOAD TARGET ID          | OP     | RUNNINGSTATE | UPDATED          |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| 9e592988-c34e-4372-a421-a63facd6e5d6 | nextclo... | 38a8d5d... | northstarida.xtapro.k8s.edge | DEPLOY | PENDING      | 2026-12-08 04:34 |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
|                                      |            |            |                              |        |              | TOTAL: 1         |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+

Press Enter to continue...
```

**Option 8: Delete Instance**

Select this option to delete an application instance within the sandbox WFM.

Configuration Notes:
- Below is a example snippet showing the expected output of the selection.
- The id of the application instance needs to be copied from the output shown below 'Current deployments'.

```

Enter choice [1-9]: 8
🗑️  Delete Instance
==================
🚀 Current deployments:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| ID                                   | NAME       | PKG        | WORKLOAD TARGET ID           | OP     | RUNNINGSTATE | UPDATED          |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| 35809d9f-e1ec-4c77-bbb3-11c4a3fed626 | nextclo... | 7a5ff4d... | northstarida.xtapro.k8s.edge | DEPLOY | INSTALLED    | 2026-11-26 06:36 |
| 6aecd13b-98a8-499a-b12d-451f56f0bb37 | nextclo... | 7a5ff4d... | northstarida.xtapro.k8s.edge | DEPLOY | FAILED       | 2026-11-26 06:37 |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
|                                      |            |            |                              |        |              | TOTAL: 2         |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+

Enter the deployment/instance ID to delete: 6aecd13b-98a8-499a-b12d-451f56f0bb37
Are you sure you want to delete instance '6aecd13b-98a8-499a-b12d-451f56f0bb37'? (y/N): y
🗑️  Deleting instance '6aecd13b-98a8-499a-b12d-451f56f0bb37'...
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
deploymentId to be deleted 6aecd13b-98a8-499a-b12d-451f56f0bb37
application deployment deletion request has been accepted!

Application Deployment 6aecd13b-98a8-499a-b12d-451f56f0bb37 deleted successfully

✅ Instance '6aecd13b-98a8-499a-b12d-451f56f0bb37' deleted successfully!

📋 Updated deployments:
┌─────────────────────────────────────────┐
│              Server Config              │
├─────────────────────────────────────────┤
│ Host:      symphony.machine             │
│ Port:      8082                         │
│ Basepath:  v1alpha2/margo/nbi/v1        │
└─────────────────────────────────────────┘
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| ID                                   | NAME       | PKG        | WORKLOAD TARGET ID           | OP     | RUNNINGSTATE | UPDATED          |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
| 35809d9f-e1ec-4c77-bbb3-11c4a3fed626 | nextclo... | 7a5ff4d... | northstarida.xtapro.k8s.edge | DEPLOY | INSTALLED    | 2026-11-26 06:36 |
| 6aecd13b-98a8-499a-b12d-451f56f0bb37 | nextclo... | 7a5ff4d... | northstarida.xtapro.k8s.edge | DEPLOY | REMOVING     | 2026-11-26 06:38 |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+
|                                      |            |            |                              |        |              | TOTAL: 2         |
+--------------------------------------+------------+------------+------------------------------+--------+--------------+------------------+

Press Enter to continue...

```

### View Monitoring

To view the monitoring dashboards, you need your WFM VM's IP address.

1. **Find your WFM VM's IP address**
   ```bash
   hostname -I
   ```
   Write down the first IP address shown (for example: 192.168.1.100).

2. **Open your web browser and visit:**

   Replace `[WFM-VM-IP]` with your actual IP address from step 1.

   - **Grafana** (Charts and Graphs): `http://[WFM-VM-IP]:32000`
     - Username: `admin`
     - Password: `admin`

   - **Jaeger** (Performance Tracking): `http://[WFM-VM-IP]:32500`

   - **Prometheus** (Metrics): `http://[WFM-VM-IP]:30900`

   **Example:** If your WFM VM IP is 192.168.1.100, you would visit:
   - Grafana: `http://192.168.1.100:32000`
   - Jaeger: `http://192.168.1.100:32500`
   - Prometheus: `http://192.168.1.100:30900`

3. **Set up Data Sources in Grafana:**

   After logging into Grafana, configure Loki and Prometheus to view logs and metrics.

   **Step-by-Step Configuration:**

   | Step | Action | Details |
   |------|--------|---------|
   | 1 | Click on **Open Menu**(top left) | Navigate to **Connections** → **Data sources** |
   | 2 | Click **Add data source** | Search for the data source type |
   | 3 | Configure Prometheus | See Prometheus configuration table below |
   | 4 | Configure Loki | See Loki configuration table below |

   **Prometheus Data Source Configuration:**

   | Field | Value | Notes |
   |-------|-------|-------|
   | **Name** | `Prometheus` | Default name |
   | **URL** | `http://[WFM-VM-IP]:30900` | Replace `[WFM-VM-IP]` with your WFM IP<br>Example: `http://192.168.1.100:30900` |
   | **Save & Test** | Scroll at bottom and Click button | Should show "Successfully queried the Prometheus API" |

   **Loki Data Source Configuration:**

   | Field | Value | Notes |
   |-------|-------|-------|
   | **Name** | `Loki` | Default name |
   | **URL** | `http://[WFM-VM-IP]:32100` | Replace `[WFM-VM-IP]` with your WFM IP<br>Example: `http://192.168.1.100:32100` |
   | **Save & Test** | Scroll at bottom and Click button | Should show "Data source successfully connected." |

   **View Logs and Metrics:**

   | What to View | Steps |
   |--------------|-------|
   | **Metrics (Prometheus)** | 1. Click **Open Menu**(top left)  → **Explore**<br>2. Select **Prometheus** from data source dropdown<br>3. Enter a query (e.g., `up` to see all targets, select from metric dropdown, if you have installed pre-built  custom-otel-helm-app-package select **orders_processed_total** from metric dropdown)<br>4. Click **Run query**(top right)|
   | **Logs (Loki)** | 1. Click **Open Menu**(top left) → **Explore**<br>2. Select **Loki** from data source dropdown<br>3. On **Label filters** select a label (e.g., `job`)<br>4. Select a label value(e.g., dockerlogs or  `default/custom-otel-helm` if otel-app installed)<br>5. Click **Run query**(top right)


   Detailed documentation for  [Observability verification](../scripts/observability/README.md)
---

## Pre-loaded Sample Applications

| Application | Type | WorkloadTarget | Description |
|-------------|------|---------------|-------------|
| **Custom OTEL** | Helm chart | K3s (Helm-capable) workloadTarget | Monitoring app demonstrating telemetry capabilities |
| **Nextcloud** | Docker Compose | Docker (Compose-capable) workloadTarget | File sharing and collaboration platform |

These applications are pre-loaded in Harbor and ready to upload to WFM and deploy to your workloadTargets VMs for testing.