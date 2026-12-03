//go:build !no_zerotier

package core

import (
	"errors"
	"fmt"

	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	ZT "github.com/metacubex/zerotier-go"
)

var zeroTierVpnActive bool // guarded by configMu

func init() {
	outbound.ClashTierZeroTierRoutesChangedHook = func() {
		sendMessage(ZeroTierRoutesChangedMessage, nil)
	}
}

func managedZeroTier() *outbound.ZeroTier {
	for _, proxy := range tunnel.ProxiesSnapshot() {
		if z := outbound.ClashTierZeroTier(proxy.Adapter()); z != nil {
			return z
		}
	}
	return nil
}

func retireManagedZeroTier() {
	if z := managedZeroTier(); z != nil {
		_ = z.Close()
	}
}

func activateManagedZeroTier() {
	if !zeroTierVpnActive {
		return
	}
	z := managedZeroTier()
	if z == nil || z.ProxyInfo().DialerProxy == "REJECT" {
		return
	}
	z.Activate()
	safeGo("start ZeroTier", func() {
		if err := z.Start(); err != nil {
			log.Warnln("[ZeroTier] start: %v", err)
		}
	})
}

func setZeroTierVpnActive(active bool) {
	zeroTierVpnActive = active
	if active {
		activateManagedZeroTier()
	} else if z := managedZeroTier(); z != nil {
		z.Deactivate()
	}
}

func resetManagedZeroTier() {
	configMu.Lock()
	defer configMu.Unlock()
	if zeroTierVpnActive {
		setZeroTierVpnActive(false)
		setZeroTierVpnActive(true)
	}
}

func handleZeroTierStatus() any {
	if z := managedZeroTier(); z != nil {
		return z.Status()
	}
	return nil
}

func handleZeroTierValidate(params zeroTierValidationParams) error {
	if _, err := ZT.ParseNetworkID(params.NetworkID); err != nil {
		return &MethodError{Code: "invalid_zerotier_network", Message: err.Error()}
	}
	if len(params.Planet) > 64<<10 {
		return invalidPlanet(errors.New("file is larger than 64 KiB"))
	}
	if params.Planet != nil {
		if _, err := ZT.ParsePlanet(params.Planet); err != nil {
			return invalidPlanet(err)
		}
	}
	return nil
}

func invalidPlanet(err error) *MethodError {
	return &MethodError{Code: "invalid_zerotier_planet", Message: fmt.Sprintf("invalid ZeroTier planet: %v", err)}
}
