package capacity

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/margo/sandbox/shared-lib/constraints/common"
	"github.com/margo/sandbox/shared-lib/pointers"
	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

func mustNew(t *testing.T, d clModels.DeviceCapabilitiesManifest) common.CapacityEligibilityCheckerIface {
	t.Helper()
	checker, err := New(d)
	require.NoError(t, err)
	return checker
}

type deviceCPU = struct {
	Architecture *clModels.DeviceCapabilitiesManifestPropertiesCpusArchitecture `json:"architecture,omitempty"`
	Class        *clModels.DeviceCapabilitiesManifestPropertiesCpusClass        `json:"class,omitempty"`
	Cores        float32                                                        `json:"cores"`
	Frequency    *struct {
		BaseMHz *float32 `json:"baseMHz,omitempty"`
		MaxMHz  *float32 `json:"maxMHz,omitempty"`
	} `json:"frequency,omitempty"`
	Type *clModels.DeviceCapabilitiesManifestPropertiesCpusType `json:"type,omitempty"`
}

func makeDevice(cpus *[]deviceCPU, memory, storage *string) clModels.DeviceCapabilitiesManifest {
	var d clModels.DeviceCapabilitiesManifest
	d.Properties.Id = "device-1"
	d.Properties.ModelNumber = "model-x"
	d.Properties.SerialNumber = "sn-001"
	d.Properties.Vendor = "acme"
	d.Properties.Cpus = cpus
	if memory != nil {
		d.Properties.Memory = &clModels.DeviceCapabilitiesManifestPropertiesMemory{Size: *memory}
	}
	d.Properties.Storage = storage
	return d
}

// ── CPU Eligibility ──────────────────────────────────────────────────────────

func TestCheckEligibility_CPU(t *testing.T) {
	amd64 := clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureAmd64
	arm64 := clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureArm64
	isolatedDev := clModels.DeviceCapabilitiesManifestPropertiesCpusTypeIsolated
	sharedDev := clModels.DeviceCapabilitiesManifestPropertiesCpusTypeShared

	reqRiscv64 := clModels.DeploymentCpuRequirementArchitecturesRiscv64
	reqIsolated := clModels.DeploymentCpuRequirementTypeIsolated
	reqShared := clModels.DeploymentCpuRequirementTypeShared

	cpus := &[]deviceCPU{
		{Architecture: pointers.Ptr(amd64), Type: pointers.Ptr(isolatedDev), Cores: 8},
		{Architecture: pointers.Ptr(arm64), Type: pointers.Ptr(sharedDev), Cores: 4},
		{Cores: 2}, // omitted type defaults to shared (total shared = 6, total overall = 14)
	}

	tests := []struct {
		name string
		reqs []clModels.DeploymentCpuRequirement
		want bool
	}{
		{
			name: "empty requirements always passes",
			reqs: nil,
			want: true,
		},
		{
			name: "omitted type defaults to shared and fits within shared cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{Cores: 6},
			},
			want: true,
		},
		{
			name: "omitted type defaults to shared and does not use isolated cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{Cores: 7},
			},
			want: false,
		},
		{
			name: "isolated type fits within isolated cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 8,
				},
			},
			want: true,
		},
		{
			name: "isolated type exceeds isolated cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 9,
				},
			},
			want: false,
		},
		{
			name: "shared type fits within shared plus untyped device cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqShared),
					Cores: 6,
				},
			},
			want: true,
		},
		{
			name: "shared type exceeds shared cores",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqShared),
					Cores: 7,
				},
			},
			want: false,
		},
		{
			name: "architecture field is ignored when checking core type capacity",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Architectures: &[]clModels.DeploymentCpuRequirementArchitectures{reqRiscv64},
					Type:          pointers.Ptr(reqIsolated),
					Cores:         4,
				},
			},
			want: true,
		},
		{
			name: "multiple isolated requirements summed fit capacity",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 4,
				},
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 4,
				},
			},
			want: true,
		},
		{
			name: "multiple isolated requirements summed exceed capacity",
			reqs: []clModels.DeploymentCpuRequirement{
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 5,
				},
				{
					Type:  pointers.Ptr(reqIsolated),
					Cores: 4,
				},
			},
			want: false,
		},
		{
			name: "no CPUs on device",
			reqs: []clModels.DeploymentCpuRequirement{
				{Cores: 1},
			},
			want: false,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			deviceCPUs := cpus
			if tc.name == "no CPUs on device" {
				deviceCPUs = nil
			}
			d := makeDevice(deviceCPUs, nil, nil)
			checker := mustNew(t, d)
			ok, _, err := checker.CheckEligibility(&clModels.CapacityRequirements{Cpu: &tc.reqs})
			require.NoError(t, err)
			assert.Equal(t, tc.want, ok)
		})
	}
}

