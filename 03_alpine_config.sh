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
for svc in zfiles/services/*; do
	chmod +x "./build/alpine-minirootfs/etc/init.d/$(basename "$svc")"
done

# Enable services (devtmpfs + OpenRC devfs/hwdrivers; no eudev/haveged)
mkdir -p ./build/alpine-minirootfs/etc/runlevels/sysinit \
	./build/alpine-minirootfs/etc/runlevels/boot
# Drop stale links from older builds (udev/haveged) so OpenRC does not warn
rm -f ./build/alpine-minirootfs/etc/runlevels/sysinit/udev \
	./build/alpine-minirootfs/etc/runlevels/sysinit/udev-trigger \
	./build/alpine-minirootfs/etc/runlevels/sysinit/udev-settle \
	./build/alpine-minirootfs/etc/runlevels/sysinit/haveged \
	./build/alpine-minirootfs/etc/runlevels/sysinit/mdev \
	./build/alpine-minirootfs/etc/runlevels/sysinit/networking
ln -fs /etc/init.d/devfs ./build/alpine-minirootfs/etc/runlevels/sysinit/devfs
ln -fs /etc/init.d/dmesg ./build/alpine-minirootfs/etc/runlevels/sysinit/dmesg
ln -fs /etc/init.d/syslog ./build/alpine-minirootfs/etc/runlevels/sysinit/syslog
ln -fs /etc/init.d/hwdrivers ./build/alpine-minirootfs/etc/runlevels/sysinit/hwdrivers
ln -fs /etc/init.d/userscripts ./build/alpine-minirootfs/etc/runlevels/sysinit/userscripts
# /run/user/<uid> for lifeboat (profile XDG_RUNTIME_DIR); no elogind
ln -fs /etc/init.d/xdg-runtime ./build/alpine-minirootfs/etc/runlevels/sysinit/xdg-runtime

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

# Passwordless doas for lifeboat
mkdir -p ./build/alpine-minirootfs/etc/doas.d
cp zfiles/doas.d/lifeboat.conf ./build/alpine-minirootfs/etc/doas.d/lifeboat.conf
chmod 600 ./build/alpine-minirootfs/etc/doas.d/lifeboat.conf

# Init process
cat zfiles/init > build/alpine-minirootfs/init
chmod +x build/alpine-minirootfs/init

# Resources into the tree before chroot ownership fixups
mkdir -p build/alpine-minirootfs/home/lifeboat
cp zfiles/README build/alpine-minirootfs/home/lifeboat/
rm -rf build/alpine-minirootfs/home/lifeboat/resources
cp -r zfiles/resources build/alpine-minirootfs/home/lifeboat/
cp zfiles/README build/alpine-minirootfs/root/
rm -rf build/alpine-minirootfs/root/resources
cp -r zfiles/resources build/alpine-minirootfs/root/

# nano config (global)
cat zfiles/nanorc > build/alpine-minirootfs/etc/nanorc

# sysctl
mkdir -p build/alpine-minirootfs/etc/sysctl.d
cat zfiles/sysctl.conf > build/alpine-minirootfs/etc/sysctl.d/lifeboat.conf

mkdir -p build/alpine-minirootfs/boot
cat zfiles/fstab > build/alpine-minirootfs/etc/fstab

# shell wrapper (optional rescue path; primary login is agetty → lifeboat)
mkdir -p build/alpine-minirootfs/usr/local/bin
cat zfiles/shw > build/alpine-minirootfs/usr/local/bin/shw
chmod +x build/alpine-minirootfs/usr/local/bin/shw

# Runtime GUI: edge repos + setup-gui (packages installed later on a live system)
mkdir -p build/alpine-minirootfs/etc/apk
cp zfiles/apk/repositories build/alpine-minirootfs/etc/apk/repositories
cp zfiles/bin/setup-gui build/alpine-minirootfs/usr/local/bin/setup-gui
chmod +x build/alpine-minirootfs/usr/local/bin/setup-gui
mkdir -p build/alpine-minirootfs/etc/bluetooth
cp zfiles/bluetooth.conf build/alpine-minirootfs/etc/bluetooth/main.conf


# Mango config from the build host ($XDG_CONFIG_HOME/mango) → lifeboat (+ root backup)
MANGO_CFG="${XDG_CONFIG_HOME:-$HOME/.config}/mango"
if [ ! -d "$MANGO_CFG" ]; then
	echo "ERROR: mango config not found at $MANGO_CFG" >&2
	echo "       Set XDG_CONFIG_HOME or create that directory, then re-run." >&2
	exit 1
fi
for home in build/alpine-minirootfs/home/lifeboat build/alpine-minirootfs/root; do
	mkdir -p "$home/.config"
	rm -rf "$home/.config/mango"
	cp -a "$MANGO_CFG" "$home/.config/mango"
	# Rewrite host XDG_CONFIG_HOME paths (e.g. ~/Personal/Config/mango/) to ~/.config/mango/
	if [ -f "$home/.config/mango/config.conf" ]; then
		sed -i 's|~/Personal/Config/mango/|~/.config/mango/|g' "$home/.config/mango/config.conf"
	fi
done
echo "Copied mango config from $MANGO_CFG"

# Remove unused top-level directories (keep home for lifeboat)
rmdir -p build/alpine-minirootfs/{mnt,media,opt,srv} 2>/dev/null || true

# Create lifeboat user (Wayland-ready groups; doas for root).
# Absolute chroot: Make's PATH often omits /usr/sbin.
unshare -mr /usr/sbin/chroot build/alpine-minirootfs /bin/ash <<'EOF'
set -e
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# seat exists once seatd is installed; create early so base is ready for GUI
grep -q '^seat:' /etc/group || addgroup -S seat

if ! id lifeboat >/dev/null 2>&1; then
	# Home already exists from the host-side copy; -H skips homedir create.
	adduser -D -H -h /home/lifeboat -s /bin/ash lifeboat
fi
# Ensure shadow line (busybox adduser -H can omit it)
grep -q '^lifeboat:' /etc/shadow || \
	echo 'lifeboat::19000:0:99999:7:::' >> /etc/shadow
passwd -d lifeboat >/dev/null

for g in wheel video audio input netdev seat; do
	grep -q "^$g:" /etc/group || continue
	addgroup lifeboat "$g" 2>/dev/null || true
done

mkdir -p /home/lifeboat
# Do NOT chown here. unshare -mr only maps uid 0, so chown lifeboat → root
# in the packed rootfs and ~ is unwritable after boot.
EOF

# Ensure /home/lifeboat exists; boot-time sysinit service xdg-runtime chowns it
# to lifeboat on tmpfs (gen_initramfs.sh remaps CONFIG_INITRAMFS_ROOT_UID=1000 -> 0).
mkdir -p build/alpine-minirootfs/home/lifeboat
chmod 755 build/alpine-minirootfs/home/lifeboat

# /tmp must be world-writable sticky (build host uid ownership is 755 otherwise)
mkdir -p ./build/alpine-minirootfs/tmp
chmod 1777 ./build/alpine-minirootfs/tmp

# create login.defs to avoid errors
touch ./build/alpine-minirootfs/etc/login.defs
