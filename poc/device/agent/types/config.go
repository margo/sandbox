package types

import (
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/url"
	"os"
	"path/filepath"
	"strings"

	"github.com/go-playground/validator/v10"
	miafParser "github.com/margo/sandbox/shared-lib/mis/parser"
	"github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
	"gopkg.in/yaml.v2"
)

// MIAFConfig holds the Margo Identity and Authorization Framework configuration.
// X509 contains the device's X.509-SVID paths issued by the Margo Identity Service (MIS).
type MIAFConfig struct {
	X509 MIAFX509Config `yaml:"x509" validate:"required"`
	MIS  MISConfig      `yaml:"mis"  validate:"required"`
}

type MIAFX509Config struct {
	SVIDWithIntermediatePath string `yaml:"svidWithIntermediatePath" validate:"required"`
	KeyPath                  string `yaml:"keyPath"                  validate:"required"`
}
type TrustBundleConfig struct {
	URI        string `yaml:"uri"`
	StaticPath string `yaml:"staticPath"`
}

type MISConfig struct {
	TrustPins            []string           `yaml:"trustPins"`            // required if DiscoveryDocumentURL or TrustBundle.URI uses an IP address
	DiscoveryDocumentURL string             `yaml:"discoveryDocumentURL"` // optional; if set, must be a valid absolute http(s) URL
	CacheInterval        uint32             `yaml:"cacheInterval"`        // in seconds; defaults to 60 when 0
	TrustAnchorPath      string             `yaml:"trustAnchorPath"`      // required if DiscoveryDocumentURL or TrustBundle.URI uses a domain name
	TrustBundle          *TrustBundleConfig `yaml:"trustBundle"`          // required; StaticPath must always be set, URI is optional but must be a valid absolute http(s) URL if set
}

type DeviceOnboardState string

const (
	DeviceOnboardStateOnboardInProgress DeviceOnboardState = "IN-PROGRESS"
	DeviceOnboardStateOnboarded         DeviceOnboardState = "ONBOARDED"
	DeviceOnboardStateOnboardFailed     DeviceOnboardState = "FAILED"
)

// Config struct
type Config struct {
	Logging               LoggingConfig                        `yaml:"logging"               validate:"required"`
	Database              DatabaseConfig                       `yaml:"database"              validate:"required"`
	MIAF                  MIAFConfig                           `yaml:"miaf"                  validate:"required"`
	Wfm                   WFMConfig                            `yaml:"wfm"                   validate:"required"`
	StateSeeking          StateSeekingConfig                   `yaml:"stateSeeking"          validate:"required"`
	Bundle                BundleConfig                         `yaml:"bundle"` // optional; defaults are used when omitted
	WorkloadTargetProfile WorkloadTargetProfileDiscoveryConfig `yaml:"workloadTargetProfile" validate:"required"`
	Runtimes              []RuntimeInfo                        `yaml:"runtimes"              validate:"required"`
}

type DatabaseConfig struct {
	DataDir string `yaml:"dataDir" validate:"required"`
}

type StateSeekingConfig struct {
	Interval uint16 `yaml:"interval" validate:"required"`
}

const (
	DefaultBundleDeploymentThreshold = 5
	DefaultBundleSizeThresholdMB     = 50
)

type BundleConfig struct {
	DeploymentThreshold int `yaml:"deploymentThreshold"`
	SizeThresholdMB     int `yaml:"sizeThresholdMB"`
}

type WFMConfig struct {
	SbiURL string `yaml:"sbiUrl" validate:"required"`
}

type WorkloadTargetProfileDiscoveryConfig struct {
	ReadFromFile string `yaml:"readFromFile" validate:"required"`
}

type LoggingConfig struct {
	Level string `yaml:"level" validate:"required"`
}

type KubernetesConfig struct {
	KubeconfigPath string `yaml:"kubeconfigPath" validate:"required"`
}

type TLSConfig struct {
	CacertPath *string `yaml:"cacertPath" validate:"required"`
	CertPath   *string `yaml:"certPath"   validate:"required"`
	KeyPath    *string `yaml:"keyPath"    validate:"required"`
}

type DockerConfig struct {
	Url                 string     `yaml:"url"                 validator:"url"`
	TLS                 *TLSConfig `yaml:"tls"`
	TLSSkipVerification *bool      `yaml:"tlsSkipVerification"`
}

type RuntimeInfo struct {
	Type       string            `yaml:"type"                 validate:"required"`
	Kubernetes *KubernetesConfig `yaml:"kubernetes,omitempty"`
	Docker     *DockerConfig     `yaml:"docker,omitempty"`
}

type WorkloadTargetProfile struct {
	WorkloadTargetId string `json:"workloadTargetId"`
	sbi.Profile
}

func LoadConfig(configPath string) (*Config, error) {
	data, err := os.ReadFile(filepath.Clean(configPath))
	if err != nil {
		return nil, fmt.Errorf("failed to read config file: %w", err)
	}

	var config Config
	if err := yaml.Unmarshal(data, &config); err != nil {
		return nil, fmt.Errorf("failed to parse config: %w", err)
	}

	return &config, validateConfig(&config)
}

func LoadWorkloadTargetProfile(workloadTargetProfilePath string) (*WorkloadTargetProfile, error) {
	data, err := os.ReadFile(filepath.Clean(workloadTargetProfilePath))
	if err != nil {
		return nil, fmt.Errorf("failed to read workloadTarget profile file: %w", err)
	}

	var dp WorkloadTargetProfile
	if err := json.Unmarshal(data, &dp); err != nil {
		return nil, fmt.Errorf("failed to parse workloadTarget profile: %w", err)
	}

	return &dp, nil
}

