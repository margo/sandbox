package capacity

import (
	"fmt"

	"github.com/margo/sandbox/shared-lib/quantity"
	clModels "github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

const storageFailureReason = "storage requirement not fulfilled"

type storageHandler struct {
	deviceStorageCapacity *quantity.Quantity
}

func newStorageHandler(manifest clModels.DeviceCapabilitiesManifest) (storageHandler, error) {
	size, err := parseDeviceStorage(manifest)
	if err != nil {
		return storageHandler{}, err
	}
	return storageHandler{deviceStorageCapacity: size}, nil
}

func parseDeviceStorage(manifest clModels.DeviceCapabilitiesManifest) (*quantity.Quantity, error) {
	if manifest.Properties.Storage == nil || *manifest.Properties.Storage == "" {
		return nil, nil
	}

	q, err := quantity.Parse(*manifest.Properties.Storage)
	if err != nil {
		return nil, fmt.Errorf("invalid device storage size %q: %w", *manifest.Properties.Storage, err)
	}
	return &q, nil
}

func parseStorageDemand(req *clModels.CapacityRequirements) (*quantity.Quantity, error) {
	if req == nil || req.Storage == nil || *req.Storage == "" {
		return nil, nil
	}

	q, err := quantity.Parse(*req.Storage)
	if err != nil {
		return nil, fmt.Errorf("failed to check storage requirements: %w", err)
	}
	return &q, nil
}

func (storageHandler) failureReason() string {
	return storageFailureReason
}

func (h storageHandler) checkEligibility(
	req, _ *clModels.CapacityRequirements,
) (bool, string, error) {
	if req == nil || req.Storage == nil || *req.Storage == "" {
		return true, "", nil
	}

	reqSize, err := parseStorageDemand(req)
	if err != nil {
		return false, "", err
	}

	ok, reason := h.fits(reqSize)
	return ok, reason, nil
}

func (h storageHandler) fits(reqSize *quantity.Quantity) (bool, string) {
	if reqSize == nil {
		return true, ""
	}
	if h.deviceStorageCapacity == nil || !h.deviceStorageCapacity.AtLeast(*reqSize) {
		return false, ""
	}
	return true, ""
}
