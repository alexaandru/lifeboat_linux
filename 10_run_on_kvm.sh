#!/bin/sh

mkdir -p vm/OVMF

for i in CODE VARS; do
    if [ ! -f "vm/OVMF/OVMF_${i}.fd" ]; then
        cp "/usr/share/OVMF/OVMF_${i}.fd" "vm/OVMF/OVMF_${i}.fd"
    fi
done

qemu-system-x86_64 -m 6G -enable-kvm \
    -machine q35,smm=on \
    -drive if=pflash,format=raw,readonly=on,file=vm/OVMF/OVMF_CODE.fd \
    -drive if=pflash,format=raw,file=vm/OVMF/OVMF_VARS.fd \
    -drive format=raw,file=vm/disk.img \
    -netdev user,id=net0 \
    -device e1000,netdev=net0 \
    -device virtio-vga-gl \
    -device virtio-tablet-pci \
    -display gtk,gl=on "$@"
