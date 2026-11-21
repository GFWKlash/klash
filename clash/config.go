package main

//#include "klash_bridge.h"
import "C"

import (
	"sync"

	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/config"
	P "github.com/metacubex/mihomo/listener"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/log"
)

var (
	// Cached general config, updated on modification. Guarded by
	// generalMutex because the exports can be called from Qt worker
	// threads concurrently.
	cachedConfig *config.General = nil
	generalMutex sync.Mutex
)

//export forceUpdateGeneralConfig
func forceUpdateGeneralConfig() {
	generalMutex.Lock()
	defer generalMutex.Unlock()
	cachedConfig = executor.GetGeneral()
}

// lockedGeneralConfig lazily loads and returns the cached general config.
func lockedGeneralConfig() *config.General {
	generalMutex.Lock()
	defer generalMutex.Unlock()
	if cachedConfig == nil {
		cachedConfig = executor.GetGeneral()
	}
	return cachedConfig
}

// mutateGeneralConfig runs fn against the cached config while holding the
// lock; when fn reports a change the cache is refreshed afterwards.
func mutateGeneralConfig(fn func(*config.General) bool) bool {
	generalMutex.Lock()
	defer generalMutex.Unlock()
	if cachedConfig == nil {
		cachedConfig = executor.GetGeneral()
	}
	if fn(cachedConfig) {
		cachedConfig = executor.GetGeneral()
		return true
	}
	return false
}

func notZeroOrDefault(p int, def int) int {
	if p != 0 {
		return p
	}

	return def
}

//export getConfigHTTPPort
func getConfigHTTPPort(port *C.uint16_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*port = C.uint16_t(cfg.Inbound.Port)
	} else {
		*port = C.uint16_t(0)
	}
}

//export getConfigSocksPort
func getConfigSocksPort(port *C.uint16_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*port = C.uint16_t(cfg.Inbound.SocksPort)
	} else {
		*port = C.uint16_t(0)
	}
}


//export getConfigRedirPort
func getConfigRedirPort(port *C.uint16_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*port = C.uint16_t(cfg.Inbound.RedirPort)
	} else {
		*port = C.uint16_t(0)
	}
}

//export getConfigTProxyPort
func getConfigTProxyPort(port *C.uint16_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*port = C.uint16_t(cfg.Inbound.TProxyPort)
	} else {
		*port = C.uint16_t(0)
	}
}

//export getConfigMixedPort
func getConfigMixedPort(port *C.uint16_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*port = C.uint16_t(cfg.Inbound.MixedPort)
	} else {
		*port = C.uint16_t(0)
	}
}

//export getConfigTunnelMode
// Mode enum values follow mihomo: Global=0, Rule=1, Direct=2
func getConfigTunnelMode(mode *C.int32_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*mode = C.int32_t(cfg.Mode)
	} else {
		*mode = C.int32_t(-1)
	}
}

func getConfigLogLevelImpl(level *C.int32_t) {
	if cfg := lockedGeneralConfig(); cfg != nil {
		*level = C.int32_t(cfg.LogLevel)
	} else {
		*level = C.int32_t(-1)
	}
}

//export getConfigEnableIPv6
func getConfigEnableIPv6(enabled *C.int32_t) {
	if cfg := lockedGeneralConfig(); cfg != nil && cfg.IPv6 {
		*enabled = C.int32_t(1)
	} else {
		*enabled = C.int32_t(0)
	}
}

//export getConfigAllowLan
func getConfigAllowLan(allowed *C.int32_t) {
	if cfg := lockedGeneralConfig(); cfg != nil && cfg.AllowLan {
		*allowed = C.int32_t(1)
	} else {
		*allowed = C.int32_t(0)
	}
}

//export getConfigBoundAddress
func getConfigBoundAddress() *C.char {
	if cfg := lockedGeneralConfig(); cfg != nil {
		return C.CString(cfg.BindAddress)
	}
	return C.CString("")
}

/*
TODO:
Inbound: config.Inbound{
	Authentication: authenticator,
},
*/

//export setConfigHTTPPort
func setConfigHTTPPort(port *C.uint16_t) bool {
	portInt := int(*port)
	ports := P.GetPorts()
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Inbound.Port != portInt {
			P.ReCreateHTTP(notZeroOrDefault(portInt, ports.Port), tunnel.Tunnel)
			return true
		}
		return false
	})
}

//export setConfigSocksPort
func setConfigSocksPort(port *C.uint16_t) bool {
	portInt := int(*port)
	ports := P.GetPorts()
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Inbound.SocksPort != portInt {
			P.ReCreateSocks(notZeroOrDefault(portInt, ports.SocksPort), tunnel.Tunnel)
			return true
		}
		return false
	})
}

//export setConfigRedirPort
func setConfigRedirPort(port *C.uint16_t) bool {
	portInt := int(*port)
	ports := P.GetPorts()
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Inbound.RedirPort != portInt {
			P.ReCreateRedir(notZeroOrDefault(portInt, ports.RedirPort), tunnel.Tunnel)
			return true
		}
		return false
	})
}

//export setConfigTProxyPort
func setConfigTProxyPort(port *C.uint16_t) bool {
	portInt := int(*port)
	ports := P.GetPorts()
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Inbound.TProxyPort != portInt {
			P.ReCreateTProxy(notZeroOrDefault(portInt, ports.TProxyPort), tunnel.Tunnel)
			return true
		}
		return false
	})
}

//export setConfigMixedPort
func setConfigMixedPort(port *C.uint16_t) bool {
	portInt := int(*port)
	ports := P.GetPorts()
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Inbound.MixedPort != portInt {
			P.ReCreateMixed(notZeroOrDefault(portInt, ports.MixedPort), tunnel.Tunnel)
			return true
		}
		return false
	})
}

//export setConfigTunnelMode
// Mode enum values follow mihomo: Global=0, Rule=1, Direct=2
func setConfigTunnelMode(mode *C.int32_t) bool {
	modeEnum := tunnel.TunnelMode(int(*mode))
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.Mode != modeEnum {
			tunnel.SetMode(modeEnum)
			return true
		}
		return false
	})
}

func setConfigLogLevelImpl(level *C.int32_t) bool {
	levelEnum := log.LogLevel(int(*level))
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.LogLevel != levelEnum {
			log.SetLevel(levelEnum)
			return true
		}
		return false
	})
}

//export setConfigEnableIPv6
func setConfigEnableIPv6(enabled *C.int32_t) bool {
	enabledBool := (int(*enabled) != 0)
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.IPv6 != enabledBool {
			resolver.DisableIPv6 = !enabledBool
			cfg.IPv6 = enabledBool
			return true
		}
		return false
	})
}

//export setConfigAllowLan
func setConfigAllowLan(allowed *C.int32_t) bool {
	allowedBool := (int(*allowed) != 0)
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.AllowLan != allowedBool {
			P.SetAllowLan(allowedBool)
			return true
		}
		return false
	})
}

//export setConfigBoundAddress
func setConfigBoundAddress(addr *C.char) bool {
	addrString := C.GoString(addr)
	return mutateGeneralConfig(func(cfg *config.General) bool {
		if cfg.BindAddress != addrString {
			P.SetBindAddress(addrString)
			return true
		}
		return false
	})
}
