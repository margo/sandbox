
# capacity — Device Eligibility Checker

Package `capacity` provides hardware-based eligibility checking for devices against deployment capacity requirements. It implements the `CapacityEligibilityCheckerIface` defined in `common/types.go`.

---

## Installation

```go
import (
    "github.com/margo/sandbox/shared-lib/constraints/engine/capacity"
    clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)
```

---

## Exported Functions

### `New`

```go
func New(i clModels.DeviceCapabilitiesManifest) common.CapacityEligibilityCheckerIface
```

Creates a new `CapacityEligibilityCheckerIface` backed by a `DeviceCapabilitiesManifest`. This is the primary entry point for the package.

**Example:**

```go
manifest := clModels.DeviceCapabilitiesManifest{
    ApiVersion: "v1",
    Kind:       "DeviceCapabilitiesManifest",
    Properties: struct {
        Cpus    *[]struct { ... } `json:"cpus,omitempty"`
        Memory  *string          `json:"memory,omitempty"`
        Storage *string          `json:"storage,omitempty"`
        // ...
    }{
        Memory:  strPtr("4Gi"),
        Storage: strPtr("100Gi"),
        Cpus: &[]struct {
            Architecture *clModels.DeviceCapabilitiesManifestPropertiesCpusArchitecture `json:"architecture,omitempty"`
            Cores        float32 `json:"cores"`
        }{
            {Cores: 4, Architecture: archPtr(clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureAmd64)},
        },
    },
}

checker := capacity.New(manifest)
```

---

## Interface Methods

All methods below are available on the value returned by `New`, via the `CapacityEligibilityCheckerIface` interface.

---

### `CheckEligibility`

```go
CheckEligibility(checks *clModels.CapacityRequirements) (bool, string, error)
```

Validates a device against all capacity requirements (CPU, memory, storage) in a single call. Returns:

| Return | Description |
|--------|-------------|
| `bool` | `true` if all requirements are met |
| `string` | Human-readable reason if a check fails (empty on success) |
| `error` | Non-nil if quantity parsing fails |

A `nil` `checks` argument always returns `(true, "", nil)`.

**Example:**

```go
cores := float32(2)
mem   := "2Gi"
arch  := clModels.DeploymentCpuRequirementArchitecturesAmd64

requirements := &clModels.CapacityRequirements{
    Cpu: &clModels.DeploymentCpuRequirement{
        Cores:         cores,
        Architectures: &[]clModels.DeploymentCpuRequirementArchitectures{arch},
    },
    Memory:  &mem,
    Storage: strPtr("50Gi"),
}

ok, reason, err := checker.CheckEligibility(requirements)
if err != nil {
    log.Fatal(err)
}
if !ok {
    fmt.Println("Device ineligible:", reason)
}
```

---

### `CheckEligibilityWithAllocations`

```go
CheckEligibilityWithAllocations(checks, allocated *clModels.CapacityRequirements) (bool, string, error)
```

Validates a device against all capacity requirements while accounting for resources already claimed by active deployments (isolated CPU cores and exclusive L3 cache). Returns detailed failure reasons for CPU and cache mismatches.

---

## Failure Reasons

| Scenario | `reason` string |
|----------|----------------|
| CPU cores not met | `"cpu requirement not fulfilled"` |
| Cache not met | `"cache requirement not fulfilled"` |
| Memory insufficient | `"mem requirement not fulfilled"` |
| Storage insufficient | `"storage requirement not fulfilled"` |

---

## Interface Reference

```go
// common.CapacityEligibilityCheckerIface
type CapacityEligibilityCheckerIface interface {
    CheckEligibility(checks *clModels.CapacityRequirements) (bool, string, error)
    CheckEligibilityWithAllocations(checks, allocated *clModels.CapacityRequirements) (bool, string, error)
}
```
