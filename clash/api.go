package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"encoding/json"
	"fmt"
	"runtime/debug"
	"sort"
	"time"
	"unsafe"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	P "github.com/metacubex/mihomo/listener"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

type request struct {
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
}

type response struct {
	OK     bool        `json:"ok"`
	Result interface{} `json:"result,omitempty"`
	Error  string      `json:"error,omitempty"`
}

type handler func(params json.RawMessage) (interface{}, error)

var handlers = map[string]handler{
	"core.init":    handleInit,
	"core.version": func(json.RawMessage) (interface{}, error) { return constant.Version, nil },
	"core.status":  handleStatus,
	"core.start":   handleStart,
	"core.stop":    func(json.RawMessage) (interface{}, error) { stopCore(); return nil, nil },
	"core.reload":  handleReload,

	"config.verify": handleVerify,
	"config.general": func(json.RawMessage) (interface{}, error) {
		stateMu.RLock()
		defer stateMu.RUnlock()
		return general(), nil
	},
	"config.patch": handlePatch,

	"proxies.list":      handleProxies,
	"proxies.select":    handleSelect,
	"proxies.test":      handleTestProxy,
	"proxies.testGroup": handleTestGroup,

	"rules.list": handleRules,

	"connections.list":     handleConnections,
	"connections.close":    handleCloseConnection,
	"connections.closeAll": handleCloseAll,

	"traffic.get": handleTraffic,
	// No GUI caller yet: kept as API surface for a reset button
	"traffic.reset": func(json.RawMessage) (interface{}, error) { statistic.DefaultManager.ResetStatistic(); return nil, nil },

	"logs.poll": handleLogs,

	// providers.list is exercised by the smoke test; neither has a GUI
	// caller yet (a provider page would use them)
	"providers.list":   handleProviders,
	"providers.update": handleUpdateProvider,
}

// klashCall runs one JSON request and returns a JSON response allocated
// with malloc; release it with klashFree (or free). Safe to call from any
// thread.
//
//export klashCall
func klashCall(req *C.char) *C.char {
	return C.CString(dispatch(C.GoString(req)))
}

//export klashFree
func klashFree(p *C.char) {
	C.free(unsafe.Pointer(p))
}

func dispatch(raw string) (out string) {
	defer func() {
		// A panic must never unwind into C++
		if r := recover(); r != nil {
			out = encode(response{Error: fmt.Sprintf("internal error: %v", r)})
		}
	}()

	var req request
	if err := json.Unmarshal([]byte(raw), &req); err != nil {
		return encode(response{Error: "bad request: " + err.Error()})
	}
	h, ok := handlers[req.Method]
	if !ok {
		return encode(response{Error: "unknown method: " + req.Method})
	}
	result, err := h(req.Params)
	if err != nil {
		return encode(response{Error: err.Error()})
	}
	return encode(response{OK: true, Result: result})
}

func encode(r response) string {
	b, err := json.Marshal(r)
	if err != nil {
		b, _ = json.Marshal(response{Error: err.Error()})
	}
	return string(b)
}

func parse(params json.RawMessage, into interface{}) error {
	if len(params) == 0 || string(params) == "null" {
		return nil
	}
	return json.Unmarshal(params, into)
}

// ---- core lifecycle ----

