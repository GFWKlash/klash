//go:build android && cmfa

package main

import (
	"encoding/json"

	"github.com/metacubex/mihomo/dns"
)

// With the cmfa tag (an unprivileged in-app core) mihomo cannot read the
// system resolver itself: the app passes the DNS servers of the underlying
// network, used wherever a profile says "system".
func init() {
	handlers["dns.setSystem"] = func(params json.RawMessage) (interface{}, error) {
		var p struct {
			Servers []string `json:"servers"`
		}
		if err := parse(params, &p); err != nil {
			return nil, err
		}
		dns.UpdateSystemDNS(p.Servers)
		dns.FlushCacheWithDefaultResolver()
		return nil, nil
	}
}