func TestNew_InvalidDeviceCPUs(t *testing.T) {
	for _, cores := range []float32{0, -2} {
		d := makeDevice(&[]deviceCPU{{Cores: cores}}, nil, nil)
		checker, err := New(d)
		require.Error(t, err)
		assert.Nil(t, checker)
	}
}

// ── Cache Eligibility ────────────────────────────────────────────────────────

func TestCheckEligibility_Cache(t *testing.T) {
	type deviceCache = struct {
		AllocationTypes []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes `json:"allocationTypes"`
		Level           clModels.DeviceCapabilitiesManifestPropertiesCacheLevel             `json:"level"`
		Size            string                                                              `json:"size"`
	}

	devL3 := clModels.DeviceCapabilitiesManifestPropertiesCacheLevel("L3")
	devL2 := clModels.DeviceCapabilitiesManifestPropertiesCacheLevel("L2")

	reqL3 := clModels.DeploymentCacheRequirementLevelL3
	reqL2 := clModels.DeploymentCacheRequirementLevelL2
	reqL1d := clModels.DeploymentCacheRequirementLevelL1d
	reqExclusive := clModels.DeploymentCacheRequirementAllocationExclusive
	reqShared := clModels.DeploymentCacheRequirementAllocationShared
	devAllocAll := []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes{
		clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesExclusive,
		clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesShared,
	}

	defaultCaches := &[]deviceCache{
		{Level: devL3, Size: "8Mi", AllocationTypes: devAllocAll},
		{Level: devL2, Size: "2Mi", AllocationTypes: devAllocAll},
	}

	tests := []struct {
		name         string
		deviceCaches *[]deviceCache
		reqs         *[]clModels.DeploymentCacheRequirement
		wantOk       bool
		wantErr      bool
	}{
		{
			name:         "nil requirements always passes",
			deviceCaches: defaultCaches,
			reqs:         nil,
			wantOk:       true,
		},
		{
			name:         "empty requirements always passes",
			deviceCaches: defaultCaches,
			reqs:         &[]clModels.DeploymentCacheRequirement{},
			wantOk:       true,
		},
		{
			name:         "no cache on device fails",
			deviceCaches: nil,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
			},
			wantOk: false,
		},
		{
			name:         "single cache requirement satisfied",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("8Mi")},
			},
			wantOk: true,
		},
		{
			name:         "exclusive and shared summed within level and satisfied",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("4Mi")},
			},
			wantOk: true,
		},
		{
			name:         "exclusive and shared summed exceeds level capacity",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("5Mi")},
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("4Mi")},
			},
			wantOk: false,
		},
		{
			name:         "non-L3 cache level returns error",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL1d, Allocation: reqShared, Size: pointers.Ptr("32Ki")},
			},
			wantOk:  false,
			wantErr: true,
		},
		{
			name: "multiple device L3 cache entries are summed",
			deviceCaches: &[]deviceCache{
				{Level: devL3, Size: "4Mi", AllocationTypes: devAllocAll},
				{Level: devL3, Size: "4Mi", AllocationTypes: devAllocAll},
			},
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("8Mi")},
			},
			wantOk: true,
		},
		{
			name: "omitted allocation type on requirement defaults to shared",
			deviceCaches: &[]deviceCache{
				{Level: devL3, Size: "8Mi"},
			},
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Size: pointers.Ptr("4Mi")},
			},
			wantOk: true,
		},
		{
			name: "unsupported allocation type fails",
			deviceCaches: &[]deviceCache{
				{Level: devL3, Size: "8Mi", AllocationTypes: []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes{
					clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesShared,
				}},
			},
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
			},
			wantOk: false,
		},
		{
			name:         "invalid required cache size returns error",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("invalid")},
			},
			wantOk:  false,
			wantErr: true,
		},
		{
			name:         "L2 cache requirement returns error (only L3 supported)",
			deviceCaches: defaultCaches,
			reqs: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
				{Level: reqL2, Allocation: reqShared, Size: pointers.Ptr("2Mi")},
			},
			wantOk:  false,
			wantErr: true,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := makeDevice(nil, nil, nil)
			d.Properties.Cache = tc.deviceCaches
			checker := mustNew(t, d)
			ok, _, err := checker.CheckEligibility(&clModels.CapacityRequirements{Cache: tc.reqs})
			if tc.wantErr {
				require.Error(t, err)
			} else {
				require.NoError(t, err)
			}
			assert.Equal(t, tc.wantOk, ok)
		})
	}
}

