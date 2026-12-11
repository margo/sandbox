package matcher

import (
	"fmt"

	"github.com/margo/sandbox/standard/generatedCode/wfm/sbi"
)

// New creates and returns a new MatcherIface instance.
func New() MatcherIface {
	return &deviceMatcher{}
}

type deviceMatcher struct{}

// IsTargetEligible evaluates a single device profile against:
// 1. Equivalent of an Exists expression of deploymentKey against the profile's characteristics
// 2. Application placement constraints groups (OR across groups, AND within each group's matchExpressions).
func (m *deviceMatcher) IsTargetEligible(
	profile *sbi.Profile,
	deploymentKey string,
	placementConstraints *[]sbi.PlacementConstraints,
) (bool, string, error) {
	if profile == nil {
		return false, "device profile is nil", nil
	}

	if deploymentKey == "" {
		return false, "deployment profile key is required", nil
	}

	// 1. Evaluate the equivalent of an Exists expression for the deployment profile key
	// against the target's reported characteristics (no white- or black-box filtering).
	ok, reason, err := m.evaluateSingleMatchExpression(profile, &sbi.MatchExpression{
		Key:      deploymentKey,
		Operator: sbi.MatchExpressionOperatorExists,
	})
	if err != nil {
		return false, "", err
	}
	if !ok {
		return false, reason, nil
	}

	// 2. If no placement constraints defined, device is eligible
	if placementConstraints == nil || len(*placementConstraints) == 0 {
		return true, "", nil
	}

	// 3. Evaluate placement constraints groups (OR logic across groups, AND logic within each group)
	var lastReason string
	for _, group := range *placementConstraints {
		allPassed := true
		for _, expr := range group.MatchExpressions {
			ok, reason, err := m.evaluateSingleMatchExpression(profile, &expr)
			if err != nil {
				return false, "", err
			}
			if !ok {
				allPassed = false
				lastReason = reason
				break
			}
		}
		if allPassed {
			return true, "", nil
		}
	}

	return false, lastReason, nil
}

// findCharacteristic returns the characteristic with the given key, or nil if not found.
func findCharacteristic(profile *sbi.Profile, key string) *sbi.Characteristic {
	for i := range profile.Characteristics {
		if profile.Characteristics[i].Key == key {
			return &profile.Characteristics[i]
		}
	}
	return nil
}

// evaluateSingleMatchExpression evaluates one MatchExpression against a device profile.
func (m *deviceMatcher) evaluateSingleMatchExpression(
	profile *sbi.Profile,
	me *sbi.MatchExpression,
) (bool, string, error) {
	char := findCharacteristic(profile, me.Key)
	charFound := (char != nil)

	// When property is omitted (nil or empty), test characteristic key presence
	if me.Property == nil || *me.Property == "" {
		propDesc := fmt.Sprintf("characteristic key %q", me.Key)
		switch me.Operator {
		case sbi.MatchExpressionOperatorExists:
			ok, reason := evaluateExists(charFound, me.Values, propDesc)
			return ok, reason, nil
		case sbi.MatchExpressionOperatorDoesNotExist:
			ok, reason := evaluateDoesNotExist(charFound, me.Values, propDesc)
			return ok, reason, nil
		default:
			return false, fmt.Sprintf(
				"property pointer is required for operator %s (key %q)",
				me.Operator,
				me.Key,
			), nil
		}
	}

	pointer := *me.Property
	propDesc := fmt.Sprintf("characteristic %q property %q", me.Key, pointer)

	// If characteristic key is absent from the profile
	if !charFound {
		switch me.Operator {
		case sbi.MatchExpressionOperatorDoesNotExist:
			// Characteristic key is absent, so property is also absent
			ok, reason := evaluateDoesNotExist(false, me.Values, propDesc)
			return ok, reason, nil
		default:
			return false, fmt.Sprintf(
				"characteristic key %q not found in workload target profile",
				me.Key,
			), nil
		}
	}

	// Normalize properties bag for uniform JSON traversal
	normProps, err := normalizeJSON(char.Properties)
	if err != nil {
		return false, "", fmt.Errorf(
			"failed to process properties for characteristic %q: %w",
			me.Key,
			err,
		)
	}

	// Resolve RFC 6901 JSON Pointer relative to properties
	resolved, exists, err := resolvePointer(normProps, pointer)
	if err != nil {
		return false, "", fmt.Errorf(
			"invalid property pointer %q for characteristic %q: %w",
			pointer,
			me.Key,
			err,
		)
	}

	switch me.Operator {
	case sbi.MatchExpressionOperatorExists:
		ok, reason := evaluateExists(exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorDoesNotExist:
		ok, reason := evaluateDoesNotExist(exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorIn:
		ok, reason := evaluateIn(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorNotIn:
		ok, reason := evaluateNotIn(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorGt:
		ok, reason := evaluateGt(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorGtEq:
		ok, reason := evaluateGtEq(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorLt:
		ok, reason := evaluateLt(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorLtEq:
		ok, reason := evaluateLtEq(resolved, exists, me.Values, propDesc)
		return ok, reason, nil
	case sbi.MatchExpressionOperatorContainsAll:
		return evaluateContainsAll(resolved, exists, me, propDesc)
	case sbi.MatchExpressionOperatorContainsAny:
		return evaluateContainsAny(resolved, exists, me, propDesc)
	default:
		return false, "", fmt.Errorf("unknown or unsupported operator %s", me.Operator)
	}
}
