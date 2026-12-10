package operations

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/margo/sandbox/mis/pkg/conf"
)

func newTestOperation(trustDomain, trustBundleURI, advertisedAddress string) *Operation {
	return New(&conf.Config{
		TrustDomain:    trustDomain,
		TrustBundleURI: trustBundleURI,
		CA:             &conf.CAConfig{},
		HTTPS: &conf.HTTPSConfig{
			AdvertisedAddress: advertisedAddress,
			Addr:              ":9443",
		},
	}, nil).(*Operation)
}

func TestGetDiscoveryDocument(t *testing.T) {
	tests := []struct {
		name            string
		trustDomain     string
		trustBundleURI  string
		advertisedAddr  string
		isValidIP       bool
		wantTrustBundle string
	}{
		{
			name:            "hostname mode uses mis subdomain of trust domain",
			trustDomain:     "example.com",
			trustBundleURI:  "bundle",
			advertisedAddr:  "10.0.0.1:8443",
			isValidIP:       false,
			wantTrustBundle: "https://mis.example.com:9443/bundle",
		},
		{
			name:            "valid IP mode uses advertised address",
			trustDomain:     "example.com",
			trustBundleURI:  "bundle",
			advertisedAddr:  "10.0.0.1:8443",
			isValidIP:       true,
			wantTrustBundle: "https://10.0.0.1:8443/bundle",
		},
		{
			name:            "leading and trailing slashes in bundle URI are trimmed",
			trustDomain:     "example.com",
			trustBundleURI:  "/well-known/bundle/",
			advertisedAddr:  "10.0.0.1:8443",
			isValidIP:       false,
			wantTrustBundle: "https://mis.example.com:9443/well-known/bundle",
		},
		{
			name:            "slashes trimmed in valid IP mode",
			trustDomain:     "example.com",
			trustBundleURI:  "//bundle//",
			advertisedAddr:  "10.0.0.1:8443",
			isValidIP:       true,
			wantTrustBundle: "https://10.0.0.1:8443/bundle",
		},
		{
			name:            "empty bundle URI yields trailing slash",
			trustDomain:     "example.com",
			trustBundleURI:  "",
			advertisedAddr:  "10.0.0.1:8443",
			isValidIP:       false,
			wantTrustBundle: "https://mis.example.com:9443/",
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			op := newTestOperation(tt.trustDomain, tt.trustBundleURI, tt.advertisedAddr)

			doc := op.GetDiscoveryDocument(tt.isValidIP)

			require.NotNil(t, doc)
			assert.Equal(t, tt.wantTrustBundle, doc.TrustBundleUri)
			assert.Equal(t, tt.trustDomain, doc.TrustDomain)
		})
	}
}
