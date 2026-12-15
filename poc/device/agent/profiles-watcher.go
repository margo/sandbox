package main

import (
	"context"
	"encoding/json"
	"fmt"
	"regexp"
	"time"

	"github.com/margo/sandbox/poc/device/agent/types"
	"github.com/margo/sandbox/shared-lib/watcher"
	"go.uber.org/zap"
)

// Matches WorkloadTargetId in standard/snapshot.spec.yaml
var validWorkloadTargetIDPattern = regexp.MustCompile(`^[A-Za-z0-9._~-]+(\/[A-Za-z0-9._~-]+)*$`)

type ProfileWatcherIfc interface {
	Start() error
	Stop()
}

type ProfileWatcher struct {
	ProfilesFilePath string
	log              *zap.SugaredLogger
	auth             *DeviceClientSettings
	cancelFunc       watcher.CancelFunc
}

func NewProfileWatcher(
	profilesFilePath string,
	log *zap.SugaredLogger,
	auth *DeviceClientSettings,
) *ProfileWatcher {
	return &ProfileWatcher{
		ProfilesFilePath: profilesFilePath,
		log:              log,
		auth:             auth,
	}
}

func (pw *ProfileWatcher) Start(e chan error) {
	cancelFunc, changes, err := watcher.New(pw.ProfilesFilePath,
		func(data []byte) (*types.WorkloadTargetProfile, error) {
			var result types.WorkloadTargetProfile
			err := json.Unmarshal(data, &result)
			return &result, err
		}, 10)
	if err != nil {
		e <- err
		return
	}
	pw.cancelFunc = cancelFunc

	go func(log *zap.SugaredLogger) {
		for v := range changes {
			pw.log.Infow("workload profile updated", "profile", v)
			// validate workload profile here
			err = validateWorkloadProfile(v)
			if err != nil {
				pw.log.Errorw("failed to validate workload profile", "error", err)
			}
			log.Info("change detected in workload target profile characteristics")

			pw.ReportWorkloadTargetProfile(v)

			log.Info("workload target profile reported successfully")
		}
	}(pw.log)

}

func validateWorkloadProfile(profile *types.WorkloadTargetProfile) error {
	// validate workload target id

	if profile == nil {
		return fmt.Errorf("workload profile is nil")
	}

	if !validWorkloadTargetIDPattern.MatchString(profile.WorkloadTargetId) {
		return fmt.Errorf(
			"configured workloadTargetId %q does not match pattern %s",
			profile.WorkloadTargetId,
			validWorkloadTargetIDPattern.String(),
		)
	}

	if profile.Characteristics == nil {
		return fmt.Errorf("workload profile characteristics is nil")
	}

	seen := make(map[string]struct{}, len(profile.Characteristics))
	for i, c := range profile.Characteristics {
		if c.Key == "" {
			return fmt.Errorf("characteristics[%d].key must not be empty", i)
		}
		if _, dup := seen[c.Key]; dup {
			return fmt.Errorf("duplicate characteristic key %q in workload profile", c.Key)
		}
		seen[c.Key] = struct{}{}
	}
	return nil
}

func (pcw *ProfileWatcher) Stop() {
	if pcw.cancelFunc != nil {
		pcw.cancelFunc()
	}
}

func (pw *ProfileWatcher) ReportWorkloadTargetProfile(workloadTargetProfile *types.WorkloadTargetProfile) {

	for {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		err := pw.auth.ReportDeviceProfile(ctx, workloadTargetProfile)
		if err == nil {
			// device profile reported successfully. Break from this loop.
			break
		}
		pw.log.Errorw(
			"failed to report the workload target profile, will try again in 5 seconds",
			"err",
			err.Error(),
		)
		time.Sleep(5 * time.Second)
	}
}
