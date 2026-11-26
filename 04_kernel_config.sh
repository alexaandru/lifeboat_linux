#!/bin/sh
set -e

# Host BC_ENV_ARGS (personal bc.rc) must not break kernel kconfig/bc.
unset BC_ENV_ARGS

cd ./build/linux

echo "----------------------------------------------------"
echo "Generating default config..."
nice -19 make -s defconfig

# Truncate each run — appending UID/GID lines every run accumulates duplicates
{
	echo "CONFIG_INITRAMFS_ROOT_UID=$(id -u)"
	echo "CONFIG_INITRAMFS_ROOT_GID=$(id -g)"
} > ../config.initramfs_root

FRAGMENTS="../config.initramfs_root ../../zfiles/config.minimal"
if [ -f ../../zfiles/config.local ]; then
	echo "Including machine-local overlay: zfiles/config.local"
	FRAGMENTS="$FRAGMENTS ../../zfiles/config.local"
fi

echo "Customizing kernel config..."
# -Q: quiet "redefined by fragment" lines (expected when overriding defconfig).
# Drop merge_config's post-olddefconfig WARNINGs: almost all are dependency
# fallout from defconfig. Real fragment problems still show up when verifying
# .config below.
nice -19 ./scripts/kconfig/merge_config.sh -Q .config $FRAGMENTS 2>&1 | \
	grep -vE '^(WARNING:|Requested value:|Actual value:|Previous value:|New value:)' || true

# Sanity-check symbols we care about from fragments
fail=
for sym_expect in \
	'CONFIG_KERNEL_ZSTD=y' \
	'CONFIG_INITRAMFS_SOURCE="../alpine-minirootfs"' \
	'CONFIG_DRM_SIMPLEDRM=y' \
	'CONFIG_DRM_I915=m'
do
	if ! grep -qxF "$sym_expect" .config; then
		echo "ERROR: expected in .config: $sym_expect" >&2
		fail=1
	fi
done
if [ -f ../../zfiles/config.local ]; then
	for want in CONFIG_DRM_AMDGPU=y CONFIG_DRM_AMDGPU=m; do
		if grep -q "^$want$" ../../zfiles/config.local && ! grep -qxF "$want" .config; then
			echo "ERROR: config.local requested $want but it is not set" >&2
			fail=1
		fi
	done
fi
[ -z "$fail" ] || exit 1
echo "Kernel config OK."
