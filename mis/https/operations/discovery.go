package operations

import (
	"fmt"
	"strings"

	"github.com/margo/sandbox/mis/pkg/standard/generatedCode"
)

func (o *Operation) GetDiscoveryDocument(isValidIP bool) *generatedCode.DiscoveryDocument {

	finalHost := fmt.Sprintf("https://mis.%s:%s", o.trustDomain, o.addr)
	if isValidIP {
		finalHost = fmt.Sprintf("https://%s", o.advertisedAddress)
	}

	tbu := fmt.Sprintf(
		"%s/%s",
		finalHost,
		strings.Trim(o.trustBundleURI, "/"),
	)

	return &generatedCode.DiscoveryDocument{
		TrustBundleUri: tbu,
		TrustDomain:    o.trustDomain,
	}
}
