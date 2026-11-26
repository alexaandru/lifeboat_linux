## Lifeboat Linux

Minimal rescue system as a single EFI binary (~30MB). Copy it to an ESP and boot — no live USB.

<img width="200px" alt="Lifeboat Linux" src="lifeboat.png" />

**Download:** https://github.com/hugochinchilla/lifeboat_linux/releases

Inspired by [OneFileLinux](https://github.com/zhovner/OneFileLinux); also see [OneRecovery](https://github.com/D4rk4/OneRecovery).


## Build

```sh
make help          # what you can run
make build         # → dist/LifeboatLinux.efi
make KERNEL_VER=7.2.15 build   # pin kernel (default: latest stable)
make boot          # QEMU serial (uses existing EFI; does not rebuild)
make test          # OVMF + ESP (uses existing EFI; does not rebuild)
```

Stages are stamp-based: unchanged inputs skip fetch / apk / overlay / kconfig. Prefer `make clean build` when the tree may be contaminated.

Optional GUI (mango + noctalia + ghostty): after boot with network, run `gui` (`/etc/apk/world.gui`, edge testing enabled). Build copies `$XDG_CONFIG_HOME/mango` into the image. See `zfiles/resources/gui.md`.


## Machine-local kernel config

Shared kernel policy lives in `zfiles/config.minimal`. Optional per-machine overrides go in `zfiles/config.local` (gitignored).

```sh
cp zfiles/config.local.example zfiles/config.local
# edit CONFIG_* for your GPU / NIC / laptop quirks
make build
```

Merge order: `defconfig` → initramfs UID/GID fragment → `config.minimal` → `config.local` (last wins). Only kernel `CONFIG_*` symbols are affected — not apk packages or other `zfiles/` overlay files.

After changing fragments, `make kconfig` or `make build` re-merges. Confirm with `grep CONFIG_FOO build/linux/.config`; `merge_config.sh` can drop symbols when dependencies conflict.


## Install

```sh
sudo install -D dist/LifeboatLinux.efi /boot/efi/EFI/Lifeboat/LifeboatLinux.efi
sudo efibootmgr --create --disk /dev/nvme0n1 --part 1 \
  --label "Lifeboat Linux" --loader '\EFI\Lifeboat\LifeboatLinux.efi'
```

Adjust `--disk` / `--part` for your ESP. Sign first if Secure Boot is on. Or `make install` to copy to `/boot/LifeboatLinux.efi` (previous image saved as `LifeboatLinux-old.efi`).


## UserScripts

On the ESP, put files under `EFI/Boot/Lifeboat/UserScripts/`. They are copied to `/root/UserScripts/` at boot. An `init` file there is sourced on login (keymap, aliases, …). See `zfiles/resources/PersistentStorage.md`.


## Docs

- `docs/` — kernel/graphics notes
- `zfiles/resources/` — in-image howtos (wifi, parted, LUKS, …)