func TestNew_InvalidDeviceCache(t *testing.T) {
	type deviceCache = struct {
		AllocationTypes []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes `json:"allocationTypes"`
		Level           clModels.DeviceCapabilitiesManifestPropertiesCacheLevel             `json:"level"`
		Size            string                                                              `json:"size"`
	}

	devL3 := clModels.DeviceCapabilitiesManifestPropertiesCacheLevelL3
	for _, size := range []string{"invalid", "-4Mi"} {
		d := makeDevice(nil, nil, nil)
		d.Properties.Cache = &[]deviceCache{{Level: devL3, Size: size}}
		checker, err := New(d)
		require.Error(t, err)
		assert.Nil(t, checker)
	}
}

// ── Memory Eligibility ───────────────────────────────────────────────────────

func TestCheckEligibility_Memory(t *testing.T) {
	tests := []struct {
		name         string
		deviceMemory *string
		required     *string
		wantOk       bool
		wantErr      bool
	}{
		{
			name:         "nil requirement always passes",
			deviceMemory: pointers.Ptr("4Gi"),
			required:     nil,
			wantOk:       true,
		},
		{
			name:         "empty string requirement always passes",
			deviceMemory: pointers.Ptr("4Gi"),
			required:     pointers.Ptr(""),
			wantOk:       true,
		},
		{
			name:         "device has exactly required memory",
			deviceMemory: pointers.Ptr("4Gi"),
			required:     pointers.Ptr("4Gi"),
			wantOk:       true,
		},
		{
			name:         "device exceeds required memory",
			deviceMemory: pointers.Ptr("8Gi"),
			required:     pointers.Ptr("4Gi"),
			wantOk:       true,
		},
		{
			name:         "device has less than required memory",
			deviceMemory: pointers.Ptr("2Gi"),
			required:     pointers.Ptr("4Gi"),
			wantOk:       false,
		},
		{
			name:         "device has no memory reported",
			deviceMemory: nil,
			required:     pointers.Ptr("4Gi"),
			wantOk:       false,
		},
		{
			name:         "device memory is empty string",
			deviceMemory: pointers.Ptr(""),
			required:     pointers.Ptr("4Gi"),
			wantOk:       false,
		},
		{
			name:         "invalid required quantity returns error",
			deviceMemory: pointers.Ptr("4Gi"),
			required:     pointers.Ptr("not-a-quantity"),
			wantOk:       false,
			wantErr:      true,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := makeDevice(nil, tc.deviceMemory, nil)
			checker := mustNew(t, d)
			var required *clModels.DeploymentMemoryRequirement
			if tc.required != nil {
				required = &clModels.DeploymentMemoryRequirement{Size: *tc.required}
			}
			ok, _, err := checker.CheckEligibility(&clModels.CapacityRequirements{Memory: required})
			if tc.wantErr {
				require.Error(t, err)
			} else {
				require.NoError(t, err)
			}
			assert.Equal(t, tc.wantOk, ok)
		})
	}
}

func TestNew_InvalidDeviceMemory(t *testing.T) {
	d := makeDevice(nil, pointers.Ptr("bad-value"), nil)
	checker, err := New(d)
	require.Error(t, err)
	assert.Nil(t, checker)
}

// ── Storage Eligibility ──────────────────────────────────────────────────────

