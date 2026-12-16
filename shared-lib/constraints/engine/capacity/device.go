package capacity

import (
	"github.com/margo/sandbox/shared-lib/constraints/common"
	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

// Compile-time interface satisfaction checks.
var (
	_ common.CapacityEligibilityCheckerIface = (*deviceCapabilities)(nil)
	_ handler                                = (*cpuHandler)(nil)
	_ handler                                = (*cacheHandler)(nil)
	_ handler                                = (*memoryHandler)(nil)
	_ handler                                = (*storageHandler)(nil)
)

const (
	// isolatedCpuEpsilon prevents false rejections caused by IEEE-754 float32 rounding imprecision.
	isolatedCpuEpsilon  float32 = 0.0001
	cpuTypeShared               = string(clModels.DeviceCapabilitiesManifestPropertiesCpusTypeShared)
	cpuTypeIsolated             = string(clModels.DeviceCapabilitiesManifestPropertiesCpusTypeIsolated)
	cacheAllocExclusive         = string(clModels.DeploymentCacheRequirementAllocationExclusive)
	cacheAllocShared            = string(clModels.DeploymentCacheRequirementAllocationShared)
)

type handler interface {
	failureReason() string
	checkEligibility(
		req, allocated *clModels.CapacityRequirements,
	) (bool, string, error)
}

// New creates a new CapacityEligibilityCheckerIface backed by
// the provided DeviceCapabilitiesManifest.
func New(manifest clModels.DeviceCapabilitiesManifest) (common.CapacityEligibilityCheckerIface, error) {
	cpu, err := newCpuHandler(manifest)
	if err != nil {
		return nil, err
	}

	cache, err := newCacheHandler(manifest)
	if err != nil {
		return nil, err
	}

	mem, err := newMemoryHandler(manifest)
	if err != nil {
		return nil, err
	}

	storage, err := newStorageHandler(manifest)
	if err != nil {
		return nil, err
	}

	return &deviceCapabilities{
		handlers: []handler{cpu, cache, mem, storage},
	}, nil
}

// deviceCapabilities coordinates hardware capacity eligibility checks
// across its registered resource handlers.
type deviceCapabilities struct {
	handlers []handler
}

// CheckEligibility validates that a device meets all capacity requirements
// defined in checks (CPU, cache, memory, storage). Returns true if all checks pass,
// along with a human-readable reason string if any check fails.
func (dc *deviceCapabilities) CheckEligibility(
	checks *clModels.CapacityRequirements,
) (bool, string, error) {
	return dc.checkEligibility(checks, nil, false)
}

// CheckEligibilityWithAllocations validates that a device meets all capacity requirements
// defined in checks, accounting for resources already claimed by active deployments.
// Returns detailed failure reasons for CPU and cache mismatches.
func (dc *deviceCapabilities) CheckEligibilityWithAllocations(
	checks, allocated *clModels.CapacityRequirements,
) (bool, string, error) {
	return dc.checkEligibility(checks, allocated, true)
}

func (dc *deviceCapabilities) checkEligibility(
	checks, allocated *clModels.CapacityRequirements,
	detailed bool,
) (bool, string, error) {
	// No requirements to check — device always qualifies.
	if checks == nil {
		return true, "", nil
	}

	for _, h := range dc.handlers {
		ok, reason, err := h.checkEligibility(checks, allocated)
		if err != nil {
			return false, "", err
		}
		if !ok {
			if detailed && reason != "" {
				return false, reason, nil
			}
			return false, h.failureReason(), nil
		}
	}

	return true, "", nil
}
