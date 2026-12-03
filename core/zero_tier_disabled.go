//go:build no_zerotier

package core

import "errors"

func retireManagedZeroTier()    {}
func activateManagedZeroTier()  {}
func setZeroTierVpnActive(bool) {}
func resetManagedZeroTier()     {}
func handleZeroTierStatus() any { return nil }

func handleZeroTierValidate(zeroTierValidationParams) error {
	return errors.New("ZeroTier is disabled in this build")
}
