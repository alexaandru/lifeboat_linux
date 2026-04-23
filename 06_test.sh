#!/bin/sh
set -eu

SRC=vm/tmp
IMG=vm/disk.img

# Size: contents + 10% pad, with a 64 MiB floor for FAT32
content_mb=$(du -sm "$SRC" | cut -f1)
size_mb=$(( content_mb * 11 / 10 + 1 ))
[ $size_mb -lt 64 ] && size_mb=64

# Sparse image
truncate -s ${size_mb}M "$IMG"

# GPT with one ESP-typed partition named "ESP"
sgdisk --clear \
       --new=1:2048:-2048 \
       --typecode=1:EF00 \
       --change-name=1:ESP \
       "$IMG" >/dev/null

# Read back the actual partition geometry sgdisk produced
start=$(sgdisk --info=1 "$IMG" | awk '/First sector:/ {print $3}')
end=$(  sgdisk --info=1 "$IMG" | awk '/Last sector:/  {print $3}')
sectors=$(( end - start + 1 ))
offset=$(( start * 512 ))

# Format FAT32 in place at the partition offset
mkfs.fat -F 32 -n ESP --offset=$start "$IMG" $(( sectors / 2 ))

# Populate without mounting — mtools writes straight into the image
mcopy -s -i "${IMG}@@${offset}" "$SRC"/* ::/
