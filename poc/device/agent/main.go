// agent.go - Updated version
package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/base64"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"strings"
	"syscall"
	"time"

	"github.com/margo/sandbox/poc/device/agent/database"
	"github.com/margo/sandbox/poc/device/agent/operation"
	"github.com/margo/sandbox/poc/device/agent/types"
	wfm "github.com/margo/sandbox/poc/wfm/cli"
	"github.com/margo/sandbox/shared-lib/mis/mtls"
	mp "github.com/margo/sandbox/shared-lib/mis/parser" // miaf config parser
	"github.com/margo/sandbox/shared-lib/mis/validators"
	"github.com/margo/sandbox/shared-lib/workloads"
	"github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
	"go.uber.org/zap"
)

// 1. Device onboarding on wfm
// 2. Device capabilities reporting to the wfm
// 3. State seeking/syncing with wfm
// 4. Deployment status updates to the wfm
type Agent struct {
	log            *zap.SugaredLogger
	auth           *DeviceClientSettings
	capabilities   *sbi.DeviceCapabilitiesManifest
	config         types.Config
	database       database.DatabaseIfc
	syncer         StateSyncerIfc
	deployer       DeploymentManagerIfc
	monitor        DeploymentMonitorIfc
	statusReporter StatusReporterIfc
	tbCacher       TrustBundleCacherIfc
	afWatcher      AuthFileWatcherIfc
}

var applicationDir = "opt/margo/applications" // default application directory

// DeviceId pattern as defined in Margo Spec
var validDeviceIdPattern = regexp.MustCompile(`^[A-Za-z0-9._~-]+(\/[A-Za-z0-9._~-]+)*$`)

