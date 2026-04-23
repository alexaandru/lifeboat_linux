#!/bin/sh
set -e

# Configure hostname
HOSTNAME=lifeboat
echo "$HOSTNAME" > build/alpine-minirootfs/etc/hostname
# Replace any previous lifeboat hosts line so re-runs stay idempotent
if [ -f build/alpine-minirootfs/etc/hosts ]; then
  grep -v '[[:space:]]lifeboat[[:space:]]' build/alpine-minirootfs/etc/hosts > build/alpine-minirootfs/etc/hosts.tmp || true
  mv build/alpine-minirootfs/etc/hosts.tmp build/alpine-minirootfs/etc/hosts
fi
echo "127.0.0.1     $HOSTNAME   $HOSTNAME" >> build/alpine-minirootfs/etc/hosts

# Install custom services
cp -p zfiles/services/* ./build/alpine-minirootfs/etc/init.d/

# Enable services (devtmpfs + OpenRC devfs/hwdrivers; no eudev/haveged)
mkdir -p ./build/alpine-minirootfs/etc/runlevels/boot
ln -fs /etc/init.d/devfs ./build/alpine-minirootfs/etc/runlevels/sysinit/devfs
ln -fs /etc/init.d/dmesg ./build/alpine-minirootfs/etc/runlevels/sysinit/dmesg
ln -fs /etc/init.d/syslog ./build/alpine-minirootfs/etc/runlevels/sysinit/syslog
ln -fs /etc/init.d/hwdrivers ./build/alpine-minirootfs/etc/runlevels/sysinit/hwdrivers
ln -fs /etc/init.d/userscripts ./build/alpine-minirootfs/etc/runlevels/sysinit/userscripts

# Force-load common USB ethernet modules early (before networking runs)
ln -fs /etc/init.d/modules ./build/alpine-minirootfs/etc/runlevels/sysinit/modules

# ethwait blocks until eth0/eth1 appears, then networking brings it up (USB dongle delay)
ln -fs /etc/init.d/ethwait ./build/alpine-minirootfs/etc/runlevels/boot/ethwait
ln -fs /etc/init.d/networking ./build/alpine-minirootfs/etc/runlevels/boot/networking

# Console font (spleen from zfiles/consolefont → /etc/conf.d/consolefont)
ln -fs /etc/init.d/consolefont ./build/alpine-minirootfs/etc/runlevels/boot/consolefont

# Copy customized config files
cat zfiles/shadow > build/alpine-minirootfs/etc/shadow
cat zfiles/inittab > build/alpine-minirootfs/etc/inittab
cat zfiles/interfaces > build/alpine-minirootfs/etc/network/interfaces
cat zfiles/modules > build/alpine-minirootfs/etc/modules
cat zfiles/profile > build/alpine-minirootfs/etc/profile
cat zfiles/motd > build/alpine-minirootfs/etc/motd
mkdir -p build/alpine-minirootfs/etc/conf.d
cat zfiles/consolefont > build/alpine-minirootfs/etc/conf.d/consolefont

# Init process
cat zfiles/init > build/alpine-minirootfs/init
chmod +x build/alpine-minirootfs/init

# Resources for the user
cp zfiles/README build/alpine-minirootfs/root/
cp -r zfiles/resources build/alpine-minirootfs/root/

# nano config (global)
cat zfiles/nanorc > build/alpine-minirootfs/etc/nanorc

# sysctl
cat zfiles/sysctl.conf > build/alpine-minirootfs/etc/sysctl.d/lifeboat.conf

mkdir -p build/alpine-minirootfs/boot
cat zfiles/fstab > build/alpine-minirootfs/etc/fstab

# shell wrapper
cat zfiles/shw > build/alpine-minirootfs/usr/local/bin/shw
chmod +x build/alpine-minirootfs/usr/local/bin/shw

# Remove unused top-level directories
rmdir -p build/alpine-minirootfs/{home,mnt,media,opt,srv} 2>/dev/null || true

# create login.defs to avoid errors
touch ./build/alpine-minirootfs/etc/login.defs
