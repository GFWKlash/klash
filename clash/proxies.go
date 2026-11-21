package main

//#include "klash_bridge.h"
import "C"

import (
	"context"
	"encoding/json"
	"sync"
	"time"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/tunnel"
	ClashConstant "github.com/metacubex/mihomo/constant"
)

var (
	// Cached proxy name list, guarded by proxiesMutex since the exports
	// can be called from Qt worker threads concurrently.
	cachedProxiesName []string = nil
	proxiesMutex      sync.Mutex
)

// getProxy looks a proxy up by name and refreshes the cached name list when
// the key is no longer present (e.g. after a config switch).
func getProxy(key string) (ClashConstant.Proxy, bool) {
	proxies := tunnel.Proxies()
	proxy, found := proxies[key]
	if !found {
		// Update list
		updateProxies(proxies)
	}
	return proxy, found
}

//export forceUpdateProxies
func forceUpdateProxies() {
	updateProxies(tunnel.Proxies())
}

func updateProxies(proxies map[string]ClashConstant.Proxy) {
	names := make([]string, 0, len(proxies))
	for k, _ := range proxies {
		names = append(names, k)
	}

	proxiesMutex.Lock()
	cachedProxiesName = names
	proxiesMutex.Unlock()
}

func lazyLoadProxies() {
	proxiesMutex.Lock()
	defer proxiesMutex.Unlock()
	if cachedProxiesName == nil {
		proxies := tunnel.Proxies()
		names := make([]string, 0, len(proxies))
		for k, _ := range proxies {
			names = append(names, k)
		}
		cachedProxiesName = names
	}
}

//export getProxiesCount
func getProxiesCount() C.uint64_t {
	lazyLoadProxies()
	proxiesMutex.Lock()
	defer proxiesMutex.Unlock()
	if cachedProxiesName != nil {
		return C.uint64_t(len(cachedProxiesName))
	}
	return C.uint64_t(0)
}

//export getProxyKeyAt
func getProxyKeyAt(cIndex *C.uint64_t) *C.char {
	lazyLoadProxies()
	proxiesMutex.Lock()
	defer proxiesMutex.Unlock()
	if cachedProxiesName != nil {
		index := int(*cIndex)
		if index < len(cachedProxiesName) {
			return C.CString(cachedProxiesName[index])
		}
		return C.CString("")
	}
	return C.CString("")
}

//export getProxyName
func getProxyName(k *C.char) *C.char {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return C.CString(proxy.Name())
	}

	return C.CString("")
}

//export getProxyType
func getProxyType(k *C.char) C.int32_t {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return C.int32_t(proxy.Type())
	}

	return C.int32_t(-1)
}

//export getProxyTypeString
func getProxyTypeString(k *C.char) *C.char {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return C.CString(proxy.Type().String())
	}

	return C.CString("")
}

//export getProxyIsGroup
func getProxyIsGroup(k *C.char) bool {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		_, isGroup := proxy.Adapter().(outboundgroup.ProxyGroup)
		return isGroup
	}

	return false
}

//export getProxyNow
// Current selection of a proxy group; for a plain proxy its own name.
func getProxyNow(k *C.char) *C.char {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		if group, isGroup := proxy.Adapter().(outboundgroup.ProxyGroup); isGroup {
			return C.CString(group.Now())
		}
		return C.CString(proxy.Name())
	}

	return C.CString("")
}

//export getProxyGroupCount
// Number of nodes inside a proxy group; 0 for a plain proxy.
func getProxyGroupCount(k *C.char) C.uint64_t {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		if group, isGroup := proxy.Adapter().(outboundgroup.ProxyGroup); isGroup {
			return C.uint64_t(len(group.Proxies()))
		}
	}

	return C.uint64_t(0)
}

//export getProxyGroupProxyAt
// Node name at the given index inside a proxy group.
func getProxyGroupProxyAt(k *C.char, cIndex *C.uint64_t) *C.char {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		if group, isGroup := proxy.Adapter().(outboundgroup.ProxyGroup); isGroup {
			members := group.Proxies()
			index := int(*cIndex)
			if index < len(members) {
				return C.CString(members[index].Name())
			}
			return C.CString("")
		}
	}

	return C.CString("")
}

//export selectProxy
// Switch the selection of a proxy group. Returns "success" or the error text.
func selectProxy(group, name *C.char) *C.char {
	groupKey := C.GoString(group)
	nodeName := C.GoString(name)

	proxy, found := getProxy(groupKey)
	if !found {
		return C.CString("proxy group not found: " + groupKey)
	}

	selectable, ok := proxy.Adapter().(outboundgroup.SelectAble)
	if !ok {
		return C.CString("proxy is not selectable: " + groupKey)
	}

	if err := selectable.Set(nodeName); err != nil {
		return C.CString(err.Error())
	}

	return C.CString("success")
}

//export urlTestDelay
// Active delay test of a proxy (URLTest), delay in ms, -1 on failure.
// Pass an empty url to use the default test URL.
func urlTestDelay(k *C.char, url *C.char, timeoutMs C.int32_t) C.int32_t {
	key := C.GoString(k)
	testURL := C.GoString(url)
	if testURL == "" {
		testURL = ClashConstant.DefaultTestURL
	}

	timeout := time.Duration(int(timeoutMs)) * time.Millisecond
	if timeout <= 0 {
		timeout = 5 * time.Second
	}

	if proxy, found := getProxy(key); found {
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		defer cancel()
		delay, err := proxy.URLTest(ctx, testURL, nil)
		if err != nil {
			return C.int32_t(-1)
		}
		return C.int32_t(delay)
	}

	return C.int32_t(-1)
}

//export urlTestGroup
// Parallel delay test of every node inside a proxy group (mihomo's own
// group URLTest). Returns a JSON map {node: delayMs} with 0 on failure,
// or an error string. Pass an empty url to use the default test URL.
func urlTestGroup(group, url *C.char, timeoutMs C.int32_t) *C.char {
	groupKey := C.GoString(group)
	testURL := C.GoString(url)
	if testURL == "" {
		testURL = ClashConstant.DefaultTestURL
	}

	timeout := time.Duration(int(timeoutMs)) * time.Millisecond
	if timeout <= 0 {
		timeout = 5 * time.Second
	}

	proxy, found := getProxy(groupKey)
	if !found {
		return C.CString("proxy group not found: " + groupKey)
	}

	g, ok := proxy.Adapter().(outboundgroup.ProxyGroup)
	if !ok {
		return C.CString("proxy is not a group: " + groupKey)
	}

	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()

	delays, err := g.URLTest(ctx, testURL, nil)
	if err != nil {
		return C.CString(err.Error())
	}

	data, err := json.Marshal(delays)
	if err != nil {
		return C.CString(err.Error())
	}

	return C.CString(string(data))
}

//export getProxyLastDelay
// Last measured delay in ms, 0xFFFF if unknown.
func getProxyLastDelay(k *C.char) C.uint16_t {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return C.uint16_t(proxy.LastDelayForTestUrl(ClashConstant.DefaultTestURL))
	}

	return C.uint16_t(0xFFFF)
}

//export getProxyAlive
func getProxyAlive(k *C.char) bool {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return proxy.AliveForTestUrl(ClashConstant.DefaultTestURL)
	}

	return false
}

//export getProxySupportUDP
func getProxySupportUDP(k *C.char) bool {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return proxy.SupportUDP()
	}

	return false
}

//export getProxyAddr
func getProxyAddr(k *C.char) *C.char {
	key := C.GoString(k)

	if proxy, found := getProxy(key); found {
		return C.CString(proxy.Addr())
	}

	return C.CString("")
}
