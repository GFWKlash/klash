package main

//#include "klash_bridge.h"
import "C"

import (
	"encoding/json"

	"github.com/metacubex/mihomo/tunnel"
)

type KlashProviderInfo struct {
	Name        string `json:"name"`
	Type        string `json:"type"`         // Proxy / Rule
	VehicleType string `json:"vehicleType"`  // File / HTTP / Compatible / Inline
	Count       int    `json:"count"`
	Behavior    string `json:"behavior,omitempty"` // Rule providers only
}

//export getProxyProvidersJson
// JSON array of the proxy providers currently loaded by the core.
func getProxyProvidersJson() *C.char {
	providers := tunnel.Providers()

	infos := make([]KlashProviderInfo, 0, len(providers))
	for _, provider := range providers {
		infos = append(infos, KlashProviderInfo{
			Name:        provider.Name(),
			Type:        provider.Type().String(),
			VehicleType: provider.VehicleType().String(),
			Count:       provider.Count(),
		})
	}

	data, err := json.Marshal(infos)
	if err != nil {
		return C.CString("[]")
	}
	return C.CString(string(data))
}

//export getRuleProvidersJson
// JSON array of the rule providers currently loaded by the core.
func getRuleProvidersJson() *C.char {
	providers := tunnel.RuleProviders()

	infos := make([]KlashProviderInfo, 0, len(providers))
	for _, provider := range providers {
		infos = append(infos, KlashProviderInfo{
			Name:        provider.Name(),
			Type:        provider.Type().String(),
			VehicleType: provider.VehicleType().String(),
			Count:       provider.Count(),
			Behavior:    provider.Behavior().String(),
		})
	}

	data, err := json.Marshal(infos)
	if err != nil {
		return C.CString("[]")
	}
	return C.CString(string(data))
}

//export updateProvider
// Trigger an update of a proxy or rule provider by name.
// Returns "success" or the error text.
func updateProvider(name *C.char) *C.char {
	key := C.GoString(name)

	if provider, found := tunnel.Providers()[key]; found {
		if err := provider.Update(); err != nil {
			return C.CString(err.Error())
		}
		return C.CString("success")
	}

	if provider, found := tunnel.RuleProviders()[key]; found {
		if err := provider.Update(); err != nil {
			return C.CString(err.Error())
		}
		return C.CString("success")
	}

	return C.CString("provider not found: " + key)
}
