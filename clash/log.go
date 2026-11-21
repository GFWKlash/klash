package main

//#include "klash_bridge.h"
import "C"

import (
	"encoding/json"

	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

var (
	enableRedirect = false
)

//export redirectLogToKlash
func redirectLogToKlash() {
	enableRedirect = true
	go func() {
		sub := log.Subscribe()
		defer log.UnSubscribe(sub)

		for item := range sub {
			if !enableRedirect {
				break
			}

			msg := item

			payload := C.CString(msg.Payload)

			switch msg.LogLevel {
			case log.INFO:
				C.klash_log_info(payload)
			case log.ERROR:
				C.klash_log_error(payload)
			case log.WARNING:
				C.klash_log_warn(payload)
			case log.DEBUG:
				C.klash_log_debug(payload)
			case log.SILENT:
				C.klash_log_verbose(payload)
			}
		}
	}()
}

//export stopRedirectLogToKlash
func stopRedirectLogToKlash() {
	enableRedirect = false
}

//export getRealtimeTrafficStatistic
func getRealtimeTrafficStatistic(upload, download *C.uint64_t) {
	up, down := statistic.DefaultManager.Now()

	*upload = C.uint64_t(up)
	*download = C.uint64_t(down)
}

//export getTotalTrafficStatistic
func getTotalTrafficStatistic(upload, download *C.uint64_t) {
	snapshot := statistic.DefaultManager.Snapshot()

	*upload = C.uint64_t(snapshot.UploadTotal)
	*download = C.uint64_t(snapshot.DownloadTotal)
}

//export resetTrafficStatistic
func resetTrafficStatistic() {
	statistic.DefaultManager.ResetStatistic()
}

//export getConnectionsSnapshot
// JSON snapshot of the active connections, same shape as the REST
// /connections endpoint. Returns an error string on marshalling failure.
func getConnectionsSnapshot() *C.char {
	snapshot := statistic.DefaultManager.Snapshot()

	data, err := json.Marshal(snapshot)
	if err != nil {
		return C.CString(err.Error())
	}
	return C.CString(string(data))
}

//export closeConnection
// Close an active connection by its id (uuid from the snapshot).
func closeConnection(id *C.char) bool {
	tracker := statistic.DefaultManager.Get(C.GoString(id))
	if tracker == nil {
		return false
	}
	return tracker.Close() == nil
}

//export getConfigLogLevel
func getConfigLogLevel(level *C.int32_t) {
	getConfigLogLevelImpl(level)
}

//export setConfigLogLevel
func setConfigLogLevel(level *C.int32_t) bool {
	return setConfigLogLevelImpl(level)
}