func TestCheckEligibility_Storage(t *testing.T) {
	tests := []struct {
		name          string
		deviceStorage *string
		required      *string
		wantOk        bool
		wantErr       bool
	}{
		{
			name:          "nil requirement always passes",
			deviceStorage: pointers.Ptr("100Gi"),
			required:      nil,
			wantOk:        true,
		},
		{
			name:          "empty string requirement always passes",
			deviceStorage: pointers.Ptr("100Gi"),
			required:      pointers.Ptr(""),
			wantOk:        true,
		},
		{
			name:          "device has exactly required storage",
			deviceStorage: pointers.Ptr("100Gi"),
			required:      pointers.Ptr("100Gi"),
			wantOk:        true,
		},
		{
			name:          "device exceeds required storage",
			deviceStorage: pointers.Ptr("500Gi"),
			required:      pointers.Ptr("100Gi"),
			wantOk:        true,
		},
		{
			name:          "device has less than required storage",
			deviceStorage: pointers.Ptr("50Gi"),
			required:      pointers.Ptr("100Gi"),
			wantOk:        false,
		},
		{
			name:          "device has no storage reported",
			deviceStorage: nil,
			required:      pointers.Ptr("100Gi"),
			wantOk:        false,
		},
		{
			name:          "device storage is empty string",
			deviceStorage: pointers.Ptr(""),
			required:      pointers.Ptr("100Gi"),
			wantOk:        false,
		},
		{
			name:          "invalid required quantity returns error",
			deviceStorage: pointers.Ptr("100Gi"),
			required:      pointers.Ptr("not-a-quantity"),
			wantOk:        false,
			wantErr:       true,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := makeDevice(nil, nil, tc.deviceStorage)
			checker := mustNew(t, d)
			ok, _, err := checker.CheckEligibility(&clModels.CapacityRequirements{Storage: tc.required})
			if tc.wantErr {
				require.Error(t, err)
			} else {
				require.NoError(t, err)
			}
			assert.Equal(t, tc.wantOk, ok)
		})
	}
}

func TestNew_InvalidDeviceStorage(t *testing.T) {
	d := makeDevice(nil, nil, pointers.Ptr("bad-value"))
	checker, err := New(d)
	require.Error(t, err)
	assert.Nil(t, checker)
}

// ── CheckEligibility ─────────────────────────────────────────────────────────

func TestCheckEligibility(t *testing.T) {
	amd64 := clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureAmd64
	reqShared := clModels.DeploymentCpuRequirementTypeShared
	reqIsolated := clModels.DeploymentCpuRequirementTypeIsolated

	cpus := &[]deviceCPU{
		{Architecture: pointers.Ptr(amd64), Cores: 8},
	}

	tests := []struct {
		name       string
		checks     *clModels.CapacityRequirements
		memory     *string
		storage    *string
		wantOk     bool
		wantReason string
		wantErr    bool
	}{
		{
			name:    "nil requirements always eligible",
			checks:  nil,
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  true,
		},
		{
			name: "all requirements satisfied",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Type:  pointers.Ptr(reqShared),
						Cores: 4,
					},
				},
				Memory:  &clModels.DeploymentMemoryRequirement{Size: "4Gi"},
				Storage: pointers.Ptr("50Gi"),
			},
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  true,
		},
		{
			name: "CPU requirement not fulfilled",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Type:  pointers.Ptr(reqShared),
						Cores: 16,
					},
				},
			},
			memory:     pointers.Ptr("8Gi"),
			storage:    pointers.Ptr("100Gi"),
			wantOk:     false,
			wantReason: "cpu requirement not fulfilled",
		},
		{
			name: "CPU type not matched",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Type:  pointers.Ptr(reqIsolated),
						Cores: 4,
					},
				},
			},
			memory:     pointers.Ptr("8Gi"),
			storage:    pointers.Ptr("100Gi"),
			wantOk:     false,
			wantReason: "cpu requirement not fulfilled",
		},
		{
			name: "memory requirement not fulfilled",
			checks: &clModels.CapacityRequirements{
				Memory: &clModels.DeploymentMemoryRequirement{Size: "16Gi"},
			},
			memory:     pointers.Ptr("8Gi"),
			storage:    pointers.Ptr("100Gi"),
			wantOk:     false,
			wantReason: "mem requirement not fulfilled",
		},
		{
			name: "storage requirement not fulfilled",
			checks: &clModels.CapacityRequirements{
				Storage: pointers.Ptr("500Gi"),
			},
			memory:     pointers.Ptr("8Gi"),
			storage:    pointers.Ptr("100Gi"),
			wantOk:     false,
			wantReason: "storage requirement not fulfilled",
		},
		{
			name: "invalid memory quantity returns error",
			checks: &clModels.CapacityRequirements{
				Memory: &clModels.DeploymentMemoryRequirement{Size: "not-valid"},
			},
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  false,
			wantErr: true,
		},
		{
			name: "invalid storage quantity returns error",
			checks: &clModels.CapacityRequirements{
				Storage: pointers.Ptr("not-valid"),
			},
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  false,
			wantErr: true,
		},
		{
			name: "nil CPU architectures — any arch with enough cores passes",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Architectures: nil,
						Cores:         4,
					},
				},
			},
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  true,
		},
		{
			name: "only CPU check, no memory or storage requirement",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Cores: 4,
					},
				},
			},
			memory:  nil,
			storage: nil,
			wantOk:  true,
		},
		{
			name: "multiple CPU requirements all satisfied",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Type:  pointers.Ptr(reqShared),
						Cores: 4,
					},
					{
						Type:  pointers.Ptr(reqShared),
						Cores: 2,
					},
				},
				Memory:  &clModels.DeploymentMemoryRequirement{Size: "4Gi"},
				Storage: pointers.Ptr("50Gi"),
			},
			memory:  pointers.Ptr("8Gi"),
			storage: pointers.Ptr("100Gi"),
			wantOk:  true,
		},
		{
			name: "multiple CPU requirements one not satisfied",
			checks: &clModels.CapacityRequirements{
				Cpu: &[]clModels.DeploymentCpuRequirement{
					{
						Type:  pointers.Ptr(reqShared),
						Cores: 4,
					},
					{
						Type:  pointers.Ptr(reqIsolated),
						Cores: 2,
					},
				},
				Memory:  &clModels.DeploymentMemoryRequirement{Size: "4Gi"},
				Storage: pointers.Ptr("50Gi"),
			},
			memory:     pointers.Ptr("8Gi"),
			storage:    pointers.Ptr("100Gi"),
			wantOk:     false,
			wantReason: "cpu requirement not fulfilled",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := makeDevice(cpus, tc.memory, tc.storage)
			checker := mustNew(t, d)
			ok, reason, err := checker.CheckEligibility(tc.checks)

			if tc.wantErr {
				require.Error(t, err)
				assert.False(t, ok)
				return
			}

			require.NoError(t, err)
			assert.Equal(t, tc.wantOk, ok)
			assert.Equal(t, tc.wantReason, reason)
		})
	}
}

