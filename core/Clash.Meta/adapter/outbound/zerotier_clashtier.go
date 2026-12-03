//go:build !no_zerotier

package outbound

import (
	"errors"
	"maps"
	"slices"

	C "github.com/metacubex/mihomo/constant"
	ZT "github.com/metacubex/zerotier-go"
)

var errZeroTierInactive = errors.New("ZeroTier is waiting for the VPN")

var ClashTierZeroTierRoutesChangedHook func()

type ZeroTierPeerStatus struct {
	NodeID string `json:"node-id"`
	Role   string `json:"role"`
	Link   string `json:"link"`
}

type ZeroTierStatus struct {
	NetworkID string               `json:"network-id"`
	NodeID    string               `json:"node-id"`
	State     string               `json:"state"`
	Addresses []string             `json:"addresses"`
	Subnets   []string             `json:"subnets"`
	Peers     []ZeroTierPeerStatus `json:"peers"`
	Error     string               `json:"error,omitempty"`
}

func ClashTierZeroTier(adapter C.ProxyAdapter) *ZeroTier {
	if wrapped, ok := adapter.(*autoCloseProxyAdapter); ok {
		adapter = wrapped.ProxyAdapter
	}
	if z, ok := adapter.(*ZeroTier); ok && z.option.ClashTierManaged {
		return z
	}
	return nil
}

func (z *ZeroTier) Activate() {
	z.managedActive.Store(true)
}

func (z *ZeroTier) Start() error {
	err := z.start()
	if err != nil && !errors.Is(err, errZeroTierInactive) && !errors.Is(err, errZeroTierClosed) {
		z.stateMu.Lock()
		if z.runtime == nil && z.managedActive.Load() && z.ctx.Err() == nil {
			z.setNetworkFailureLocked(err, "", false)
		}
		z.stateMu.Unlock()
		return err
	}
	return nil
}

func (z *ZeroTier) Deactivate() {
	if !z.managedActive.Swap(false) {
		return
	}
	z.stateMu.RLock()
	runtime := z.runtime
	z.stateMu.RUnlock()
	if runtime != nil {
		_ = runtime.wire.Close()
	}
	z.operationMu.Lock()
	defer z.operationMu.Unlock()
	z.stateMu.Lock()
	runtime, device := z.detachRuntimeLocked()
	z.resetNetworkStateLocked(errZeroTierInactive)
	z.stateMu.Unlock()
	if runtime != nil {
		_ = runtime.close(device)
	}
}

func (z *ZeroTier) Status() ZeroTierStatus {
	status := ZeroTierStatus{NetworkID: z.option.Network, State: "waiting-vpn"}
	z.stateMu.RLock()
	runtime, cfg, networkErr := z.runtime, z.config, z.networkErr
	ready := z.tunDevice != nil
	var routes map[ZT.Address]ZT.PeerRoute
	if runtime != nil {
		routes = maps.Clone(runtime.peerRoutes)
	}
	z.stateMu.RUnlock()
	if z.option.DialerProxy == "REJECT" {
		status.State = "dialer-unavailable"
	}
	if runtime == nil {
		if data, err := z.stateStore.Get("identity.public"); err == nil {
			if identity, err := ZT.ParseIdentity(string(data)); err == nil {
				status.NodeID = identity.Address().String()
			}
		}
		if z.managedActive.Load() {
			status.State = "connecting"
			if networkErr != nil && !errors.Is(networkErr, errZeroTierInactive) && !errors.Is(networkErr, errZeroTierClosed) {
				status.State, status.Error = "error", networkErr.Error()
			}
		}
		return status
	}
	status.NodeID = runtime.nodeAddress.String()
	status.State = "connecting"
	for _, prefix := range cfg.Assigned {
		status.Addresses = append(status.Addresses, prefix.Addr().String())
	}
	status.Subnets = zeroTierSubnets(cfg)
	if ready {
		status.State = "offline"
		if runtime.node.Online() {
			status.State = "online"
		}
	} else if network, ok := runtime.node.Network(z.networkID); ok {
		switch network.Status {
		case ZT.NetworkStatusAccessDenied, ZT.NetworkStatusNotFound, ZT.NetworkStatusAuthenticationRequired:
			status.State = network.Status.String()
		}
	}
	if status.State == "connecting" && networkErr != nil {
		status.State, status.Error = "error", networkErr.Error()
	}
	for _, peer := range runtime.node.Peers() {
		link := ZT.PeerRouteUnknown
		if routes[peer.Address] == ZT.PeerRouteRelayed {
			link = ZT.PeerRouteRelayed
		}
		for _, path := range peer.Paths {
			if path.Active && path.Preferred {
				link = ZT.PeerRouteDirect
				break
			}
		}
		status.Peers = append(status.Peers, ZeroTierPeerStatus{
			NodeID: peer.Address.String(), Role: peer.Role.String(), Link: link.String(),
		})
	}
	return status
}

func zeroTierSubnets(config ZT.NetworkConfigData) []string {
	subnets := make([]string, 0, len(config.Assigned)+len(config.Routes))
	for _, prefix := range config.Assigned {
		subnets = append(subnets, prefix.Masked().String())
	}
	for _, route := range config.Routes {
		subnets = append(subnets, route.Target.Masked().String())
	}
	slices.Sort(subnets)
	return slices.Compact(subnets)
}

func (z *ZeroTier) notifyManagedRouteChange(oldConfig, config ZT.NetworkConfigData) {
	if z.option.ClashTierManaged && ClashTierZeroTierRoutesChangedHook != nil &&
		!slices.Equal(zeroTierSubnets(oldConfig), zeroTierSubnets(config)) {
		ClashTierZeroTierRoutesChangedHook()
	}
}
