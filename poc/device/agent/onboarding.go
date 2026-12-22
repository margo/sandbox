// auth/onboarding.go
package main

import (
	"context"
	"fmt"

	"github.com/margo/sandbox/poc/device/agent/database"
	"github.com/margo/sandbox/poc/device/agent/types"
	wfm "github.com/margo/sandbox/poc/wfm/cli"
	"github.com/margo/sandbox/shared-lib/mis/parser"
	"github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
	"go.uber.org/zap"
)

// onboarding.go
type DeviceClientSettings struct {
	wfmEndpointsForClient []string
	log                   *zap.SugaredLogger
	apiClient             wfm.SBIAPIClientInterface
	db                    database.DatabaseIfc
	miaf                  types.MIAFConfig
	parsedMiaf            *parser.ParsedMIAFConfig
}

type Option = func(auth *DeviceClientSettings)

func WithMIAFConfig(cfg types.MIAFConfig) Option {
	return func(auth *DeviceClientSettings) {
		auth.miaf = cfg
	}
}

// WithParsedMIAFConfig sets the pre-parsed MIAF configuration on DeviceClientSettings.
func WithParsedMIAFConfig(cfg *parser.ParsedMIAFConfig) Option {
	return func(auth *DeviceClientSettings) {
		auth.parsedMiaf = cfg
	}
}

func NewDeviceSettings(
	client wfm.SBIAPIClientInterface,
	db database.DatabaseIfc,
	log *zap.SugaredLogger,
	opts ...Option,
) (*DeviceClientSettings, error) {
	existingRecord, err := db.GetDeviceSettings()
	if err != nil {
		return nil, fmt.Errorf("failed to get Workload Target settings from database, %s", err.Error())
	}

	settings := &DeviceClientSettings{
		apiClient: client,
		log:       log,
		db:        db,
	}

	for _, opt := range opts {
		opt(settings)
	}

	newDeviceRecord := database.DeviceSettingsRecord{}
	if existingRecord != nil {
		newDeviceRecord = *existingRecord
	}
	newDeviceRecord.MIAF = settings.miaf
	if settings.parsedMiaf != nil {
		newDeviceRecord.ParsedMIAF = *settings.parsedMiaf
	}

	if err := db.SetDeviceSettings(newDeviceRecord); err != nil {
		return nil, err
	}

	return settings, nil
}

func (da *DeviceClientSettings) ReportDeviceProfile(
	ctx context.Context,
	workloadTargetProfile *types.WorkloadTargetProfile,
) error {
	if workloadTargetProfile == nil {
		return fmt.Errorf("workloadTarget profile is nil, cannot report workloadTarget profile")
	}

	da.log.Infow(
		"starting workloadTarget profile reporting",
		"workloadTargetId",
		workloadTargetProfile.WorkloadTargetId,
	)
	err := da.apiClient.ReportDeviceProfile(
		ctx,
		workloadTargetProfile.WorkloadTargetId,
		workloadTargetProfile.Profile,
	)
	if err != nil {
		if pd, ok := sbi.AsProblemDetail(err); ok {
			da.log.Errorw(
				"WFM returned problem detail on workloadTarget profile report",
				"workloadTargetId", workloadTargetProfile.WorkloadTargetId,
				"type", pd.Type,
				"status", pd.Status,
				"detail", pd.Detail,
				"retryable", pd.IsRetryable(),
			)
			return fmt.Errorf(
				"WFM rejected workloadTarget profile [%d] %s: %w",
				pd.Status,
				pd.Title,
				err,
			)
		}
		return fmt.Errorf("failed to report workloadTarget profile: %w", err)
	}
	da.log.Infow(
		"workloadTarget profile reported successfully",
		"workloadTargetId",
		workloadTargetProfile.WorkloadTargetId,
	)
	return nil
}
