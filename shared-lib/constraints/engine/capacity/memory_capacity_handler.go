package capacity

import (
	"fmt"
	"slices"

	"github.com/margo/sandbox/shared-lib/quantity"
	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

const memoryFailureReason = "mem requirement not fulfilled"

// deviceMemoryCapacity holds the normalized memory capabilities parsed once from a
// device manifest (available capacity and supported bandwidth allocation modes).
type deviceMemoryCapacity struct {
	size                     *quantity.Quantity
	bandwidthAllocationTypes []clModels.DeviceCapabilitiesManifestPropertiesMemoryBandwidthAllocationTypes
}

// memoryRequirement holds a single workload's parsed memory requirement (requested
// size and optional required bandwidth allocation mode) evaluated against deviceMemory.
type memoryRequirement struct {
	size                  *quantity.Quantity
	requiredBandwidthType clModels.DeviceCapabilitiesManifestPropertiesMemoryBandwidthAllocationTypes
}

type memoryHandler struct {
	deviceMemorycapacity deviceMemoryCapacity
}

func newMemoryHandler(manifest clModels.DeviceCapabilitiesManifest) (memoryHandler, error) {
	dev, err := parseDeviceMemory(manifest)
	if err != nil {
		return memoryHandler{}, err
	}
	return memoryHandler{deviceMemorycapacity: dev}, nil
}

func parseDeviceMemory(manifest clModels.DeviceCapabilitiesManifest) (deviceMemoryCapacity, error) {
	if manifest.Properties.Memory == nil {
		return deviceMemoryCapacity{}, nil
	}

	var dev deviceMemoryCapacity
	if manifest.Properties.Memory.Size != "" {
		q, err := quantity.Parse(manifest.Properties.Memory.Size)
		if err != nil {
			return deviceMemoryCapacity{}, fmt.Errorf("invalid device memory size %q: %w", manifest.Properties.Memory.Size, err)
		}
		dev.size = &q
	}

	if manifest.Properties.Memory.BandwidthAllocationTypes != nil {
		dev.bandwidthAllocationTypes = slices.Clone(*manifest.Properties.Memory.BandwidthAllocationTypes)
	}

	return dev, nil
}

func parseMemoryDemand(req *clModels.CapacityRequirements) (memoryRequirement, error) {
	if req == nil || req.Memory == nil {
		return memoryRequirement{}, nil
	}

	var demand memoryRequirement
	if req.Memory.Size != "" {
		q, err := quantity.Parse(req.Memory.Size)
		if err != nil {
			return memoryRequirement{}, fmt.Errorf("failed to check memory requirements: %w", err)
		}
		demand.size = &q
	}

	if bw := req.Memory.BandwidthAllocation; bw != nil {
		switch bw.Unit {
		case clModels.Percent:
			if bw.Value <= 0 || bw.Value > 100 {
				return memoryRequirement{}, fmt.Errorf("invalid memory bandwidth allocation percent value %d (must be in range 1..100)", bw.Value)
			}
			demand.requiredBandwidthType = clModels.PercentThrottling
		case clModels.MBps:
			if bw.Value <= 0 {
				return memoryRequirement{}, fmt.Errorf("invalid memory bandwidth allocation MBps value %d (must be > 0)", bw.Value)
			}
			demand.requiredBandwidthType = clModels.RateLimiting
		default:
			return memoryRequirement{}, fmt.Errorf("unsupported memory bandwidth allocation unit %q (expected percent or MBps)", bw.Unit)
		}
	}

	return demand, nil
}

func (memoryHandler) failureReason() string {
	return memoryFailureReason
}

func (h memoryHandler) checkEligibility(
	req, _ *clModels.CapacityRequirements,
) (bool, string, error) {
	if req == nil || req.Memory == nil {
		return true, "", nil
	}

	demand, err := parseMemoryDemand(req)
	if err != nil {
		return false, "", err
	}

	ok, reason := h.fits(demand)
	return ok, reason, nil
}

func (h memoryHandler) fits(demand memoryRequirement) (bool, string) {
	if demand.size != nil {
		if h.deviceMemorycapacity.size == nil {
			return false, "deployment requests memory but device has no memory capability"
		}
		if !h.deviceMemorycapacity.size.AtLeast(*demand.size) {
			return false, fmt.Sprintf(
				"memory requested %d bytes exceeds available memory %d bytes",
				demand.size.Bytes(), h.deviceMemorycapacity.size.Bytes(),
			)
		}
	}

	if demand.requiredBandwidthType != "" {
		if !slices.Contains(h.deviceMemorycapacity.bandwidthAllocationTypes, demand.requiredBandwidthType) {
			return false, fmt.Sprintf("device does not support %q memory bandwidth allocation", demand.requiredBandwidthType)
		}
	}

	return true, ""
}