func NewAgent(configPath string) (*Agent, error) {
	logger, _ := zap.NewDevelopment()
	log := logger.Sugar()

	// Load configuration
	cfg, err := types.LoadConfig(configPath)
	if err != nil {
		return nil, err
	}
	log.Debugw("printing database location from config", "dbDir", cfg.Database.DataDir)

	// Create database
	db := database.NewDatabase(cfg.Database.DataDir, log)

	capabilities, err := types.LoadCapabilities(cfg.Capabilities.ReadFromFile)
	if err != nil {
		log.Errorw(
			"failed to load the capabilities file, cannot proceed",
			"err",
			err.Error(),
		)
		return nil, err
	}

	if !validDeviceIdPattern.MatchString(capabilities.Properties.Id) {
		return nil, fmt.Errorf(
			"configured deviceId %s does not match the pattern %s defined in spec, please correct it to proceed",
			capabilities.Properties.Id,
			validDeviceIdPattern.String(),
		)
	}

	opts := []Option{}
	var helmClient *workloads.HelmClient
	var composeClient *operation.DockerComposeClient
	for _, runtime := range cfg.Runtimes {
		if runtime.Kubernetes != nil {
			// Create Helm client
			helmClient, err = workloads.NewHelmClient(runtime.Kubernetes.KubeconfigPath)
			if err != nil {
				return nil, err
			}
			opts = append(opts, WithEnableHelmDeployment())
		}

		if runtime.Docker != nil {
			// Create docker compose client
			composeClient, err = operation.NewDockerComposeClient(
				operation.DockerConnectivityParams{
					ViaSocket: &operation.DockerSocketParams{
						SocketPath: runtime.Docker.Url,
					},
				},
				applicationDir,
			)
			if err != nil {
				return nil, err
			}
			opts = append(opts, WithEnableComposeDeployment())
		}
	}
	if helmClient == nil && composeClient == nil {
		return nil, fmt.Errorf(
			"neither kubernetes nor docker runtime objects were able to be attached, please check info if you have misplaced their settings",
		)
	}

	// adding MIAF configuration in database
	opts = append(opts, WithMIAFConfig(cfg.MIAF))

	// This validates disk parameters (SVID, Key, CA etc) as well.
	pmc, err := mp.ParseMIAFConfig(cfg.MIAF.ToMIAFInput(), validators.PrincipalWFMClient)
	if err != nil {
		log.Errorw(
			"failed to parse MIAF config",
			"err",
			err.Error(),
		)
		return nil, fmt.Errorf("failed to parse miaf config, err : %w", err)
	}

	// Validate Authorized spiffe Ids here
	for _, spid := range pmc.AuthorizedSPIFFEIDs {
		// Authorization list for device-agent will contain SPIFFE IDs of WFMs, hence using principal WFM here.
		err := validators.ValidateSpiffeID(spid, validators.PrincipalWFM)
		if err != nil {
			log.Errorw(
				"spiffe id is invalid ",
				"spiffeId",
				spid,
				"err",
				err.Error(),
			)
			return nil, fmt.Errorf("failed to parse miaf config, err : %w", err)
		}
	}

	// parsed & validated MIAF Configuration (with certificates etc) added to database
	opts = append(opts, WithParsedMIAFConfig(pmc))

	// Prepare request editors (e.g., request signer) for WFM client
	clientOptions := []wfm.HTTPApiClientOptions{}

	// Create WFM client using configured URL
	wfmUrl := cfg.Wfm.SbiURL

	mTlsVerifierOpt := mTLSVerifier(pmc.X509.CertPEM, pmc.X509.KeyPEM, &mtls.VerifierConfig{
		GetOwnTrustDomain: func() string {
			v, _ := db.GetTrustDomain()
			return v
		},
		GetTrustBundleBytes: func() []byte {
			v, _ := db.GetTrustBundle()
			return v
		},
		GetClientAllowList: db.GetAuthorizedWFMs,
	})

	clientOptions = append(
		clientOptions,
		mTlsVerifierOpt,
		sbi.WithRequestEditorFn(PreflightLogger(100, log)),
	)

	wfmClient, err := wfm.NewSbiHTTPClient(wfmUrl, capabilities.Properties.Id, clientOptions...)
	if err != nil {
		return nil, fmt.Errorf("failed to create WFM client: %w", err)
	}

	var deviceSettings *DeviceClientSettings
	deviceSettings, err = NewDeviceSettings(wfmClient, db, log, opts...)
	if err != nil {
		return nil, fmt.Errorf("failed to initialize device settings: %w", err)
	}

	log.Infow(
		"Device details",
		"deviceId", capabilities.Properties.Id,
		"supportedDeploymentTypes", deviceSettings.supportedDeploymentTypes,
		"supportedRuntimes", deviceSettings.supportedRuntimes,
	)

	// Create components
	deployer := NewDeploymentManager(db, capabilities, helmClient, composeClient, log)
	monitor := NewDeploymentMonitor(db, capabilities, helmClient, composeClient, log)
	syncer := NewStateSyncer(
		db,
		wfmClient,
		cfg.StateSeeking.Interval,
		cfg.Bundle,
		log,
	)
	statusReporter := NewStatusReporter(db, wfmClient, log)
	tbCacher := NewTrustBundleCacher(db, cfg.MIAF.MIS.CacheInterval, log)
	afWatcher := NewAuthFileWatcher(cfg.MIAF.AuthzPath, db, log)

	return &Agent{
		database:       db,
		syncer:         syncer,
		deployer:       deployer,
		monitor:        monitor,
		auth:           deviceSettings,
		statusReporter: statusReporter,
		log:            log,
		config:         *cfg,
		capabilities:   capabilities,
		tbCacher:       tbCacher,
		afWatcher:      afWatcher,
	}, nil
}

