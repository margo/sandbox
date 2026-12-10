package operations

import (
	"fmt"
	"strings"

	"github.com/margo/sandbox/mis/pkg/standard/generatedCode"
)

func (o *Operation) GetDiscoveryDocument(isValidIP bool) *generatedCode.DiscoveryDocument {

	// break o.addr at :, to extract port, and then use it.
	addrSplit := strings.Split(o.addr, ":")
	port := addrSplit[1] // as o.addr is already validated initially, it is safe to assume 2nd element as port number here.

	finalHost := fmt.Sprintf("https://mis.%s:%s", o.trustDomain, port)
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
