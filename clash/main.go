// Klash embedded core: mihomo built as a C archive.
//
// The whole C ABI is one function, klashCall (see api.go): the GUI sends
// a JSON request {"method": "...", "params": {...}} and gets back
// {"ok": true, "result": ...} or {"ok": false, "error": "..."}. A single
// JSON entry point keeps the ABI stable, lets the same requests be relayed
// unchanged to a core running in another process (the iOS Network
// Extension), and removes the per-field getters the GUI used to call once
// per row and role.
//
// mihomo's REST controller is never started: everything goes through
// klashCall, so no local port can be used to control the core.
package main

import "C"

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"syscall"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	P "github.com/metacubex/mihomo/listener"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
	"github.com/phayes/freeport"
)

var (
	// Serialises start / stop / reload; queries don't need it
	lifecycleMu sync.Mutex
	// Guards the core state the handlers read: the proxy, rule and
	// provider tables, the listeners and the general config, all of which
	// start / stop / reload replace. Queries take it shared and the
	// lifecycle takes it exclusively, so none of them iterates a table
	// while it is being rebuilt - a concurrent map read and write is a
	// fatal Go error that no recover can catch. Handlers must never take
	// lifecycleMu while holding it.
	stateMu sync.RWMutex
	running bool
	// TUN file descriptor handed over by the platform VPN service (Android
	// VpnService, iOS packet tunnel); 0 when the core runs without TUN.
	// Remembered so a profile reload keeps the tunnel up.
	tunFd int
)

