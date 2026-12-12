//go:build !windows

package main

import "time"

var start = time.Now()

// the monotonic clock, read as nanoseconds since the harness started
func nowNS() int64 {
	return int64(time.Since(start))
}