// validateConfig validates the configuration
func validateConfig(config *Config) error {
	v := validator.New()
	if err := v.Struct(config); err != nil {
		return fmt.Errorf("invalid configuration: %w", err)
	}

	if config.Database.DataDir == "" {
		return errors.New("database.dataDir is required in configuration")
	}

	if config.Logging.Level == "" {
		return fmt.Errorf("logging.level is required in configuration")
	}

	if err := validateMIAFConfig(&config.MIAF); err != nil {
		return err
	}

	if config.Wfm.SbiURL == "" {
		return fmt.Errorf("wfm.sbiUrl is required in configuration")
	}

	if len(config.Runtimes) == 0 {
		return fmt.Errorf("there are no runtimes defined in agent configuration")
	}

	if config.WorkloadTargetProfile.ReadFromFile == "" {
		return fmt.Errorf("workloadTargetProfile.readFromFile is required in configuration")
	}

	if config.MIAF.MIS.CacheInterval == 0 {
		config.MIAF.MIS.CacheInterval = 60
	}

	if config.Bundle.DeploymentThreshold <= 0 {
		config.Bundle.DeploymentThreshold = DefaultBundleDeploymentThreshold
	}

	if config.Bundle.SizeThresholdMB <= 0 {
		config.Bundle.SizeThresholdMB = DefaultBundleSizeThresholdMB
	}

	return nil
}

// validateMIAFConfig validates the MIAF configuration.
func validateMIAFConfig(m *MIAFConfig) error {
	// Rule 1: X.509 identity paths must be present and non-empty.
	if strings.TrimSpace(m.X509.SVIDWithIntermediatePath) == "" {
		return errors.New("miaf.x509.svidWithIntermediatePath is required in configuration")
	}
	if strings.TrimSpace(m.X509.KeyPath) == "" {
		return errors.New("miaf.x509.keyPath is required in configuration")
	}

	// Rule 2: optional URLs, but if present they must be complete, valid URLs.
	type urlField struct {
		name  string
		value string
	}
	var urlFields []urlField
	if m.MIS.DiscoveryDocumentURL != "" {
		urlFields = append(
			urlFields,
			urlField{"miaf.mis.discoveryDocumentURL", m.MIS.DiscoveryDocumentURL},
		)
	}
	if m.MIS.TrustBundle != nil && m.MIS.TrustBundle.URI != "" {
		urlFields = append(urlFields, urlField{"miaf.mis.trustBundle.uri", m.MIS.TrustBundle.URI})
	}

	// Rule 3: if either URL is present, a trust anchor must be configured.
	// IP-based hosts require trustPins; domain-based hosts require trustAnchorPath.
	hasTrustPins := len(m.MIS.TrustPins) > 0
	hasTrustAnchorPath := strings.TrimSpace(m.MIS.TrustAnchorPath) != ""

	for _, f := range urlFields {
		u, err := url.Parse(f.value)
		if err != nil || !u.IsAbs() || (u.Scheme != "https") ||
			u.Hostname() == "" {
			return fmt.Errorf("%s must be a valid absolute URL, got %q", f.name, f.value)
		}

		if net.ParseIP(u.Hostname()) != nil {
			if !hasTrustPins {
				return fmt.Errorf(
					"%s uses an IP address, so miaf.mis.trustPins must be configured",
					f.name,
				)
			}
		} else if !hasTrustAnchorPath {
			return fmt.Errorf(
				"%s uses a domain name, so miaf.mis.trustAnchorPath must be configured",
				f.name,
			)
		}
	}

	// Rule 4: trustBundle.staticPath must always be present and non-empty.
	if m.MIS.TrustBundle == nil || strings.TrimSpace(m.MIS.TrustBundle.StaticPath) == "" {
		return errors.New("miaf.mis.trustBundle.staticPath must always be configured")
	}

	return nil
}

// ToMIAFInput converts a MIAFConfig (from the types package) into a miaf.MIAFInput
// suitable for use with miaf.ParseMIAFConfig.
//
// This adapter exists so that the miaf package remains independent of the types
// package — only the wiring layer (e.g. main or a factory) needs to import both.
func (c *MIAFConfig) ToMIAFInput() miafParser.MIAFInput {
	input := miafParser.MIAFInput{
		X509: miafParser.MIAFx509Input{
			SVIDWithIntermediatePath: c.X509.SVIDWithIntermediatePath,
			KeyPath:                  c.X509.KeyPath,
		},
		MIS: miafParser.MISInput{
			DiscoveryDocumentURL: c.MIS.DiscoveryDocumentURL,
			TrustAnchorPath:      c.MIS.TrustAnchorPath,
			TrustPins:            c.MIS.TrustPins,
		},
	}

	if c.MIS.TrustBundle != nil {
		input.MIS.TrustBundle = &miafParser.TrustBundleInput{
			URI:        c.MIS.TrustBundle.URI,
			StaticPath: c.MIS.TrustBundle.StaticPath,
		}
	}

	return input
}

// KeyRef describes where the private key used for signing can be found.
type KeyRef struct {
	Path string `yaml:"path"` // for type=file
}

type PKCS11Config struct {
	Library string `yaml:"library,omitempty"`
	Token   string `yaml:"token,omitempty"`
	Label   string `yaml:"label,omitempty"`
	PinRef  string `yaml:"pinRef,omitempty"` // reference to secret storage; do not store PIN raw
}

type TPMConfig struct {
	KeyHandle string `yaml:"keyHandle,omitempty"`
}

type KMSConfig struct {
	Provider string `yaml:"provider,omitempty"` // e.g., aws|gcp|azure
	KeyID    string `yaml:"keyId,omitempty"`
}
