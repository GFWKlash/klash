package main

import (
	"C"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/hub/route"
	"github.com/metacubex/mihomo/log"
	"github.com/oschwald/geoip2-golang"
	"github.com/phayes/freeport"
)

func isAddrValid(addr string) bool {
	if addr != "" {
		comps := strings.Split(addr, ":")
		v := comps[len(comps)-1]
		if port, err := strconv.Atoi(v); err == nil {
			if port > 0 && port < 65535 {
				return checkPortAvailable(port)
			}
		}
	}
	return false
}

func checkPortAvailable(port int) bool {
	if port < 1 || port > 65534 {
		return false
	}
	addr := ":"
	l, err := net.Listen("tcp", addr+strconv.Itoa(port))
	if err != nil {
		log.Warnln("check port fail 0.0.0.0:%d", port)
		return false
	}
	_ = l.Close()

	addr = "127.0.0.1:"
	l, err = net.Listen("tcp", addr+strconv.Itoa(port))
	if err != nil {
		log.Warnln("check port fail 127.0.0.1:%d", port)
		return false
	}
	_ = l.Close()
	log.Infoln("check port %d success", port)
	return true
}

//export setClashHomeDir
func setClashHomeDir(path *C.char) {
	constant.SetHomeDir(C.GoString(path))
}

//export initClashCore
func initClashCore() {
	configFile := filepath.Join(constant.Path.HomeDir(), constant.Path.Config())
	constant.SetConfig(configFile)
}

//export getClashConfigPath
func getClashConfigPath() *C.char {
	return C.CString(constant.Path.Config())
}

//export setClashConfigFile
// Overrides the config file path used by the next run() (profile support).
func setClashConfigFile(path *C.char) {
	constant.SetConfig(C.GoString(path))
}

func readConfig(path string) ([]byte, error) {
	if _, err := os.Stat(path); os.IsNotExist(err) {
		return nil, err
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if len(data) == 0 {
		return nil, fmt.Errorf("Configuration file %s is empty", path)
	}
	return data, err
}

// parseDefaultConfigThenStart also returns the mixed port the config asked
// for, so the GUI can tell the user when the core had to bind another one.
func parseDefaultConfigThenStart(checkPort, allowLan bool) (*config.Config, int, error) {
	buf, err := readConfig(constant.Path.Config())
	if err != nil {
		return nil, 0, err
	}

	rawCfg, err := config.UnmarshalRawConfig(buf)
	if err != nil {
		return nil, 0, err
	}

	if rawCfg.MixedPort == 0 {
		if rawCfg.Port > 0 {
			rawCfg.MixedPort = rawCfg.Port
			rawCfg.Port = 0
		} else if rawCfg.SocksPort > 0 {
			rawCfg.MixedPort = rawCfg.SocksPort
			rawCfg.SocksPort = 0
		} else {
			rawCfg.MixedPort = 7890
		}

		if rawCfg.SocksPort == rawCfg.MixedPort {
			rawCfg.SocksPort = 0
		}

		if rawCfg.Port == rawCfg.MixedPort {
			rawCfg.Port = 0
		}

	}

	requestedMixedPort := rawCfg.MixedPort

	rawCfg.ExternalUI = ""
	// Persist selected proxies between runs (cache.db under the home dir)
	rawCfg.Profile.StoreSelected = true
	if checkPort {
		if !isAddrValid(rawCfg.ExternalController) {
			port, err := freeport.GetFreePort()
			if err != nil {
				return nil, 0, err
			}
			rawCfg.ExternalController = "127.0.0.1:" + strconv.Itoa(port)
			rawCfg.Secret = ""
		}
		rawCfg.AllowLan = allowLan

		if !checkPortAvailable(rawCfg.MixedPort) {
			rawCfg.MixedPort = fallbackPort(rawCfg.MixedPort)
		}
	}

	cfg, err := config.ParseRawConfig(rawCfg)
	if err != nil {
		return nil, 0, err
	}

	// mihomo replaced route.Start(addr, secret) with ReCreateServer; the REST
	// controller must be up before ApplyConfig, mirroring hub.ApplyConfig.
	route.ReCreateServer(&route.Config{
		Addr:    cfg.Controller.ExternalController,
		Secret:  cfg.Controller.Secret,
		IsDebug: cfg.General.LogLevel == log.DEBUG,
	})
	executor.ApplyConfig(cfg, true)

	// The lazy C-ABI caches may have been populated before the core started
	// (or by a previous config); refresh them so the GUI reads fresh data.
	forceUpdateGeneralConfig()
	forceUpdateProxies()
	forceUpdateRules()

	return cfg, requestedMixedPort, nil
}

// fallbackPort picks a replacement for a busy port. The next few ports are
// tried first so the result stays stable across launches (apps configured
// by hand keep working more often than with a random port); a random free
// port is the last resort.
func fallbackPort(busy int) int {
	for p := busy + 1; p <= busy+10 && p < 65535; p++ {
		if checkPortAvailable(p) {
			return p
		}
	}
	if port, err := freeport.GetFreePort(); err == nil {
		return port
	}
	return busy
}

//export verifyClashConfig
func verifyClashConfig(content *C.char) *C.char {

	b := []byte(C.GoString(content))
	cfg, err := executor.ParseWithBytes(b)
	if err != nil {
		return C.CString(err.Error())
	}

	if len(cfg.Proxies) < 1 {
		return C.CString("No proxy found in config")
	}
	return C.CString("success")
}

//export run
func run(checkConfig, allowLan bool) *C.char {
	cfg, requestedMixedPort, err := parseDefaultConfigThenStart(checkConfig, allowLan)
	if err != nil {
		return C.CString(err.Error())
	}

	portInfo := map[string]interface{}{
		"externalController": cfg.Controller.ExternalController,
		"secret":             cfg.Controller.Secret,
		"requestedMixedPort": requestedMixedPort,
		"mixedPort":          cfg.General.MixedPort,
	}

	jsonString, err := json.Marshal(portInfo)
	if err != nil {
		return C.CString(err.Error())
	}

	return C.CString(string(jsonString))
}

//export setUIPath
func setUIPath(path *C.char) {
	route.SetUIPath(C.GoString(path))
}

//export stopClashCore
// Stops the core listeners; restart with run(). Note this does not stop the
// REST controller nor unload proxies.
func stopClashCore() {
	executor.Shutdown()
}

//export clashUpdateConfig
func clashUpdateConfig(path *C.char) *C.char {
	cfg, err := executor.ParseWithPath(C.GoString(path))
	if err != nil {
		return C.CString(err.Error())
	}
	// Note: with force=false the REST controller address is not recreated;
	// profile switching should keep the same external-controller.
	executor.ApplyConfig(cfg, false)

	forceUpdateGeneralConfig()
	forceUpdateProxies()
	forceUpdateRules()

	return C.CString("success")
}

//export clashGetConfigs
func clashGetConfigs() *C.char {
	general := executor.GetGeneral()
	jsonString, err := json.Marshal(general)
	if err != nil {
		return C.CString(err.Error())
	}
	return C.CString(string(jsonString))
}

//export verifyGEOIPDataBase
func verifyGEOIPDataBase() bool {
	mmdb, err := geoip2.Open(constant.Path.MMDB())
	if err != nil {
		log.Warnln("mmdb fail:%s", err.Error())
		return false
	}

	_, err = mmdb.Country(net.ParseIP("114.114.114.114"))
	if err != nil {
		log.Warnln("mmdb lookup fail:%s", err.Error())
		return false
	}
	return true
}

//export getClashVersion
func getClashVersion() *C.char {
	return C.CString(constant.Version)
}

func main() {
}
