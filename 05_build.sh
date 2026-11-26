#!/bin/sh

set -e

# Host BC_ENV_ARGS (personal bc.rc) must not break kernel's bc invocations.
unset BC_ENV_ARGS

cd ./build

# RootFS variables
ROOTFS="alpine-minirootfs"
CACHEPATH="$ROOTFS/var/cache/apk/"
SHELLHISTORY="$ROOTFS/root/.ash_history"
DEVCONSOLE="$ROOTFS/dev/console"
MODULESPATH="$ROOTFS/lib/modules/"
DEVURANDOM="$ROOTFS/dev/urandom"

# Kernel variables — follow the linux symlink (not an arbitrary leftover linux-* dir)
KERNELPATH="linux"
KERNELVERSION="$(readlink "$KERNELPATH" | sed 's/^linux-//')"
export INSTALL_MOD_PATH="../$ROOTFS/"

# Parallelism: honor host MAKEFLAGS -j / jobserver. Only pass -j ourselves when
# none is set (avoids "forced in submake: resetting jobserver mode").
THREADS=$(nproc --ignore=1)
case "${MAKEFLAGS-}" in
    *-j*|*"--jobserver"*) JOBS= ;;
    *) JOBS="-j$THREADS" ;;
esac
DATE_CMD="date +%H:%M:%S"

echo "      ____________  "
echo "    /|------------| "
echo "   /_|  .---.     | "
echo "  |    /     \    | "
echo "  |    \.6-6./    | "
echo "  |    /\`\_/\`\    | "
echo "  |   //  _  \\\   | "
echo "  |  | \     / |  | "
echo "  | /\`\_\`>  <_/\`\ | "
echo "  | \__/'---'\__/ | "
echo "  |_______________| "
echo "                    "
echo "   LifeboatLinux.efi  "

##########################
# Checking root filesystem
##########################

echo "----------------------------------------------------"
echo -e "Checking root filesystem\n"

# Never prompt (root-owned apk cache from doas chroot is write-protected for us)
if [ -d "$CACHEPATH" ] && [ -n "$(ls -A "$CACHEPATH" 2>/dev/null)" ]; then
    echo -e "Apk cache folder is not empty: $CACHEPATH \nRemoving cache...\n"
    rm -rf "$CACHEPATH"/* "$CACHEPATH"/.[!.]* 2>/dev/null || true
    # If still there (root-owned), escalate
    if [ -n "$(ls -A "$CACHEPATH" 2>/dev/null)" ]; then
        if command -v doas >/dev/null 2>&1; then
            doas rm -rf "$CACHEPATH"/*
        elif command -v sudo >/dev/null 2>&1; then
            sudo rm -rf "$CACHEPATH"/*
        else
            echo "ERROR: cannot remove root-owned apk cache; re-run with doas/sudo" >&2
            exit 1
        fi
    fi
fi

# Leftover apk transaction staging files (can be 100MB+) — never ship these
rm -rf "$ROOTFS"/usr/lib/.apk.*

# Remove shell history
rm -f "$SHELLHISTORY"

# Clearing kernel modules folder
mkdir -p "$MODULESPATH"
if [ -n "$(ls -A "$MODULESPATH" 2>/dev/null)" ]; then
    echo -e "Kernel modules folder is not empty: $MODULESPATH \nRemoving modules...\n"
    rm -rf "$MODULESPATH"/*
fi

# Removing dev bindings
if [ -e "$DEVURANDOM" ]; then
    echo -e "/dev/ bindings found: $DEVURANDOM. Unmounting...\n"
    umount "$DEVURANDOM" || echo -e "Not mounted. \n"
    rm -f "$DEVURANDOM"
fi

## Check if console character file exist
if [ -d $DEVCONSOLE ]; then # Check that console device is not a folder
    rm -rf $DEVCONSOLE
fi
if [ -f $DEVCONSOLE ]; then # Check that console device is not a regular file
    rm -rf $DEVCONSOLE
fi
if [ ! -e $DEVCONSOLE ]; then
    echo -e "Creating console device at $DEVCONSOLE \n"
    fakeroot mknod -m 600 $DEVCONSOLE c 5 1
fi

# Print rootfs uncompressed size
echo -e "Uncompressed root filesystem size WITHOUT kernel modules: $(du -sh $ROOTFS | cut -f1)\n"


cd $KERNELPATH

# ccache: put compiler wrappers first when the host has them installed.
if command -v ccache >/dev/null 2>&1; then
	for _ccache_bin in /usr/lib/ccache/bin /usr/lib/ccache /usr/lib64/ccache; do
		if [ -d "$_ccache_bin" ]; then
			PATH="$_ccache_bin:$PATH"
			export PATH
			break
		fi
	done
	# Fallback when wrappers are missing but ccache binary exists
	case "$(command -v gcc)" in
		*/ccache/*) ;;
		*)
			export CC="ccache ${CC:-gcc}"
			export HOSTCC="ccache ${HOSTCC:-gcc}"
			;;
	esac
	echo "ccache enabled"
else
	echo "ccache not found on host — install it (e.g. apk add ccache) for faster rebuilds"
fi


# Wipe initramfs build cache — forces regeneration from current rootfs state
rm -f usr/initramfs_data.cpio usr/.initramfs_data.cpio.d

##########################
# Modules first, then one initramfs pack
# (modules must be in the rootfs before bzImage embeds it)
##########################

echo "----------------------------------------------------"
echo -e "$(eval $DATE_CMD) Building kernel modules...\n"
nice -19 make -s modules_prepare $JOBS
# Keep vmlinux.symvers in sync with .config before modpost (prevents "exported
# twice, previous export was in vmlinux" when switching a driver from =y to =m).
if [ ! -f vmlinux.symvers ] || [ .config -nt vmlinux.symvers ]; then
	echo -e "$(eval $DATE_CMD) Linking vmlinux (config changed)...\n"
	nice -19 make -s vmlinux $JOBS
fi
nice -19 make -s modules $JOBS

# depmod -F needs System.map from a linked vmlinux; modules may already
# have produced it. If not, link once (may pack initramfs early — rare).
if [ ! -f System.map ]; then
	echo -e "$(eval $DATE_CMD) Linking vmlinux for System.map...\n"
	nice -19 make -s System.map $JOBS
fi

echo "----------------------------------------------------"
echo -e "$(eval $DATE_CMD) Installing kernel modules into root filesystem\n"
nice -19 make -s modules_install
echo -e "$(eval $DATE_CMD) Uncompressed root filesystem size WITH kernel modules: $(du -sh $INSTALL_MOD_PATH | cut -f1)\n"

echo "----------------------------------------------------"
echo -e "$(eval $DATE_CMD) Generating modules.dep\n"
nice -19 depmod -b ../$ROOTFS -F System.map $KERNELVERSION

# Force initramfs regen now that modules are in the rootfs
rm -f usr/initramfs_data.cpio usr/.initramfs_data.cpio.d

echo "----------------------------------------------------"
echo -e "$(eval $DATE_CMD) Building kernel with initramfs...\n"
nice -19 make -s $JOBS

##########################
# Get builded file
##########################

mkdir -p ../../dist
TARGET_FILE="../../dist/LifeboatLinux.efi"
cp arch/x86/boot/bzImage $TARGET_FILE
echo "----------------------------------------------------"
echo -e "\n$(eval $DATE_CMD) Builded successfully: $TARGET_FILE\n"
echo -e "File size: $(du -sh $TARGET_FILE | cut -f1)\n"
