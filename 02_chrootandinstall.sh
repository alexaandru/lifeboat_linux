#!/bin/sh
set -e

# Need resolv.conf at this step to be able to run apk
cat zfiles/resolv.conf >build/alpine-minirootfs/etc/resolv.conf

# -mr maps a root user into the ns. Avoid --map-auto: it needs newuidmap
# filecaps and fails on hosts where those are missing. Use an absolute
# chroot path — Make's env often has no /usr/sbin on PATH.
unshare -mr /usr/sbin/chroot build/alpine-minirootfs /bin/ash <<'EOF'
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

apk update
apk upgrade

apk add \
    openrc busybox-openrc \
    consolefont-spleen nano nano-syntax \
    parted efibootmgr gptfdisk \
    cryptsetup dmraid mdadm \
    iwd iw wpa_supplicant wireless-regdb \
    e2fsprogs e2fsprogs-extra dosfstools \
    linux-firmware-amd

rc-update add consolefont boot

rm /var/cache/apk/*
EOF