func handleInit(params json.RawMessage) (interface{}, error) {
	var p struct {
		Home string `json:"home"`
		// Soft heap limit in MiB; the iOS Network Extension is killed
		// past roughly 50 MiB, so the GC must work harder before that
		MemoryLimitMB int64 `json:"memoryLimitMB"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	if p.Home == "" {
		return nil, fmt.Errorf("home is required")
	}
	if p.MemoryLimitMB > 0 {
		debug.SetMemoryLimit(p.MemoryLimitMB << 20)
		debug.SetGCPercent(50)
	}
	initCore(p.Home)
	return map[string]string{"configPath": constant.Path.Config()}, nil
}

func handleStatus(json.RawMessage) (interface{}, error) {
	lifecycleMu.Lock()
	defer lifecycleMu.Unlock()
	return map[string]interface{}{
		"running": running,
		"tun":     tunFd > 0,
		"version": constant.Version,
	}, nil
}

func handleStart(params json.RawMessage) (interface{}, error) {
	var p struct {
		Config    string `json:"config"`
		CheckPort bool   `json:"checkPort"`
		TunFd     int    `json:"tunFd"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	if p.Config == "" {
		p.Config = constant.Path.Config()
	}
	requested, actual, err := startCore(p.Config, p.CheckPort, p.TunFd)
	if err != nil {
		return nil, err
	}
	return map[string]int{"requestedMixedPort": requested, "mixedPort": actual}, nil
}

func handleReload(params json.RawMessage) (interface{}, error) {
	var p struct {
		Config string `json:"config"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	return nil, reloadCore(p.Config)
}

// ---- config ----

func handleVerify(params json.RawMessage) (interface{}, error) {
	var p struct {
		Content string `json:"content"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	raw, err := config.UnmarshalRawConfig([]byte(p.Content))
	if err != nil {
		return nil, err
	}
	// The parsed config always contains the built-in DIRECT / REJECT, so
	// count what the profile itself declares
	if len(raw.Proxy) == 0 && len(raw.ProxyProvider) == 0 {
		return nil, fmt.Errorf("no proxy found in config")
	}
	if _, err := config.ParseRawConfig(raw); err != nil {
		return nil, err
	}
	return nil, nil
}

type generalInfo struct {
	Mode        int    `json:"mode"` // Global=0 Rule=1 Direct=2
	MixedPort   int    `json:"mixedPort"`
	HTTPPort    int    `json:"httpPort"`
	SocksPort   int    `json:"socksPort"`
	RedirPort   int    `json:"redirPort"`
	TProxyPort  int    `json:"tproxyPort"`
	IPv6        bool   `json:"ipv6"`
	AllowLan    bool   `json:"allowLan"`
	BindAddress string `json:"bindAddress"`
	LogLevel    int    `json:"logLevel"`
}

func general() generalInfo {
	g := executor.GetGeneral()
	return generalInfo{
		Mode:        int(g.Mode),
		MixedPort:   g.MixedPort,
		HTTPPort:    g.Port,
		SocksPort:   g.SocksPort,
		RedirPort:   g.RedirPort,
		TProxyPort:  g.TProxyPort,
		IPv6:        g.IPv6,
		AllowLan:    g.AllowLan,
		BindAddress: g.BindAddress,
		LogLevel:    int(log.Level()),
	}
}

// handlePatch applies the given fields to the running core and returns
// the resulting general config. A port of 0 closes that listener.
func handlePatch(params json.RawMessage) (interface{}, error) {
	stateMu.Lock()
	defer stateMu.Unlock()
	if !running {
		// Patching a stopped core would recreate listeners around a
		// tunnel that is not there, so the app keeps such changes as
		// preferences and applies them at the next start instead.
		return nil, fmt.Errorf("the core is not running")
	}

	var p struct {
		Mode        *int    `json:"mode"`
		MixedPort   *int    `json:"mixedPort"`
		HTTPPort    *int    `json:"httpPort"`
		SocksPort   *int    `json:"socksPort"`
		RedirPort   *int    `json:"redirPort"`
		TProxyPort  *int    `json:"tproxyPort"`
		IPv6        *bool   `json:"ipv6"`
		AllowLan    *bool   `json:"allowLan"`
		BindAddress *string `json:"bindAddress"`
		LogLevel    *int    `json:"logLevel"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}

	if p.Mode != nil {
		if *p.Mode < 0 || *p.Mode > 2 {
			return nil, fmt.Errorf("invalid mode %d", *p.Mode)
		}
		tunnel.SetMode(tunnel.TunnelMode(*p.Mode))
	}
	for _, port := range []*int{p.MixedPort, p.HTTPPort, p.SocksPort, p.RedirPort, p.TProxyPort} {
		if port != nil && (*port < 0 || *port > 65535) {
			return nil, fmt.Errorf("invalid port %d", *port)
		}
	}
	// Bind address and LAN access first: the listeners recreated below
	// pick them up
	if p.AllowLan != nil {
		P.SetAllowLan(*p.AllowLan)
	}
	if p.BindAddress != nil {
		P.SetBindAddress(*p.BindAddress)
	}
	if p.MixedPort != nil {
		P.ReCreateMixed(*p.MixedPort, tunnel.Tunnel)
	}
	if p.HTTPPort != nil {
		P.ReCreateHTTP(*p.HTTPPort, tunnel.Tunnel)
	}
	if p.SocksPort != nil {
		P.ReCreateSocks(*p.SocksPort, tunnel.Tunnel)
	}
	if p.RedirPort != nil {
		P.ReCreateRedir(*p.RedirPort, tunnel.Tunnel)
	}
	if p.TProxyPort != nil {
		P.ReCreateTProxy(*p.TProxyPort, tunnel.Tunnel)
	}
	if p.IPv6 != nil {
		resolver.DisableIPv6 = !*p.IPv6
	}
	if p.LogLevel != nil {
		log.SetLevel(log.LogLevel(*p.LogLevel))
	}
	return general(), nil
}

// ---- proxies ----

type proxyInfo struct {
	Name    string   `json:"name"`
	Type    string   `json:"type"`
	IsGroup bool     `json:"isGroup"`
	Now     string   `json:"now,omitempty"`
	Members []string `json:"members,omitempty"`
	Delay   int      `json:"delay"` // ms; 0 never tested; -1 last test failed
	Alive   bool     `json:"alive"`
	UDP     bool     `json:"udp"`
}

// handleProxies returns every proxy and group in config order: mihomo's
// GLOBAL selector lists them in the order the profile declares them (the
// proxies map itself is unordered), and GLOBAL goes last.
func handleProxies(json.RawMessage) (interface{}, error) {
	stateMu.RLock()
	defer stateMu.RUnlock()

	proxies := tunnel.Proxies()

	order := map[string]int{}
	if global, ok := proxies["GLOBAL"]; ok {
		if g, ok := global.Adapter().(outboundgroup.ProxyGroup); ok {
			for i, m := range g.Proxies() {
				order[m.Name()] = i
			}
		}
	}

	list := make([]proxyInfo, 0, len(proxies))
	for name, proxy := range proxies {
		info := proxyInfo{
			Name:  name,
			Type:  proxy.Type().String(),
			Alive: proxy.AliveForTestUrl(constant.DefaultTestURL),
			UDP:   proxy.SupportUDP(),
		}
		if history := delayHistory(proxy); len(history) > 0 {
			if d := history[len(history)-1].Delay; d > 0 {
				info.Delay = int(d)
			} else {
				info.Delay = -1
			}
		}
		if g, ok := proxy.Adapter().(outboundgroup.ProxyGroup); ok {
			info.IsGroup = true
			info.Now = g.Now()
			for _, m := range g.Proxies() {
				info.Members = append(info.Members, m.Name())
			}
		}
		list = append(list, info)
	}

	rank := func(name string) int {
		if name == "GLOBAL" {
			return 1 << 30
		}
		if i, ok := order[name]; ok {
			return i
		}
		return 1 << 29
	}
	sort.SliceStable(list, func(i, j int) bool {
		ri, rj := rank(list[i].Name), rank(list[j].Name)
		if ri != rj {
			return ri < rj
		}
		return list[i].Name < list[j].Name
	})
	return list, nil
}

// delayHistory returns the test history for the default URL; it lives on
// the concrete adapter, not on the constant.Proxy interface.
func delayHistory(proxy constant.Proxy) []constant.DelayHistory {
	if h, ok := proxy.(interface {
		DelayHistoryForTestUrl(url string) []constant.DelayHistory
	}); ok {
		return h.DelayHistoryForTestUrl(constant.DefaultTestURL)
	}
	return nil
}

func handleSelect(params json.RawMessage) (interface{}, error) {
	var p struct {
		Group string `json:"group"`
		Name  string `json:"name"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	// Exclusive: this changes a group's selection, which the other
	// queries read
	stateMu.Lock()
	defer stateMu.Unlock()
	proxy, ok := tunnel.Proxies()[p.Group]
	if !ok {
		return nil, fmt.Errorf("proxy group not found: %s", p.Group)
	}
	selectable, ok := proxy.Adapter().(outboundgroup.SelectAble)
	if !ok {
		return nil, fmt.Errorf("proxy group is not selectable: %s", p.Group)
	}
	return nil, selectable.Set(p.Name)
}

type testParams struct {
	Name    string `json:"name"`
	Group   string `json:"group"`
	URL     string `json:"url"`
	Timeout int    `json:"timeout"` // ms
}

func (t *testParams) context() (context.Context, context.CancelFunc, string) {
	url := t.URL
	if url == "" {
		url = constant.DefaultTestURL
	}
	timeout := time.Duration(t.Timeout) * time.Millisecond
	if timeout <= 0 {
		timeout = 5 * time.Second
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	return ctx, cancel, url
}

// proxyByName looks a proxy up with the state lock held: start / reload
// replace the table, and reading it while that happens is a fatal race.
// The test itself runs without the lock, so a slow delay test never
// holds a reload up; a proxy replaced under the test makes the test fail,
// which is a result rather than an error.
func proxyByName(name string) (constant.Proxy, bool) {
	stateMu.RLock()
	defer stateMu.RUnlock()
	p, ok := tunnel.Proxies()[name]
	return p, ok
}

func handleTestProxy(params json.RawMessage) (interface{}, error) {
	var p testParams
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	proxy, ok := proxyByName(p.Name)
	if !ok {
		return nil, fmt.Errorf("proxy not found: %s", p.Name)
	}
	ctx, cancel, url := p.context()
	defer cancel()
	delay, err := proxy.URLTest(ctx, url, nil)
	if err != nil {
		// A failed test is a result, not an API error
		return map[string]int{"delay": -1}, nil
	}
	return map[string]int{"delay": int(delay)}, nil
}

func handleTestGroup(params json.RawMessage) (interface{}, error) {
	var p testParams
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	proxy, ok := proxyByName(p.Group)
	if !ok {
		return nil, fmt.Errorf("proxy group not found: %s", p.Group)
	}
	g, ok := proxy.Adapter().(outboundgroup.ProxyGroup)
	if !ok {
		return nil, fmt.Errorf("proxy is not a group: %s", p.Group)
	}
	ctx, cancel, url := p.context()
	defer cancel()
	delays, err := g.URLTest(ctx, url, nil)
	if err != nil {
		return nil, err
	}
	return map[string]interface{}{"delays": delays}, nil
}

// ---- rules ----

type ruleInfo struct {
	Type    string `json:"type"`
	Payload string `json:"payload"`
	Proxy   string `json:"proxy"`
}

func handleRules(json.RawMessage) (interface{}, error) {
	stateMu.RLock()
	defer stateMu.RUnlock()

	rules := tunnel.Rules()
	list := make([]ruleInfo, 0, len(rules))
	for _, r := range rules {
		list = append(list, ruleInfo{Type: r.RuleType().String(), Payload: r.Payload(), Proxy: r.Adapter()})
	}
	return list, nil
}

// ---- connections & traffic ----

type connectionInfo struct {
	ID       string `json:"id"`
	Host     string `json:"host"`
	Network  string `json:"network"`
	Type     string `json:"type"`
	Chains   string `json:"chains"`
	Rule     string `json:"rule"`
	Upload   int64  `json:"upload"`
	Download int64  `json:"download"`
	Start    int64  `json:"start"` // ms since epoch
	Process  string `json:"process,omitempty"`
}

func handleConnections(json.RawMessage) (interface{}, error) {
	snapshot := statistic.DefaultManager.Snapshot()
	list := make([]connectionInfo, 0, len(snapshot.Connections))
	for _, c := range snapshot.Connections {
		m := c.Metadata
		host := m.Host
		if host == "" {
			host = m.DstIP.String()
		}
		if m.DstPort != 0 {
			host = fmt.Sprintf("%s:%d", host, m.DstPort)
		}
		chains := ""
		for i := len(c.Chain) - 1; i >= 0; i-- {
			if chains != "" {
				chains += " → "
			}
			chains += c.Chain[i]
		}
		rule := c.Rule
		if c.RulePayload != "" {
			rule += " (" + c.RulePayload + ")"
		}
		list = append(list, connectionInfo{
			ID:       c.UUID.String(),
			Host:     host,
			Network:  m.NetWork.String(),
			Type:     m.Type.String(),
			Chains:   chains,
			Rule:     rule,
			Upload:   c.UploadTotal.Load(),
			Download: c.DownloadTotal.Load(),
			Start:    c.Start.UnixMilli(),
			Process:  m.Process,
		})
	}
	// Newest first, stable across polls so the view does not reshuffle
	sort.SliceStable(list, func(i, j int) bool {
		if list[i].Start != list[j].Start {
			return list[i].Start > list[j].Start
		}
		return list[i].ID < list[j].ID
	})
	return list, nil
}

func handleCloseConnection(params json.RawMessage) (interface{}, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	tracker := statistic.DefaultManager.Get(p.ID)
	if tracker == nil {
		return nil, fmt.Errorf("connection not found")
	}
	return nil, tracker.Close()
}

func handleCloseAll(json.RawMessage) (interface{}, error) {
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		_ = c.Close()
		return true
	})
	return nil, nil
}

func handleTraffic(json.RawMessage) (interface{}, error) {
	up, down := statistic.DefaultManager.Now()
	snapshot := statistic.DefaultManager.Snapshot()
	return map[string]int64{
		"up":        up,
		"down":      down,
		"totalUp":   snapshot.UploadTotal,
		"totalDown": snapshot.DownloadTotal,
	}, nil
}

// ---- logs ----

func handleLogs(params json.RawMessage) (interface{}, error) {
	var p struct {
		Since uint64 `json:"since"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	entries, last := pollLogs(p.Since)
	return map[string]interface{}{"entries": entries, "last": last}, nil
}

// ---- providers ----

type providerInfo struct {
	Name        string `json:"name"`
	Kind        string `json:"kind"` // Proxy / Rule
	VehicleType string `json:"vehicleType"`
	Count       int    `json:"count"`
	Behavior    string `json:"behavior,omitempty"`
	UpdatedAt   int64  `json:"updatedAt,omitempty"` // ms since epoch
}

func handleProviders(json.RawMessage) (interface{}, error) {
	stateMu.RLock()
	defer stateMu.RUnlock()

	list := make([]providerInfo, 0)
	for _, p := range tunnel.Providers() {
		list = append(list, providerInfo{Name: p.Name(), Kind: "Proxy", VehicleType: p.VehicleType().String(), Count: p.Count()})
	}
	for _, p := range tunnel.RuleProviders() {
		list = append(list, providerInfo{Name: p.Name(), Kind: "Rule", VehicleType: p.VehicleType().String(), Count: p.Count(), Behavior: p.Behavior().String()})
	}
	sort.Slice(list, func(i, j int) bool { return list[i].Name < list[j].Name })
	return list, nil
}

func handleUpdateProvider(params json.RawMessage) (interface{}, error) {
	var p struct {
		Name string `json:"name"`
	}
	if err := parse(params, &p); err != nil {
		return nil, err
	}
	// The lookups hold the state lock; the update itself, a network
	// fetch, runs without it
	stateMu.RLock()
	proxyProvider, isProxy := tunnel.Providers()[p.Name]
	ruleProvider, isRule := tunnel.RuleProviders()[p.Name]
	stateMu.RUnlock()
	if isProxy {
		return nil, proxyProvider.Update()
	}
	if isRule {
		return nil, ruleProvider.Update()
	}
	return nil, fmt.Errorf("provider not found: %s", p.Name)
}
