//go:build !no_zerotier

package core

import (
	"errors"
	"path/filepath"
	"testing"

	"github.com/metacubex/mihomo/adapter/outbound"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
)

const testZeroTierNetwork = "ab0123456789cdef"

func TestProfileOverlayKeepsZeroTierOutOfAutomaticGroups(t *testing.T) {
	home := withSpillHome(t, responseSpillThreshold)
	path := writeBaseProfile(t, `proxies:
  - {name: Internet, type: direct}
proxy-groups:
  - {name: Auto, type: select, include-all-proxies: true}
rules: ["IP-CIDR,10.0.0.0/8,DIRECT,no-resolve", "MATCH,Auto"]
`)
	base, err := handleGetProfileBase(PathParams{Path: path})
	if err != nil {
		t.Fatal(err)
	}
	overlay := overlayOf(t, base, []string{
		"IP-CIDR,10.20.30.0/24,Tier,no-resolve",
		"IP-CIDR,10.40.50.0/24,Tier,no-resolve",
	}, map[string]any{
		"proxies": []map[string]any{{
			"name": "Tier", "type": "zerotier", "network": testZeroTierNetwork,
			"x-clashtier-managed": true,
		}},
	})
	cfg, err := loadConfigWithBase(&SetupBase{Path: path, Overlay: overlay}, filepath.Join(home, "config.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	z := outbound.ClashTierZeroTier(cfg.Proxies["Tier"].Adapter())
	if z == nil {
		t.Fatal("managed ZeroTier adapter was lost in the merge")
	}
	t.Cleanup(func() { _ = z.Close() })
	if got := z.Status(); got.NetworkID != testZeroTierNetwork || got.State != "waiting-vpn" {
		t.Errorf("unexpected idle status: %+v", got)
	}
	if got := ruleStrings(cfg); len(got) != 4 || cfg.Rules[0].Adapter() != "Tier" || cfg.Rules[1].Adapter() != "Tier" {
		t.Errorf("ZeroTier must precede the private route and fallback: %v", got)
	}
	auto, ok := adapterAs[outboundgroup.ProxyGroup](cfg.Proxies["Auto"])
	if !ok {
		t.Fatal("profile selector was lost in the merge")
	}
	if proxies := auto.Proxies(); len(proxies) != 1 || proxies[0].Name() != "Internet" {
		t.Errorf("automatic group should only contain the original proxy: %v", proxies)
	}
}

func TestZeroTierValidationRejectsInvalidSettings(t *testing.T) {
	for _, tc := range []struct {
		params zeroTierValidationParams
		code   string
	}{
		{zeroTierValidationParams{NetworkID: "bad"}, "invalid_zerotier_network"},
		{zeroTierValidationParams{NetworkID: testZeroTierNetwork, Planet: []byte{0, 1}}, "invalid_zerotier_planet"},
	} {
		var methodErr *MethodError
		if err := handleZeroTierValidate(tc.params); !errors.As(err, &methodErr) || methodErr.Code != tc.code {
			t.Errorf("validation = %v, want %s", err, tc.code)
		}
	}
}
