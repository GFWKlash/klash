//go:build !(android && cmfa)

package main

import "encoding/json"

// Elsewhere mihomo reads the system resolver on its own
func init() {
	handlers["dns.setSystem"] = func(json.RawMessage) (interface{}, error) { return nil, nil }
}
