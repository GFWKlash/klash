//go:build !android

package main

// Elsewhere the descriptor is not handed over: on iOS it belongs to the
// Network Extension's packet flow, which must keep it (see tunfd_android.go).
const tunFdHandedOver = false

func copyTunFd(fd int) (int, error) { return fd, nil }

func sameOpenFile(fd, original int) bool { return false }
