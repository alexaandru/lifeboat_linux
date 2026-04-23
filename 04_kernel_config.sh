#!/bin/sh

set -e

# Host BC_ENV_ARGS (personal bc.rc) must not break kernel kconfig/bc.
unset BC_ENV_ARGS

cd ./build/linux

echo "----------------------------------------------------"
echo -e "Generating default config...\n"
nice -19 make -s defconfig

echo -e "Customizing kernel config...\n"
cat >../config.initramfs_root <<EOF
CONFIG_INITRAMFS_ROOT_UID=$(id -u)
CONFIG_INITRAMFS_ROOT_GID=$(id -g)
EOF

FRAGMENTS="../config.initramfs_root ../../zfiles/config.minimal"
if [ -f ../../zfiles/config.local ]; then
  echo "Including machine-local overlay: zfiles/config.local"
  FRAGMENTS="$FRAGMENTS ../../zfiles/config.local"
fi
nice -19 ./scripts/kconfig/merge_config.sh .config $FRAGMENTS
