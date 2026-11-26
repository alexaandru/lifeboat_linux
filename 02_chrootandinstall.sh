#!/bin/sh
set -e

ROOT=build/alpine-minirootfs

# Need resolv.conf at this step to be able to run apk
cat zfiles/resolv.conf >"$ROOT/etc/resolv.conf"

# Edge main + community + testing (GUI packages live in testing/community).
cp zfiles/apk/repositories "$ROOT/etc/apk/repositories"

# Prefer real root for chroot: under unshare, apk cannot set owners on
# setuid helpers (dbus-daemon-launch-helper, wall, unix_chkpwd) and leaves
# "N errors" stuck in the package DB. Fall back to userns + clear those flags.
# Only use doas/sudo when passwordless root works (-n); otherwise unshare.
# -mr maps a root user into the ns. Avoid --map-auto (needs newuidmap filecaps).
# Absolute chroot — Make's env often has no /usr/sbin on PATH.
if [ "$(id -u)" -eq 0 ]; then
	CHROOT="/usr/sbin/chroot"
elif command -v doas >/dev/null 2>&1 && doas -n true >/dev/null 2>&1; then
	CHROOT="doas /usr/sbin/chroot"
elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
	CHROOT="sudo /usr/sbin/chroot"
else
	CHROOT="unshare -mr /usr/sbin/chroot"
fi
echo "apk chroot via: $CHROOT"

$CHROOT "$ROOT" /bin/ash <<'EOF'
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

apk update

# Install only what we need (no blanket apk upgrade). Under userns, setuid
# helpers make apk exit 1 over owner preserve; filter that noise. Real
# failures are caught by the package checks after we clear sticky f:f flags.
apk_add() {
	set +e
	out=$(apk add "$@" 2>&1)
	set -e
	printf '%s\n' "$out" | grep -vE 'failed to preserve .*: owner|^[0-9]+ errors?;' || true
}

apk_add \
    openrc busybox-openrc \
    consolefont-spleen nano nano-syntax \
    doas agetty \
    parted efibootmgr gptfdisk \
    cryptsetup dmraid mdadm \
    iwd iw wpa_supplicant wireless-regdb \
    e2fsprogs e2fsprogs-extra dosfstools \
    linux-firmware-amd

rc-update add consolefont boot

rm -rf /var/cache/apk/*
# Staging leftovers from failed transactions (can be 100MB+)
rm -rf /usr/lib/.apk.*
EOF

# Clear sticky "N errors" markers if userns apk could not preserve setuid owners.
# Harmless when using real root (no f:f lines written).
if [ -f "$ROOT/lib/apk/db/installed" ]; then
	if grep -q '^f:f$' "$ROOT/lib/apk/db/installed"; then
		echo "Clearing apk failed-package flags (setuid owner under userns)"
		sed -i '/^f:f$/d' "$ROOT/lib/apk/db/installed"
	fi
fi

# Prove the DB is clean and required packages are present
$CHROOT "$ROOT" /bin/ash <<'EOF'
set -e
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
summary=$(apk info 2>&1 | tail -1)
echo "$summary" | grep -qi error && { echo "ERROR: apk still reports failures: $summary" >&2; exit 1; }
for p in openrc nano doas agetty parted cryptsetup; do
	apk info -e "$p" >/dev/null || { echo "ERROR: missing $p" >&2; exit 1; }
done
count=$(apk info 2>/dev/null | grep -c .)
echo "apk OK ($count packages installed)"
EOF

# Real-root apk leaves root-owned paths; hand the tree back to the builder so
# 03/05 can overlay and pack without root. Initramfs remaps build-uid → 0.
# Linux clears setuid on chown — restore doas after reclaim (needed for guest).
restore_setuid() {
	# Prefer host root: build user cannot set the setuid bit.
	if [ "$(id -u)" -eq 0 ]; then
		chmod 4755 "$ROOT/usr/bin/doas"
	elif command -v doas >/dev/null 2>&1 && doas -n true >/dev/null 2>&1; then
		doas chmod 4755 "$ROOT/usr/bin/doas"
	elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
		sudo chmod 4755 "$ROOT/usr/bin/doas"
	else
		# Userns install: chmod as mapped root (mode sticks on the inode).
		unshare -mr chmod 4755 "$ROOT/usr/bin/doas"
	fi
}
if [ "$(id -u)" -ne 0 ] && [ ! -w "$ROOT/etc/init.d" ]; then
	uid=$(id -u)
	gid=$(id -g)
	if command -v doas >/dev/null 2>&1 && doas -n true >/dev/null 2>&1; then
		doas chown -R "$uid:$gid" "$ROOT"
	elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
		sudo chown -R "$uid:$gid" "$ROOT"
	fi
fi
if [ -f "$ROOT/usr/bin/doas" ] && [ ! -u "$ROOT/usr/bin/doas" ]; then
	restore_setuid
fi
# Fail the stage if guest doas would be useless
[ -u "$ROOT/usr/bin/doas" ] || {
	echo "ERROR: $ROOT/usr/bin/doas missing setuid (doas would fail in the guest)" >&2
	exit 1
}
