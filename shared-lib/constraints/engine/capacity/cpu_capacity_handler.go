package capacity

import (
	"fmt"
	"maps"
	"math"
	"slices"

	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

const cpuFailureReason = "cpu requirement not fulfilled"

type cpuHandler struct {
	deviceCpuCapacity map[string]float32
}

// ValidateCoreCount ensures a core count is finite and positive (> 0).
func ValidateCoreCount(cores float32) error {
	val := float64(cores)
	if math.IsNaN(val) || math.IsInf(val, 0) {
		return fmt.Errorf("core count must be a finite number, got %v", cores)
	}
	if cores <= 0 {
		return fmt.Errorf("core count must be > 0, got %v", cores)
	}
	return nil
}

func newCpuHandler(manifest clModels.DeviceCapabilitiesManifest) (cpuHandler, error) {
	deviceCpus, err := mapDeviceCpusCapacity(manifest)
	if err != nil {
		return cpuHandler{}, err
	}
	return cpuHandler{deviceCpuCapacity: deviceCpus}, nil
}

func (cpuHandler) failureReason() string {
	return cpuFailureReason
}

func (h cpuHandler) checkEligibility(
	req, allocated *clModels.CapacityRequirements,
) (bool, string, error) {
	if req == nil || req.Cpu == nil || len(*req.Cpu) == 0 {
		return true, "", nil
	}

	allocatedCpus, err := mapDeploymentCpuRequirements(allocated)
	if err != nil {
		return false, "", fmt.Errorf("invalid allocated cpu cores: %w", err)
	}

	requiredCpus, err := mapDeploymentCpuRequirements(req)
	if err != nil {
		return false, "", fmt.Errorf("invalid requested cpu cores: %w", err)
	}

	ok, reason := h.fits(requiredCpus, allocatedCpus)
	return ok, reason, nil
}

func (h cpuHandler) fits(requiredCpus, allocatedCpus map[string]float32) (bool, string) {
	if len(h.deviceCpuCapacity) == 0 {
		return false, "insufficient cpu cores: device has no cpu capabilities"
	}

	for _, reqType := range slices.Sorted(maps.Keys(requiredCpus)) {
		reqCores := requiredCpus[reqType]
		total := h.deviceCpuCapacity[reqType]
		var allocatedCores float32
		if reqType == cpuTypeIsolated {
			allocatedCores = allocatedCpus[cpuTypeIsolated]
		}
		remaining := total - allocatedCores
		if remaining <= 0 || remaining+isolatedCpuEpsilon < reqCores {
			if reqType == cpuTypeIsolated {
				return false, fmt.Sprintf(
					"insufficient isolated cpu cores: needs %.1f, device has %.1f total, %.1f already allocated, %.1f remaining",
					reqCores, total, allocatedCores, remaining,
				)
			}
			return false, fmt.Sprintf(
				"insufficient cpu cores (type=%q): needs %.1f, device has %.1f total",
				reqType, reqCores, total,
			)
		}
	}

	return true, ""
}

func mapDeviceCpusCapacity(device clModels.DeviceCapabilitiesManifest) (map[string]float32, error) {
	deviceCpus := make(map[string]float32)
	if device.Properties.Cpus == nil {
		return deviceCpus, nil
	}

	for _, cpu := range *device.Properties.Cpus {
		if err := ValidateCoreCount(cpu.Cores); err != nil {
			return nil, fmt.Errorf("invalid device cpu cores %v: %w", cpu.Cores, err)
		}
		// Device cpu entries with omitted type default to shared cores.
		cpuType := cpuTypeShared
		if cpu.Type != nil && *cpu.Type != "" {
			cpuType = string(*cpu.Type)
		}

		deviceCpus[cpuType] += cpu.Cores
	}

	return deviceCpus, nil
}

func mapDeploymentCpuRequirements(capReq *clModels.CapacityRequirements) (map[string]float32, error) {
	requiredCpus := make(map[string]float32)
	if capReq == nil || capReq.Cpu == nil {
		return requiredCpus, nil
	}

	for _, req := range *capReq.Cpu {
		if err := ValidateCoreCount(req.Cores); err != nil {
			return nil, err
		}

		// cpu requirements with omitted type default to shared cores.
		cpuType := cpuTypeShared
		if req.Type != nil && *req.Type != "" {
			cpuType = string(*req.Type)
		}

		requiredCpus[cpuType] += req.Cores
	}

	return requiredCpus, nil
}
