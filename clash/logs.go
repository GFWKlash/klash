package main

import (
	"sync"
	"time"

	"github.com/metacubex/mihomo/log"
)

// Core logs are collected into a ring buffer that the GUI polls with
// logs.poll. Pulling instead of calling back into C keeps Go free of C
// function pointers and works the same when the core runs in another
// process (iOS Network Extension).

const logCapacity = 2000

type logEntry struct {
	Seq     uint64 `json:"seq"`
	Level   int    `json:"level"` // mihomo levels: Debug=0 Info=1 Warning=2 Error=3
	Time    int64  `json:"time"`  // ms since epoch, taken when the core logged
	Message string `json:"message"`
}

var (
	logMu      sync.Mutex
	logRing    = make([]logEntry, 0, logCapacity)
	logNextSeq uint64 = 1
	logOnce    sync.Once
)

func startLogCollector() {
	logOnce.Do(func() {
		sub := log.Subscribe()
		go func() {
			for event := range sub {
				appendLog(int(event.LogLevel), event.Payload)
			}
		}()
	})
}

func appendLog(level int, message string) {
	logMu.Lock()
	defer logMu.Unlock()
	entry := logEntry{
		Seq:     logNextSeq,
		Level:   level,
		Time:    time.Now().UnixMilli(),
		Message: message,
	}
	logNextSeq++
	if len(logRing) == logCapacity {
		copy(logRing, logRing[1:])
		logRing = logRing[:logCapacity-1]
	}
	logRing = append(logRing, entry)
}

// pollLogs returns the entries newer than since and the sequence number to
// pass next time.
func pollLogs(since uint64) ([]logEntry, uint64) {
	logMu.Lock()
	defer logMu.Unlock()
	out := make([]logEntry, 0)
	for _, e := range logRing {
		if e.Seq > since {
			out = append(out, e)
		}
	}
	return out, logNextSeq - 1
}

// lastErrorLog returns the most recent error-level message, if any
func lastErrorLog() string {
	logMu.Lock()
	defer logMu.Unlock()
	for i := len(logRing) - 1; i >= 0; i-- {
		if logRing[i].Level == int(log.ERROR) {
			return logRing[i].Message
		}
	}
	return ""
}
