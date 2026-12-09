package conf

import (
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/margo/sandbox/mis/pkg/log"
	"github.com/margo/sandbox/mis/pkg/types"
)

type Config struct {
	TrustDomain    string       `json:"trustDomain"`
	RefreshHint    int64        `json:"refreshHint"`
	Log            *LogConfig   `json:"log"`
	TrustBundleURI string       `json:"trustBundleURI"`
	CA             *CAConfig    `json:"ca"`
	HTTPS          *HTTPSConfig `json:"https"`
	DefaultSVIDTTL int64        `json:"defaultSVIDTTL"`
}

type LogConfig struct {
	Level string `json:"level"`
}

type CAConfig struct {
	Cert string `json:"cert"`
	Key  string `json:"key"`
}

type HTTPSConfig struct {
	Addr              string `json:"addr"`
	AdvertisedAddress string `json:"advertisedAddress"`
	CA                string `json:"ca"`
	Cert              string `json:"cert"`
	Key               string `json:"key"`
}

func LoadConfig(path string) (*Config, error) {
	data, err := os.ReadFile(filepath.Clean(path))
	if err != nil {
		return nil, fmt.Errorf("error in reading config file, err : %s", err.Error())
	}

	var cfg Config
	if err := json.Unmarshal(data, &cfg); err != nil {
		return nil, fmt.Errorf("error in unmarshalling config, err : %s", err.Error())
	}

	err = validateConfig(&cfg)
	if err != nil {
		return nil, fmt.Errorf("invalid config: %s", err.Error())
	}

	return &cfg, nil
}

func fileExists(path string) bool {
	info, err := os.Stat(path)
	return err == nil && !info.IsDir()
}

func validateConfig(cfg *Config) error {
	var errs []error

	if cfg.RefreshHint < 0 {
		errs = append(errs, errors.New("refresh hint cannot be negative"))
	}

	// 1. trustDomain cannot be empty
	if cfg.TrustDomain == "" {
		errs = append(errs, errors.New("trustDomain cannot be empty"))
	}

	// 2. trustBundleURI default
	if cfg.TrustBundleURI == "" {
		cfg.TrustBundleURI = ".well-known/spiffe/bundle.json"
	}

	// 3. log.level default and validation
	if cfg.Log == nil {
		cfg.Log = &LogConfig{Level: "info"}
	} else if cfg.Log.Level == "" {
		cfg.Log.Level = "info"
	} else if _, ok := log.ValidLogLevels[cfg.Log.Level]; !ok {
		errs = append(
			errs,
			fmt.Errorf(
				"log.level %q is invalid: accepted values are error, warn, info, debug",
				cfg.Log.Level,
			),
		)
	}

	// 4 & 5. ca.cert and ca.key
	if cfg.CA == nil {
		errs = append(errs, errors.New("ca configuration is required"))
	} else {
		if cfg.CA.Cert == "" {
			errs = append(errs, errors.New("ca.cert cannot be empty"))
		} else if !fileExists(cfg.CA.Cert) {
			errs = append(errs, fmt.Errorf("ca.cert file does not exist: %s", cfg.CA.Cert))
		}

		if cfg.CA.Key == "" {
			errs = append(errs, errors.New("ca.key cannot be empty"))
		} else if !fileExists(cfg.CA.Key) {
			errs = append(errs, fmt.Errorf("ca.key file does not exist: %s", cfg.CA.Key))
		}
	}

	// 6. https.addr default
	if cfg.HTTPS == nil {
		errs = append(errs, errors.New("https configuration is required"))
	} else {
		if cfg.HTTPS.Addr == "" {
			cfg.HTTPS.Addr = ":8443"
		}

		// If advertised address is not missing, validate it.
		if cfg.HTTPS.AdvertisedAddress != "" {
			if err := validateAdvertisedAddress(cfg.HTTPS.AdvertisedAddress); err != nil {
				errs = append(errs, err)
			}
		}

		// 7. https.ca, https.cert, https.key
		if cfg.HTTPS.CA == "" {
			errs = append(errs, errors.New("https.ca cannot be empty"))
		} else if !fileExists(cfg.HTTPS.CA) {
			errs = append(errs, fmt.Errorf("https.ca file does not exist: %s", cfg.HTTPS.CA))
		}

		if cfg.HTTPS.Cert == "" {
			errs = append(errs, errors.New("https.cert cannot be empty"))
		} else if !fileExists(cfg.HTTPS.Cert) {
			errs = append(errs, fmt.Errorf("https.cert file does not exist: %s", cfg.HTTPS.Cert))
		}

		if cfg.HTTPS.Key == "" {
			errs = append(errs, errors.New("https.key cannot be empty"))
		} else if !fileExists(cfg.HTTPS.Key) {
			errs = append(errs, fmt.Errorf("https.key file does not exist: %s", cfg.HTTPS.Key))
		}
	}

	if cfg.DefaultSVIDTTL <= 0 {
		cfg.DefaultSVIDTTL = types.DefaultTTL // 7 Days
	}

	return errors.Join(errs...)
}

func validateAdvertisedAddress(addr string) error {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		// No port present: the value must be a bare IPv4 address.
		host = addr
		port = ""
	} else if port == "" {
		// Trailing colon with no port number.
		return fmt.Errorf("https.advertisedAddress %q has an invalid port", addr)
	}

	ip := net.ParseIP(host)
	if ip == nil || ip.To4() == nil || strings.Contains(host, ":") {
		return fmt.Errorf("https.advertisedAddress %q must be an IPv4 address or IPv4:PORT", addr)
	}

	if port != "" {
		p, err := strconv.Atoi(port)
		if err != nil || p < 1 || p > 65535 {
			return fmt.Errorf("https.advertisedAddress %q has an invalid port", addr)
		}
	}

	return nil
}