func TestCheckEligibilityWithAllocations(t *testing.T) {
	type deviceCache = struct {
		AllocationTypes []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes `json:"allocationTypes"`
		Level           clModels.DeviceCapabilitiesManifestPropertiesCacheLevel             `json:"level"`
		Size            string                                                              `json:"size"`
	}

	isoDev := clModels.DeviceCapabilitiesManifestPropertiesCpusTypeIsolated
	sharedDev := clModels.DeviceCapabilitiesManifestPropertiesCpusTypeShared
	amd64Dev := clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureAmd64

	isoReq := clModels.DeploymentCpuRequirementTypeIsolated
	sharedReq := clModels.DeploymentCpuRequirementTypeShared

	devL3 := clModels.DeviceCapabilitiesManifestPropertiesCacheLevelL3
	reqL3 := clModels.DeploymentCacheRequirementLevelL3
	reqExclusive := clModels.DeploymentCacheRequirementAllocationExclusive
	reqShared := clModels.DeploymentCacheRequirementAllocationShared

	d := makeDevice(&[]deviceCPU{
		{Architecture: pointers.Ptr(amd64Dev), Type: pointers.Ptr(isoDev), Cores: 4},
		{Architecture: pointers.Ptr(amd64Dev), Type: pointers.Ptr(sharedDev), Cores: 8},
	}, nil, nil)
	d.Properties.Cache = &[]deviceCache{
		{
			Level: devL3,
			Size:  "16Mi",
			AllocationTypes: []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes{
				clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesExclusive,
				clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesShared,
			},
		},
	}

	checker := mustNew(t, d)

	allocatedIsoCPU := func(cores float32, archs ...clModels.DeploymentCpuRequirementArchitectures) *clModels.CapacityRequirements {
		req := clModels.DeploymentCpuRequirement{
			Type:  pointers.Ptr(isoReq),
			Cores: cores,
		}
		if len(archs) > 0 {
			req.Architectures = &archs
		}
		return &clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{req},
		}
	}
	allocatedExclusiveL3 := func(size string) *clModels.CapacityRequirements {
		return &clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr(size)},
			},
		}
	}
	allocatedSharedL3 := func(size string) *clModels.CapacityRequirements {
		return &clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr(size)},
			},
		}
	}

	t.Run("isolated CPU exceeds remaining capacity", func(t *testing.T) {
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(isoReq), Cores: 2}},
		}, allocatedIsoCPU(3))
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "insufficient isolated cpu cores")
	})

	t.Run("isolated CPU fits within float32 epsilon", func(t *testing.T) {
		dSmall := makeDevice(&[]deviceCPU{
			{Type: pointers.Ptr(isoDev), Cores: 1.0},
		}, nil, nil)
		ok, reason, err := mustNew(t, dSmall).CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(isoReq), Cores: 0.1}},
		}, allocatedIsoCPU(0.3+0.3+0.3))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("shared CPU is not reduced by allocated isolated cores", func(t *testing.T) {
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(sharedReq), Cores: 8}},
		}, allocatedIsoCPU(4))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("allocated isolated CPU subtracts across isolated pool regardless of architecture", func(t *testing.T) {
		arm64Dev := clModels.DeviceCapabilitiesManifestPropertiesCpusArchitectureArm64
		amd64Req := clModels.DeploymentCpuRequirementArchitecturesAmd64
		arm64Req := clModels.DeploymentCpuRequirementArchitecturesArm64

		heteroDev := makeDevice(&[]deviceCPU{
			{Architecture: pointers.Ptr(amd64Dev), Type: pointers.Ptr(isoDev), Cores: 4},
			{Architecture: pointers.Ptr(arm64Dev), Type: pointers.Ptr(isoDev), Cores: 4},
		}, nil, nil)
		heteroChecker := mustNew(t, heteroDev)

		// 8 total isolated cores minus 2 allocated leaves 6 available regardless of architecture.
		ok, reason, err := heteroChecker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{
				{Type: pointers.Ptr(isoReq), Architectures: &[]clModels.DeploymentCpuRequirementArchitectures{amd64Req}, Cores: 6},
			},
		}, allocatedIsoCPU(2, arm64Req))
		require.NoError(t, err)
		assert.True(t, ok, reason)

		// Requesting 7 isolated cores with 2 already allocated exceeds 8 total isolated cores.
		ok, reason, err = heteroChecker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{
				{Type: pointers.Ptr(isoReq), Architectures: &[]clModels.DeploymentCpuRequirementArchitectures{arm64Req}, Cores: 7},
			},
		}, allocatedIsoCPU(2, amd64Req))
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "insufficient isolated cpu cores")
	})

	t.Run("exclusive L3 cache exceeds remaining capacity", func(t *testing.T) {
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("8Mi")},
			},
		}, allocatedExclusiveL3("10Mi"))
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "exceeds available exclusive l3 cache")
	})

	t.Run("shared L3 cache uses max across entries and checks against remaining after exclusive", func(t *testing.T) {
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("2Mi")},
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("4Mi")},
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("3Mi")},
			},
		}, allocatedExclusiveL3("10Mi"))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("exclusive L3 cache cannot starve already allocated shared L3 cache", func(t *testing.T) {
		// Device has 16Mi ["shared", "exclusive"]; 6Mi shared is already allocated, leaving 10Mi for exclusive.
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("14Mi")},
			},
		}, allocatedSharedL3("6Mi"))
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "exceeds available exclusive l3 cache")

		// Requesting 10Mi exclusive fits alongside the 6Mi allocated shared watermark.
		ok, reason, err = checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("10Mi")},
			},
		}, allocatedSharedL3("6Mi"))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("negative allocated values return error", func(t *testing.T) {
		_, _, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(isoReq), Cores: 1}},
		}, allocatedIsoCPU(-1))
		require.Error(t, err)

		_, _, err = checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("1Mi")},
			},
		}, allocatedExclusiveL3("-1Mi"))
		require.Error(t, err)
	})

	t.Run("split shared-only and exclusive-only L3 cache banks are not conflated", func(t *testing.T) {
		splitDev := makeDevice(nil, nil, nil)
		splitDev.Properties.Cache = &[]deviceCache{
			{
				Level: devL3,
				Size:  "12Mi",
				AllocationTypes: []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes{
					clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesShared,
				},
			},
			{
				Level: devL3,
				Size:  "4Mi",
				AllocationTypes: []clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypes{
					clModels.DeviceCapabilitiesManifestPropertiesCacheAllocationTypesExclusive,
				},
			},
		}
		splitChecker := mustNew(t, splitDev)

		// Requesting 8Mi exclusive must fail even though total L3 is 16Mi (only 4Mi is exclusive-capable).
		ok, reason, err := splitChecker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("8Mi")},
			},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "exceeds available exclusive l3 cache")

		// Requesting 4Mi exclusive + 12Mi shared fits exactly.
		ok, reason, err = splitChecker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("12Mi")},
			},
		}, nil)
		require.NoError(t, err)
		assert.True(t, ok, reason)

		// Allocated shared cache in the 12Mi shared-only bank does not reduce the 4Mi exclusive-only bank.
		ok, reason, err = splitChecker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
			},
		}, allocatedSharedL3("12Mi"))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("empty AllocationTypes on device cache defaults to shared only", func(t *testing.T) {
		defaultCacheDev := makeDevice(nil, nil, nil)
		defaultCacheDev.Properties.Cache = &[]deviceCache{
			{Level: devL3, Size: "8Mi"},
		}
		c := mustNew(t, defaultCacheDev)

		ok, reason, err := c.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqShared, Size: pointers.Ptr("8Mi")},
			},
		}, nil)
		require.NoError(t, err)
		assert.True(t, ok, reason)

		ok, reason, err = c.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cache: &[]clModels.DeploymentCacheRequirement{
				{Level: reqL3, Allocation: reqExclusive, Size: pointers.Ptr("4Mi")},
			},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "does not support \"exclusive\" cache allocation on l3")
	})

	t.Run("omitted Type on device CPU defaults to shared cores", func(t *testing.T) {
		untypedCPUDev := makeDevice(&[]deviceCPU{
			{Architecture: pointers.Ptr(amd64Dev), Cores: 4},
		}, nil, nil)
		c := mustNew(t, untypedCPUDev)

		ok, reason, err := c.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{
				{Type: pointers.Ptr(sharedReq), Cores: 4},
			},
		}, nil)
		require.NoError(t, err)
		assert.True(t, ok, reason)

		ok, _, err = c.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{
				{Type: pointers.Ptr(isoReq), Cores: 1},
			},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)
	})

	t.Run("omitted CPU requirement type defaults to shared cores", func(t *testing.T) {
		isoOnlyDev := makeDevice(&[]deviceCPU{
			{Architecture: pointers.Ptr(amd64Dev), Type: pointers.Ptr(isoDev), Cores: 4},
		}, nil, nil)
		ok, _, err := mustNew(t, isoOnlyDev).CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Cores: 2}},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)

		// On a device with 8 shared cores and 4 isolated cores (all isolated allocated),
		// an untyped request for 8 cores uses shared cores and succeeds.
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Cores: 8}},
		}, allocatedIsoCPU(4))
		require.NoError(t, err)
		assert.True(t, ok, reason)
	})

	t.Run("multi-bucket isolated CPU requests cannot oversubscribe total isolated cores", func(t *testing.T) {
		amd64Req := clModels.DeploymentCpuRequirementArchitecturesAmd64
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{
				{Type: pointers.Ptr(isoReq), Architectures: &[]clModels.DeploymentCpuRequirementArchitectures{amd64Req}, Cores: 3},
				{Type: pointers.Ptr(isoReq), Cores: 3},
			},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "insufficient isolated cpu cores")
	})

	t.Run("nil or empty cache size returns error", func(t *testing.T) {
		for _, size := range []*string{nil, pointers.Ptr("")} {
			ok, _, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
				Cache: &[]clModels.DeploymentCacheRequirement{
					{Level: reqL3, Allocation: reqExclusive, Size: size},
				},
			}, nil)
			require.Error(t, err)
			assert.False(t, ok)
		}
	})

	t.Run("sub-epsilon CPU request is rejected on exhausted or missing pool", func(t *testing.T) {
		ok, reason, err := checker.CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(isoReq), Cores: 0.00005}},
		}, allocatedIsoCPU(4))
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "insufficient isolated cpu cores")

		sharedOnlyDev := makeDevice(&[]deviceCPU{
			{Type: pointers.Ptr(sharedDev), Cores: 4},
		}, nil, nil)
		ok, reason, err = mustNew(t, sharedOnlyDev).CheckEligibilityWithAllocations(&clModels.CapacityRequirements{
			Cpu: &[]clModels.DeploymentCpuRequirement{{Type: pointers.Ptr(isoReq), Cores: 0.00005}},
		}, nil)
		require.NoError(t, err)
		assert.False(t, ok)
		assert.Contains(t, reason, "insufficient isolated cpu cores")
	})
}

