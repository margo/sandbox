package capacity

import (
	"fmt"
	"strings"

	"github.com/margo/sandbox/shared-lib/quantity"
	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

const (
	cacheFailureReason            = "cache requirement not fulfilled"
	cacheUnsupportedAllocTemplate = "device does not support %q cache allocation on l3"
)

// Needs two different structs because the cache requirements and cache definition of a device are
// different. This is due to the type of allocations they support.
type l3CacheCapacity struct {
	totalBytes            int64
	exclusiveCapableBytes int64
	sharedCapableBytes    int64
}

type l3CacheRequirement struct {
	exclusiveBytes int64
	sharedBytes    int64
	hasExclusive   bool
	hasShared      bool
}

type cacheHandler struct {
	deviceL3CacheCapacity l3CacheCapacity
}

func newCacheHandler(manifest clModels.DeviceCapabilitiesManifest) (cacheHandler, error) {
	deviceCaches, err := mapDeviceL3Cache(manifest)
	if err != nil {
		return cacheHandler{}, err
	}
	return cacheHandler{deviceL3CacheCapacity: deviceCaches}, nil
}

func (cacheHandler) failureReason() string {
	return cacheFailureReason
}

func (h cacheHandler) checkEligibility(req, allocated *clModels.CapacityRequirements) (bool, string, error) {
	if req == nil || req.Cache == nil || len(*req.Cache) == 0 {
		return true, "", nil
	}

	allocatedCaches, err := parseL3CacheRequirement(allocated)
	if err != nil {
		return false, "", fmt.Errorf("invalid allocated l3 cache: %w", err)
	}

	requiredCaches, err := parseL3CacheRequirement(req)
	if err != nil {
		return false, "", fmt.Errorf("invalid requested l3 cache: %w", err)
	}

	ok, reason := h.fits(requiredCaches, allocatedCaches)
	return ok, reason, nil
}

func (h cacheHandler) fits(required, allocated l3CacheRequirement) (bool, string) {
	dev := h.deviceL3CacheCapacity

	if dev.totalBytes == 0 {
		return false, "deployment requests cache but device has no l3 cache capability"
	}

	if required.hasShared && dev.sharedCapableBytes == 0 {
		return false, fmt.Sprintf(cacheUnsupportedAllocTemplate, cacheAllocShared)
	}
	if required.hasExclusive && dev.exclusiveCapableBytes == 0 {
		return false, fmt.Sprintf(cacheUnsupportedAllocTemplate, cacheAllocExclusive)
	}

	if required.hasExclusive {
		availExclusive := min(
			dev.exclusiveCapableBytes-allocated.exclusiveBytes,
			dev.totalBytes-allocated.exclusiveBytes-allocated.sharedBytes,
		)
		if required.exclusiveBytes > availExclusive {
			return false, fmt.Sprintf(
				"exclusive cache requested %d bytes exceeds available exclusive l3 cache %d bytes (total %d, already allocated %d)",
				required.exclusiveBytes, availExclusive, dev.exclusiveCapableBytes, allocated.exclusiveBytes,
			)
		}
	}

	if required.hasShared {
		// shared cache is not cumulative, we just need enough space available outside of exclusive
		availShared := min(dev.sharedCapableBytes, dev.totalBytes-allocated.exclusiveBytes-required.exclusiveBytes)
		if required.sharedBytes > availShared {
			return false, fmt.Sprintf(
				"shared cache requested %d bytes exceeds total available l3 cache %d bytes",
				required.sharedBytes, availShared,
			)
		}
	}

	return true, ""
}

func mapDeviceL3Cache(device clModels.DeviceCapabilitiesManifest) (l3CacheCapacity, error) {
	var l3 l3CacheCapacity
	if device.Properties.Cache == nil {
		return l3, nil
	}

	for _, cache := range *device.Properties.Cache {
		if cache.Level != clModels.DeviceCapabilitiesManifestPropertiesCacheLevelL3 {
			continue
		}
		q, err := quantity.Parse(cache.Size)
		if err != nil {
			return l3CacheCapacity{}, fmt.Errorf("invalid device l3 cache size %q: %w", cache.Size, err)
		}

		// Device cache entries with omitted AllocationTypes default to shared.
		hasShared := len(cache.AllocationTypes) == 0
		var hasExclusive bool
		for _, a := range cache.AllocationTypes {
			if strings.EqualFold(string(a), cacheAllocShared) {
				hasShared = true
			}
			if strings.EqualFold(string(a), cacheAllocExclusive) {
				hasExclusive = true
			}
		}

		sizeBytes := q.Bytes()
		if hasExclusive || hasShared {
			l3.totalBytes += sizeBytes
		}
		if hasExclusive {
			l3.exclusiveCapableBytes += sizeBytes
		}
		if hasShared {
			l3.sharedCapableBytes += sizeBytes
		}
	}

	return l3, nil
}

func parseL3CacheRequirement(capReq *clModels.CapacityRequirements) (l3CacheRequirement, error) {
	var demand l3CacheRequirement
	if capReq == nil || capReq.Cache == nil {
		return demand, nil
	}

	for _, cacheReq := range *capReq.Cache {
		if cacheReq.Level != clModels.DeploymentCacheRequirementLevelL3 {
			return l3CacheRequirement{}, fmt.Errorf("unsupported cache level %q (only L3 is supported)", cacheReq.Level)
		}

		if cacheReq.Size == nil || strings.TrimSpace(*cacheReq.Size) == "" {
			return l3CacheRequirement{}, fmt.Errorf("missing l3 cache size")
		}
		q, err := quantity.Parse(*cacheReq.Size)
		if err != nil {
			return l3CacheRequirement{}, fmt.Errorf("failed to check cache requirements: %w", err)
		}
		needed := q.Bytes()

		// Omitted cache allocation type defaults to shared.
		alloc := cacheAllocShared
		if trimmed := strings.ToLower(strings.TrimSpace(string(cacheReq.Allocation))); trimmed != "" {
			alloc = trimmed
		}
		switch alloc {
		case cacheAllocExclusive:
			demand.hasExclusive = true
			demand.exclusiveBytes += needed
		case cacheAllocShared:
			demand.hasShared = true
			demand.sharedBytes = max(demand.sharedBytes, needed)
		default:
			return l3CacheRequirement{}, fmt.Errorf("unsupported cache allocation %q (expected shared or exclusive)", cacheReq.Allocation)
		}
	}

	return demand, nil
}
