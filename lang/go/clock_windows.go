// windows: go's monotonic clock there advances with the interrupt tick, too
// coarse for a short repetition, so the harness reads QueryPerformanceCounter,
// the clock the c harness reads
package main

import (
	"syscall"
	"unsafe"
)

var (
	kernel32 = syscall.NewLazyDLL("kernel32.dll")
	qpc      = kernel32.NewProc("QueryPerformanceCounter")
	qpf      = kernel32.NewProc("QueryPerformanceFrequency")
	freq     int64
)

func nowNS() int64 {
	if freq == 0 {
		qpf.Call(uintptr(unsafe.Pointer(&freq)))
	}
	var count int64
	qpc.Call(uintptr(unsafe.Pointer(&count)))
	return count/freq*1000000000 + count%freq*1000000000/freq
}