func TestCheckEligibility_MemoryBandwidthAllocation(t *testing.T) {
	bwTypes := []clModels.DeviceCapabilitiesManifestPropertiesMemoryBandwidthAllocationTypes{
		clModels.PercentThrottling,
		clModels.RateLimiting,
	}

	tests := []struct {
		name           string
		deviceBW       *[]clModels.DeviceCapabilitiesManifestPropertiesMemoryBandwidthAllocationTypes
		reqBW          *clModels.MemoryBandwidthAllocation
		wantOk         bool
		wantErrContain string
		wantReason     string
	}{
		{
			name:     "percent throttling supported and in range",
			deviceBW: &bwTypes,
			reqBW:    &clModels.MemoryBandwidthAllocation{Unit: clModels.Percent, Value: 50},
			wantOk:   true,
		},
		{
			name:     "rate limiting supported and positive",
			deviceBW: &bwTypes,
			reqBW:    &clModels.MemoryBandwidthAllocation{Unit: clModels.MBps, Value: 1000},
			wantOk:   true,
		},
		{
			name:           "percent out of range returns validation error",
			deviceBW:       &bwTypes,
			reqBW:          &clModels.MemoryBandwidthAllocation{Unit: clModels.Percent, Value: 101},
			wantOk:         false,
			wantErrContain: "invalid memory bandwidth allocation percent value",
		},
		{
			name:           "non-positive MBps returns validation error",
			deviceBW:       &bwTypes,
			reqBW:          &clModels.MemoryBandwidthAllocation{Unit: clModels.MBps, Value: 0},
			wantOk:         false,
			wantErrContain: "invalid memory bandwidth allocation MBps value",
		},
		{
			name:           "unknown unit returns validation error",
			deviceBW:       &bwTypes,
			reqBW:          &clModels.MemoryBandwidthAllocation{Unit: "unknown", Value: 10},
			wantOk:         false,
			wantErrContain: "unsupported memory bandwidth allocation unit",
		},
		{
			name:       "device lacks bandwidth allocation types",
			deviceBW:   nil,
			reqBW:      &clModels.MemoryBandwidthAllocation{Unit: clModels.Percent, Value: 50},
			wantOk:     false,
			wantReason: `device does not support "percent-throttling" memory bandwidth allocation`,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := makeDevice(nil, pointers.Ptr("8Gi"), nil)
			d.Properties.Memory.BandwidthAllocationTypes = tc.deviceBW
			checker := mustNew(t, d)

			req := &clModels.CapacityRequirements{
				Memory: &clModels.DeploymentMemoryRequirement{
					Size:                "4Gi",
					BandwidthAllocation: tc.reqBW,
				},
			}
			ok, reason, err := checker.CheckEligibilityWithAllocations(req, nil)
			if tc.wantErrContain != "" {
				require.Error(t, err)
				assert.Contains(t, err.Error(), tc.wantErrContain)
				assert.False(t, ok)
				assert.Empty(t, reason)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tc.wantOk, ok)
			if tc.wantReason != "" {
				assert.Contains(t, reason, tc.wantReason)
			}
		})
	}
}

func TestNew_ImmutableManifestSnapshot(t *testing.T) {
	storage := "100Gi"
	bwTypes := []clModels.DeviceCapabilitiesManifestPropertiesMemoryBandwidthAllocationTypes{
		clModels.PercentThrottling,
	}
	d := makeDevice(nil, pointers.Ptr("8Gi"), &storage)
	d.Properties.Memory.BandwidthAllocationTypes = &bwTypes

	checker := mustNew(t, d)

	// Mutate caller-owned manifest fields after construction.
	d.Properties.Memory.Size = "1Gi"
	bwTypes[0] = clModels.RateLimiting
	storage = "1Gi"

	ok, reason, err := checker.CheckEligibility(&clModels.CapacityRequirements{
		Memory: &clModels.DeploymentMemoryRequirement{
			Size: "8Gi",
			BandwidthAllocation: &clModels.MemoryBandwidthAllocation{
				Unit:  clModels.Percent,
				Value: 50,
			},
		},
		Storage: pointers.Ptr("100Gi"),
	})
	require.NoError(t, err)
	assert.True(t, ok, reason)
}