func (a *Agent) Start() error {
	a.log.Info("Starting Workload Fleet Management Client")

	err := a.tbCacher.Start()
	if err != nil {
		return err
	}

	err = a.afWatcher.Start()
	if err != nil {
		return err
	}

	td, err := a.database.GetTrustDomain()
	if err != nil {
		return fmt.Errorf("trustdomain not found, cannot proceed. err: %w", err)
	}
	// * Extract SPIFFE ID from Certificate & Validate it against trust domain
	c, _, err := a.database.GetSVID()
	if err != nil {
		return fmt.Errorf("SVID not found, cannot proceed. err: %w", err)
	}
	sid, err := mp.ParseSpiffeIdFromX509Svid(c)
	if err != nil {
		return fmt.Errorf("failed to obtain spiffeid from certificate, err: %w", err)
	}

	if err := validators.ValidateSpiffeIDWithTrustDomain(
		sid,
		td,
		validators.PrincipalWFMClient,
	); err != nil {
		return fmt.Errorf("validation failed for device-agent Spiffe Id, err: %w", err)
	}

	a.database.SetSpiffeId(sid)

	// * Validate Certificate against TrustBundle
	tb, err := a.database.GetTrustBundle()
	if err != nil {
		return fmt.Errorf("trustbundle not found, cannot proceed. err: %w", err)
	}
	if ok, err := validators.ValidateX509SVIDAgainstTrustBundle(c, tb); !ok {
		return fmt.Errorf("svid validation failed against trustbundle, err: %w", err)
	}

	authzIds := a.database.GetAuthorizedWFMs()

	// * Validate Authorized SPIFFE IDs against trust domain
	for _, aid := range authzIds {
		// principal will be WFM as these spiffeIDs belong to WFMs.
		if err := validators.ValidateSpiffeIDWithTrustDomain(
			aid,
			td,
			validators.PrincipalWFM,
		); err != nil {
			return fmt.Errorf("authorized wfm spiffe id validation failed, err:%w", err)
		}
	}

	// 2. Report capabilities until done successfully. Only then start rest of the flows
	for {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		err := a.auth.ReportCapabilities(ctx, *a.capabilities)
		if err == nil {
			// capabilities reported successfully. Break from this loop.
			break
		}
		a.log.Errorw(
			"failed to report the capabilities, will try again in 5 seconds",
			"err",
			err.Error(),
		)
		time.Sleep(5 * time.Second)
	}

	// 3. Start all components
	a.statusReporter.Start()
	a.deployer.Start()
	a.monitor.Start()
	a.syncer.Start()

	a.log.Infow(
		"Workload Fleet Management Client started successfully",
		"capabilitiesFile", a.config.Capabilities.ReadFromFile,
		"stateSeekingInterval", a.config.StateSeeking.Interval,
		"bundleDeploymentThreshold", a.config.Bundle.DeploymentThreshold,
		"bundleSizeThresholdMB", a.config.Bundle.SizeThresholdMB,
		"trustBundleRefreshInterval", "", // Enter here --
		"sbiUrl", a.config.Wfm.SbiURL,
	)
	return nil
}

func (a *Agent) Stop() error {
	a.log.Info("Stopping Workload Fleet Management Client")
	a.tbCacher.Stop()
	a.syncer.Stop()
	a.deployer.Stop()
	a.monitor.Stop()
	a.statusReporter.Stop()
	a.afWatcher.Stop()
	a.database.TriggerDataPersist()

	a.log.Info("Workload Fleet Management Client stopped")
	return nil
}

func main() {
	// Define command-line flags
	configPath := flag.String(
		"config",
		"poc/device/agent/config/config.yaml", // default value
		"Path to the YAML configuration file for the Margo device agent",
	)
	flag.Usage = func() {
		fmt.Fprintf(os.Stderr, "Usage: %s [options]\n", os.Args[0])
		fmt.Fprintf(os.Stderr, "\nMargo Device Workload Fleet Management Client\n\n")
		fmt.Fprintf(os.Stderr, "Options:\n")
		flag.PrintDefaults()
	}

	flag.Parse()

	if configPath == nil {
		log.Fatal("--config is mandatory command line argument")
	}

	agent, err := NewAgent(*configPath)
	if err != nil {
		log.Fatal(err)
	}

	if err := agent.Start(); err != nil {
		log.Fatal(err)
	}

	// Wait for shutdown signal
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)
	<-sigChan

	if err := agent.Stop(); err != nil {
		log.Println("error occured while stopping the agent", err)
	}
	log.Println("agent stopped successfully!")
}

