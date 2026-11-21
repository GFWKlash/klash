package main

//#include "klash_bridge.h"
import "C"

import (
	"sync"

	"github.com/metacubex/mihomo/tunnel"
	ClashConstant "github.com/metacubex/mihomo/constant"
)

type KlashRule struct {
	Type    ClashConstant.RuleType
	Payload string
	Proxy   string
}

var (
	// Cached rule list, guarded by rulesMutex since the exports can be
	// called from Qt worker threads concurrently.
	cachedRules []KlashRule = nil
	rulesMutex  sync.Mutex
)

func buildRules() []KlashRule {
	rawRules := tunnel.Rules()

	rules := make([]KlashRule, 0, len(rawRules))
	for _, rule := range rawRules {
		rules = append(rules, KlashRule{
			Type:    rule.RuleType(),
			Payload: rule.Payload(),
			Proxy:   rule.Adapter(),
		})
	}
	return rules
}

//export forceUpdateRules
func forceUpdateRules() {
	rules := buildRules()

	rulesMutex.Lock()
	cachedRules = rules
	rulesMutex.Unlock()
}

func lazyLoadRules() {
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules == nil {
		cachedRules = buildRules()
	}
}

//export getRulesCount
func getRulesCount() C.uint64_t {
	lazyLoadRules()
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules != nil {
		return C.uint64_t(len(cachedRules))
	}
	return C.uint64_t(0)
}

//export getRuleTypeAt
func getRuleTypeAt(cIndex *C.uint64_t) C.int32_t {
	lazyLoadRules()
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules != nil {
		index := int(*cIndex)
		if index < len(cachedRules) {
			return C.int32_t(cachedRules[index].Type)
		}
		return C.int32_t(-1)
	}
	return C.int32_t(-2)
}

//export getRuleTypeStringAt
func getRuleTypeStringAt(cIndex *C.uint64_t) *C.char {
	lazyLoadRules()
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules != nil {
		index := int(*cIndex)
		if index < len(cachedRules) {
			return C.CString(cachedRules[index].Type.String())
		}
		return C.CString("")
	}
	return C.CString("")
}

//export getRulePayloadAt
func getRulePayloadAt(cIndex *C.uint64_t) *C.char {
	lazyLoadRules()
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules != nil {
		index := int(*cIndex)
		if index < len(cachedRules) {
			return C.CString(cachedRules[index].Payload)
		}
		return C.CString("")
	}
	return C.CString("")
}

//export getRuleProxyAt
func getRuleProxyAt(cIndex *C.uint64_t) *C.char {
	lazyLoadRules()
	rulesMutex.Lock()
	defer rulesMutex.Unlock()
	if cachedRules != nil {
		index := int(*cIndex)
		if index < len(cachedRules) {
			return C.CString(cachedRules[index].Proxy)
		}
		return C.CString("")
	}
	return C.CString("")
}

// TODO: delete a rule
// TODO: add a rule
