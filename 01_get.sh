#!/bin/sh
set -e

# Alpine edge minirootfs (dynamic) + kernel.org latest non-EOL stable (dynamic).
# Pin the kernel with KERNEL_VER=7.3.6 or KERNEL_VER=linux-7.3.6.

alpineedgeurl="https://cdn.alpinelinux.org/alpine/edge/releases/x86_64"

# KERNEL_VER: unset → latest non-EOL stable from kernel.org
#            set to e.g. 7.3.6 or linux-7.3.6 to pin
resolve_kernel_ver() {
	if [ -n "$KERNEL_VER" ]; then
		echo "$KERNEL_VER" | sed 's/^linux-//'
		return
	fi
	ver=
	if command -v jq >/dev/null 2>&1; then
		ver=$(wget -qO- https://www.kernel.org/releases.json |
			jq -r '[.releases[] | select(.moniker=="stable" and .iseol==false)][0].version')
	elif command -v python3 >/dev/null 2>&1; then
		ver=$(wget -qO- https://www.kernel.org/releases.json | python3 -c '
import json, sys
releases = json.load(sys.stdin)["releases"]
print(next(r["version"] for r in releases
           if r.get("moniker") == "stable" and not r.get("iseol")))
')
	else
		echo "ERROR: need jq or python3 to resolve latest kernel (or set KERNEL_VER)" >&2
		exit 1
	fi
	[ -n "$ver" ] && [ "$ver" != "null" ] || {
		echo "ERROR: could not resolve stable kernel version from kernel.org" >&2
		exit 1
	}
	echo "$ver"
}

mkdir -p build
cd build

##########################
# Alpine edge minirootfs
##########################

if [ ! -d alpine-minirootfs ]; then
	alpineminirootfsfile=$(wget -qO- "$alpineedgeurl/latest-releases.yaml" |
		grep -oE 'alpine-minirootfs-[0-9][^[:space:]]*-x86_64\.tar\.gz' | head -n1)
	[ -n "$alpineminirootfsfile" ] || {
		echo "ERROR: could not resolve edge minirootfs filename" >&2
		exit 1
	}
	echo "Using Alpine edge snapshot: $alpineminirootfsfile"

	wget -c "$alpineedgeurl/$alpineminirootfsfile"
	mkdir alpine-minirootfs
	tar -C ./alpine-minirootfs -xf "$alpineminirootfsfile"
fi

##########################
# Linux kernel
##########################

kver=$(resolve_kernel_ver)
linuxver="linux-$kver"
kmajor=$(echo "$kver" | cut -d. -f1)
ktarball="$linuxver.tar.xz"
kurl="https://cdn.kernel.org/pub/linux/kernel/v${kmajor}.x/$ktarball"

current=
[ -L linux ] && current=$(readlink linux)

if [ "$current" != "$linuxver" ] || [ ! -d "$linuxver" ]; then
	echo "Using kernel: $linuxver"
	if [ ! -d "$linuxver" ]; then
		wget -c "$kurl"
		tar -xf "$ktarball"
	fi
	rm -f linux
	ln -s "$linuxver" linux
fi