// PreflightLogger returns a RequestEditorFn that logs method, URL, headers (redacted)
// and a truncated preview of the request body. It restores req.Body so the request
// remains intact for other editors (e.g. signing) and for sending.
func PreflightLogger(
	maxPreviewBytes int,
	logger *zap.SugaredLogger,
) func(ctx context.Context, req *http.Request) error {
	// headers we always redact
	allow := map[string]struct{}{
		"content-type":     {},
		"content-length":   {},
		"accept":           {},
		"accept-encoding":  {},
		"user-agent":       {},
		"x-request-id":     {},
		"x-correlation-id": {},
		"if-none-match":    {},
	}

	isTextLike := func(ct string) bool {
		ct = strings.ToLower(ct)
		if strings.Contains(ct, "json") || strings.Contains(ct, "xml") ||
			strings.HasPrefix(ct, "text/") {
			return true
		}
		return false
	}

	return func(ctx context.Context, req *http.Request) error {
		// start-line
		method := req.Method
		urlStr := ""
		if req.URL != nil {
			sanitized := *req.URL
			if sanitized.RawQuery != "" {
				sanitized.RawQuery = "[REDACTED]"
			}
			urlStr = sanitized.String()
		}

		headers := make(map[string][]string, len(req.Header))
		for k, vv := range req.Header {
			if _, ok := allow[strings.ToLower(k)]; ok {
				headers[k] = vv
			} else {
				headers[k] = []string{"[REDACTED]"}
			}
		}

		// body preview logic:
		var preview string
		var truncated bool
		var bodyLen int64 = -1

		// If request has a GetBody factory, use it to sample body without consuming original
		if req.GetBody != nil {
			r, err := req.GetBody()
			if err == nil {
				defer r.Close()
				// read up to maxPreviewBytes+1 to detect truncation
				limited := io.LimitReader(r, int64(maxPreviewBytes)+1)
				b, _ := io.ReadAll(limited)
				bodyLen = int64(len(b))
				if len(b) > maxPreviewBytes {
					truncated = true
					b = b[:maxPreviewBytes]
				}
				if isTextLike(req.Header.Get("Content-Type")) {
					preview = string(b)
				} else {
					// try to detect small textual content, else base64
					if http.DetectContentType(b)[:4] == "text" ||
						strings.Contains(strings.ToLower(req.Header.Get("Content-Type")), "json") {
						preview = string(b)
					} else {
						preview = base64.StdEncoding.EncodeToString(b)
					}
				}
			}
		} else if req.Body != nil {
			// If ContentLength provided and very large, skip body capture to avoid OOM
			if req.ContentLength > 0 && req.ContentLength > int64(maxPreviewBytes*10) {
				// skip capturing large bodies when GetBody not available
				preview = "<body too large to capture; no GetBody available>"
			} else {
				// read full body into memory (be cautious here in production)
				bodyBytes, err := io.ReadAll(req.Body)
				if err != nil {
					preview = "<error reading body>"
					// Restore a closed body to prevent downstream failures (best-effort)
					req.Body = io.NopCloser(bytes.NewReader(nil))
				} else {
					bodyLen = int64(len(bodyBytes))
					// restore body for downstream editors/sender
					req.Body = io.NopCloser(bytes.NewReader(bodyBytes))

					// build preview (truncate if needed)
					b := bodyBytes
					if len(b) > maxPreviewBytes {
						truncated = true
						b = b[:maxPreviewBytes]
					}
					if isTextLike(req.Header.Get("Content-Type")) {
						preview = string(b)
					} else {
						// detect if it's actually textual
						detected := http.DetectContentType(b)
						if strings.HasPrefix(detected, "text/") ||
							strings.Contains(
								strings.ToLower(req.Header.Get("Content-Type")),
								"json",
							) {
							preview = string(b)
						} else {
							preview = base64.StdEncoding.EncodeToString(b)
						}
					}
				}
			}
		} else {
			preview = "<no body>"
			bodyLen = 0
		}

		// Log structured info
		fields := []interface{}{
			"method", method,
			"url", urlStr,
			"headers", headers,
			"body_preview", preview,
			"body_truncated", truncated,
			"body_len", bodyLen,
		}
		logger.Infow("Preflight-http-request", fields...)
		return nil
	}
}

func mTLSVerifier(cert []byte, key []byte, config *mtls.VerifierConfig) wfm.HTTPApiClientOptions {
	return func(client *sbi.Client) error {
		// Validate client
		if client == nil {
			return fmt.Errorf("client cannot be nil")
		}

		// Get certificates from DB and apply here
		pc, err := mp.CertificateFromBytes(cert, key)
		if err != nil {
			return fmt.Errorf("failed to parse certificate from bytes, err: %w", err)
		}

		// Create TLS config
		tlsConfig, err := mtls.NewMTLSClientConfig(pc, *config)
		if err != nil {
			return err
		}

		// Configure HTTP client with TLS
		return configureClientTLS(client, tlsConfig)
	}
}

// Helper function to configure client TLS
func configureClientTLS(client *sbi.Client, tlsConfig *tls.Config) error {
	httpClient, ok := client.Client.(*http.Client)
	if !ok {
		return fmt.Errorf("client.Client is not *http.Client, cannot configure TLS")
	}

	// Get or create transport
	// Keep Alives need to be disabled so that Authorized client verification happens everytime
	var transport *http.Transport
	if httpClient.Transport != nil {
		if existingTransport, ok := httpClient.Transport.(*http.Transport); ok {
			transport = existingTransport.Clone()
			transport.DisableKeepAlives = true
		} else {
			transport = &http.Transport{
				DisableKeepAlives: true,
			}
		}
	} else {
		transport = &http.Transport{
			DisableKeepAlives: true,
		}
	}

	// Configure TLS
	transport.TLSClientConfig = tlsConfig
	httpClient.Transport = transport

	return nil
}
