//go:build android

package main

import "syscall"

// Android hands the TUN descriptor over for good (VpnService detachFd), so
// the core owns closing it. mihomo closes the descriptor it wraps when its
// TUN listener fails or stops, but a listener that fails before wrapping
// it (a bad tun option in the profile) never does. The core therefore gives
// mihomo a copy and keeps the original, which it closes itself once the
// start is decided; the copy is closed by mihomo, or below when mihomo
// never took it.
const tunFdHandedOver = true

func copyTunFd(fd int) (int, error) {
	dup, err := syscall.Dup(fd)
	if err != nil {
		return 0, err
	}
	syscall.CloseOnExec(dup)
	return dup, nil
}

// sameOpenFile reports whether fd is still open on the file that original
// refers to: a descriptor number mihomo closed may already be reused by an
// unrelated socket, which must not be closed in its place.
func sameOpenFile(fd, original int) bool {
	var a, b syscall.Stat_t
	if syscall.Fstat(fd, &a) != nil || syscall.Fstat(original, &b) != nil {
		return false
	}
	return a.Dev == b.Dev && a.Ino == b.Ino
}
