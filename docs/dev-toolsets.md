##### [Back To Main](../README.md)
## 🛠 Development Toolsets used in Sandbox

Development toolsets used and their purposes:

---
### ⚙️ Core Development Tools

#### Go (Golang)
- **Version**: 1.25.10
- **Installed by**: `wfm.sh`, `mis.sh` (`install_go`)
- **Uses**:
  - Building Symphony API server
  - Building Maestro CLI tool
  - Building Workload Fleet Management Client applications
  - Go module management and dependencies

#### Docker & Docker Compose
- **Version**: Docker Compose V2 [`DOCKER_VERSION` 29.1.2, `DOCKER_COMPOSE_VERSION` 5.0.0]
- **Installed by**: `wfm.sh`, `mis.sh`, `device-agent.sh` (`install_docker_and_compose`)
- **Uses**:
  - Container orchestration for services
  - Building and running Workload Fleet Management Client containers
  - Running Symphony API as containerized service
  - Running Margo Identity Service (MIS) via `docker-compose.yaml`
  - Managing multi-container applications (Harbor, Observability stack)
  - Running the observability stack as a systemd service (`observability.service`) on Docker devices

#### Rust
- **Uses**:
  - Building Rust components in Symphony API
  - Compiling providers in `/symphony/api/pkg/apis/v1alpha1/providers/target/rust`

#### Redis
- **Version**: 7.0.15
- **Installed by**: `wfm.sh` (`install_redis`)
- **Uses**:
  - In-memory data store for WFM services
  - Runs as the `redis-wfm-db-container` Docker container

---

### 🧭 Container Orchestration & Kubernetes

#### K3s (Lightweight Kubernetes)
- **Version**: v1.31.4+k3s1 (`K3S_VERSION`)
- **Installed by**: `wfm.sh` (`setup_k3s`), `device-agent.sh` (k3s device type only)
- **Uses**:
  - Running Workload Fleet Management Client pods with ServiceAccount authentication
  - Container orchestration for production workloads
  - RBAC and security management

#### Helm
- **Version**: 3.15.1
- **Installed by**: `wfm.sh` (always), `device-agent.sh` (k3s device type only)
- **Uses**:
  - Package management for Kubernetes applications
  - Deploying Workload Fleet Management Client and workload charts
  - Managing observability stack (Prometheus, Grafana, Jaeger, Loki)
  - Installing OTEL Collector and Promtail

#### kubectl
- **Uses**:
  - Kubernetes cluster management
  - Pod and service administration
  - ConfigMap and Secret management

---

### 📦 Container Registry & Repository Management

#### Harbor
- **Uses**:
  - Private container registry
  - Storing and managing Docker images and helm artefacts
  - Image security scanning and vulnerability management
  - Management of workload packages as per MARGO defined specification
  - Nextcloud, Nginx and Custom OTEL workload packages are uploaded to Harbor during environment setup. These [Margo Packages](../poc/tests/artefacts) are based on MARGO application description specification
  - API-based repository creation and management

#### ORAS (OCI Registry As Storage)
- **Installed by**: `wfm.sh` (`install_oras`)
- **Uses**:
  - Pushing and pulling OCI artefacts to and from Harbor
  - Uploading Nextcloud, Custom OTEL, and Nextcloud compose packages during WFM setup

---

### 📈 Observability & Monitoring Stack

#### Prometheus
- **Uses**:
  - Metrics collection and storage
  - Scraping OTEL Collector metrics
  - Time-series database for monitoring

#### Grafana
- **Uses**:
  - Metrics visualization and dashboards
  - Data source integration with Prometheus and Loki

#### Jaeger
- **Uses**:
  - Distributed tracing
  - OTLP (OpenTelemetry Protocol) support
  - Performance monitoring and debugging

#### Loki
- **Uses**:
  - Log aggregation and storage
  - Centralized logging solution
  - Receives logs via Promtail

#### OTEL Collector (OpenTelemetry)
- **Uses**:
  - Telemetry data collection (metrics, traces)
  - Data processing and forwarding
  - Integration with observability backends

#### Promtail
- **Uses**:
  - Log shipping agent
  - Pushing logs from Kubernetes pods to Loki

---

### 🔐 Security & Authentication

#### OpenSSL
- **Uses**:
  - Root CA certificate generation (MIS Minting and Normative Server)
  - Certificate generation for device and WFM identities

---

### 🧰 Build & Development Utilities

#### Git
- **Installed by**: `wfm.sh`, `device-agent.sh`
- **Uses**:
  - Source code version control
  - Repository cloning and branch management
  - Integration with GitHub private repositories

#### npm
- **Installed by**: Not installed by `wfm.sh`, `mis.sh`, or `device-agent.sh`
- **Uses**:
  - Building Symphony UI components (only if Symphony UI is built)
  - JavaScript dependency management

  **Note: Symphony UI is not used in the Sandbox setup. Application, deployment, and workload LCM operations are performed with `scripts/wfm-cli.sh`, referred to as EasyCLI. It is a wrapper over the Maestro CLI. npm is not required by the Sandbox setup scripts.**

#### curl & wget
- **Uses**:
  - HTTP requests and API testing
  - Downloading installation packages (including `yq`)
  - Service health checks

#### jq
- **Installed by**: `wfm.sh`, `mis.sh`
- **Uses**:
  - JSON parsing and manipulation
  - API response processing
  - Updating MIS configuration and trust bundle files

#### make
- **Installed by**: `mis.sh`
- **Uses**:
  - Building MIS components

#### yq
- **Version**: v4.54.3
- **Installed by**: `device-agent.sh` (`/usr/local/bin/yq`)
- **Uses**:
  - Editing YAML configuration files (for example, `config.yaml` trust pins and MIS URLs)

---

### 🖥 System Utilities

#### dos2unix
- **Uses**:
  - Converting line endings for cross-platform compatibility

#### build-essential, gcc, libc6-dev
- **Uses**:
  - Compilation toolchain for building native applications
  - C/C++ development dependencies
---

### 📦 Workload Packages

#### Nextcloud
- **Uses**:
  - File sharing and collaboration platform
  - Test application for deployment scenarios


---

### 📡 Custom OTEL Application
- **Uses**:
  - Custom telemetry application.
  - Test application for deploying a custom application with telemetry capabilities.
  - This is a sample online ordering application written in GO language which sends metrics and traces to OpenTelemetry collector. This application is defined as MARGO-specified application package and deployed as a workload on device along with the collector. The MARGO package and application source code is available at [Custom OTEL](../poc/tests/artefacts/custom-otel-helm-app)

  - Demonstration of observability integration