func checkPortAvailable(port int) bool {
	if port < 1 || port > 65534 {
		return false
	}
	for _, addr := range []string{":", "127.0.0.1:"} {
		l, err := net.Listen("tcp", addr+strconv.Itoa(port))
		if err != nil {
			log.Warnln("check port fail %s%d", addr, port)
			return false
		}
		_ = l.Close()
	}
	return true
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

func readConfig(path string) ([]byte, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if len(data) == 0 {
		return nil, fmt.Errorf("configuration file %s is empty", path)
	}
	return data, nil
}

// applyKlashOverrides adjusts a parsed profile to the way Klash runs the
// core. It is applied on every start and every reload so a profile switch
// cannot re-enable what Klash turns off.
func applyKlashOverrides(raw *config.RawConfig) {
	// No REST controller, no web UI: the GUI talks through klashCall
	raw.ExternalController = ""
	raw.ExternalControllerTLS = ""
	raw.ExternalControllerUnix = ""
	raw.ExternalControllerPipe = ""
	raw.ExternalUI = ""
	raw.Secret = ""

	// Persist selected proxies between runs (cache.db under the home dir)
	raw.Profile.StoreSelected = true

	if tunFd > 0 {
		// The platform created the interface and owns routing; mihomo only
		// reads and writes packets on the descriptor
		raw.Tun.Enable = true
		raw.Tun.FileDescriptor = tunFd
		raw.Tun.AutoRoute = false
		raw.Tun.AutoDetectInterface = false
		raw.Tun.AutoRedirect = false
		// gVisor needs no knowledge of the interface addresses the
		// platform assigned, unlike the system / mixed stacks
		raw.Tun.Stack = constant.TunGvisor
		if len(raw.Tun.DNSHijack) == 0 {
			raw.Tun.DNSHijack = []string{"any:53"}
		}
		// DNS hijacking needs mihomo's resolver; profiles written for
		// system-proxy use often leave it off
		if !raw.DNS.Enable {
			raw.DNS.Enable = true
			if len(raw.DNS.NameServer) == 0 {
				raw.DNS.NameServer = []string{"223.5.5.5", "1.1.1.1"}
			}
		}
	} else {
		raw.Tun.Enable = false
	}
}

// closeTunFd closes a TUN descriptor the platform handed over when the
// start fails before mihomo's TUN listener takes it over: a leaked
// descriptor keeps the VPN interface up with nobody reading it.
func closeTunFd(fd int) {
	if fd > 0 {
		syscall.Close(fd)
	}
}

// startCore loads the config file and applies it. It returns the mixed
// port the profile asked for next to the one actually bound.
func startCore(path string, checkPort bool, fd int) (requested, actual int, err error) {
	lifecycleMu.Lock()
	defer lifecycleMu.Unlock()
	stateMu.Lock()
	defer stateMu.Unlock()

	constant.SetConfig(path)
	buf, err := readConfig(path)
	if err != nil {
		closeTunFd(fd)
		return 0, 0, err
	}

	raw, err := config.UnmarshalRawConfig(buf)
	if err != nil {
		closeTunFd(fd)
		return 0, 0, err
	}

	if raw.MixedPort == 0 {
		switch {
		case raw.Port > 0:
			raw.MixedPort, raw.Port = raw.Port, 0
		case raw.SocksPort > 0:
			raw.MixedPort, raw.SocksPort = raw.SocksPort, 0
		default:
			raw.MixedPort = 7890
		}
	}
	if raw.SocksPort == raw.MixedPort {
		raw.SocksPort = 0
	}
	if raw.Port == raw.MixedPort {
		raw.Port = 0
	}

	requested = raw.MixedPort
	if checkPort && !checkPortAvailable(raw.MixedPort) {
		raw.MixedPort = fallbackPort(raw.MixedPort)
	}

	// The descriptor mihomo gets: a copy where the platform handed the
	// original over (Android, see tunfd_android.go), else the original
	coreFd := fd
	if fd > 0 && tunFdHandedOver {
		if coreFd, err = copyTunFd(fd); err != nil {
			closeTunFd(fd)
			return 0, 0, fmt.Errorf("cannot take over the TUN descriptor: %w", err)
		}
	}
	// Once the start is decided, the handed-over original has done its job
	releaseOriginal := func() {
		if coreFd != fd {
			closeTunFd(fd)
		}
	}

	tunFd = coreFd
	applyKlashOverrides(raw)

	cfg, err := config.ParseRawConfig(raw)
	if err != nil {
		// Remembered above but no listener owns the descriptor yet
		tunFd = 0
		closeTunFd(coreFd)
		releaseOriginal()
		return 0, 0, err
	}

	executor.ApplyConfig(cfg, true)

	// mihomo only logs a TUN failure and carries on as a plain proxy; for
	// the VPN that is a dead tunnel, so report it as a failed start.
	// ReCreateTun leaves Enable unset in the last config when it failed.
	if fd > 0 && !P.GetTunConf().Enable {
		reason := lastErrorLog()
		stopCoreLocked()
		// A listener that failed after wrapping the copy closed it; one
		// that failed before never took it, and it would keep the
		// interface up with nobody reading it
		if coreFd != fd && sameOpenFile(coreFd, fd) {
			closeTunFd(coreFd)
		}
		releaseOriginal()
		if reason == "" {
			reason = "the TUN interface could not be started"
		}
		return 0, 0, fmt.Errorf("%s", reason)
	}

	releaseOriginal()
	running = true
	return requested, cfg.General.MixedPort, nil
}

// reloadCore switches the running core to another profile without
// recreating the inbound listeners (ports stay as they are).
func reloadCore(path string) error {
	lifecycleMu.Lock()
	defer lifecycleMu.Unlock()
	stateMu.Lock()
	defer stateMu.Unlock()

	if !running {
		// Reloading would recreate listeners around a core that is not
		// there, as with config.patch; the app records the choice and
		// loads it at the next start instead.
		return fmt.Errorf("the core is not running")
	}

	buf, err := readConfig(path)
	if err != nil {
		return err
	}
	raw, err := config.UnmarshalRawConfig(buf)
	if err != nil {
		return err
	}
	applyKlashOverrides(raw)
	cfg, err := config.ParseRawConfig(raw)
	if err != nil {
		return err
	}

	constant.SetConfig(path)
	executor.ApplyConfig(cfg, false)
	return nil
}

func stopCore() {
	lifecycleMu.Lock()
	defer lifecycleMu.Unlock()
	stateMu.Lock()
	defer stateMu.Unlock()
	stopCoreLocked()
}

func stopCoreLocked() {
	// executor.Shutdown alone only closes the TUN listener: the proxy
	// ports would stay open and keep forwarding. Close every inbound and
	// every live connection so "stopped" means stopped.
	P.ReCreateMixed(0, tunnel.Tunnel)
	P.ReCreateHTTP(0, tunnel.Tunnel)
	P.ReCreateSocks(0, tunnel.Tunnel)
	P.ReCreateRedir(0, tunnel.Tunnel)
	P.ReCreateTProxy(0, tunnel.Tunnel)
	P.ReCreateShadowSocks("", tunnel.Tunnel)
	P.ReCreateVmess("", tunnel.Tunnel)
	P.PatchTunnel(nil, tunnel.Tunnel)
	P.PatchInboundListeners(nil, tunnel.Tunnel, true)
	executor.Shutdown()
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		_ = c.Close()
		return true
	})
	tunFd = 0
	running = false
}

func initCore(home string) {
	constant.SetHomeDir(home)
	constant.SetConfig(filepath.Join(home, "config.yaml"))
	startLogCollector()
}

func main() {
}
