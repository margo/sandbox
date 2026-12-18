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
	Report(profile *types.WorkloadTargetProfile) bool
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
) ProfileWatcherIfc {
	return &ProfileWatcher{
		ProfilesFilePath: profilesFilePath,
		log:              log,
		auth:             auth,
	}
}

func (pw *ProfileWatcher) Start() error {
	cancelFunc, changes, err := watcher.New(pw.ProfilesFilePath,
		func(data []byte) (*types.WorkloadTargetProfile, error) {
			var result types.WorkloadTargetProfile
			err := json.Unmarshal(data, &result)
			if err != nil {
				return nil, fmt.Errorf("failed to unmarshal workload target profile: %w", err)
			}
			return &result, nil
		}, 10)
	if err != nil {
		return fmt.Errorf("failed to start profile watcher: %w", err)
	}
	pw.cancelFunc = cancelFunc

	go pw.syncLoop(changes)

	return nil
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

func (pw *ProfileWatcher) Stop() {
	if pw.cancelFunc != nil {
		pw.cancelFunc() // Closes the `changes` channel, cleanly stopping syncLoop
	}
}

func (pw *ProfileWatcher) syncLoop(changes <-chan *types.WorkloadTargetProfile) {
	var pending *types.WorkloadTargetProfile
	ticker := time.NewTicker(5 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case profile, ok := <-changes:
			if !ok {
				pw.log.Infow("Profile watcher stopped")
				return
			}
			if err := validateWorkloadProfile(profile); err != nil {
				pw.log.Errorw("Invalid workload target profile received; ignoring",
					"error", err)
				continue
			}
			pending = profile

			if pw.Report(pending) {
				pending = nil
			}

		case <-ticker.C:
			// Only retry if there is a pending profile to report
			if pending != nil && pw.Report(pending) {
				pw.log.Infof("retrying reporting workload target profile characteristics")
				pending = nil
			}
		}
	}
}

func (pw *ProfileWatcher) Report(profile *types.WorkloadTargetProfile) bool {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := pw.auth.ReportDeviceProfile(ctx, profile); err != nil {
		pw.log.Errorw(
			"failed to report the workload target profile",
			"error", err,
		)
		return false
	}
	pw.log.Info("workload target profile reported successfully")
	return true
}
