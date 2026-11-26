# Lifeboat Linux — run `make help` for targets.
.DEFAULT_GOAL := help

SUDO := $(shell if command -v doas > /dev/null; then echo doas; else echo sudo; fi)

# Optional pin, e.g. make KERNEL_VER=7.2.15 build
# Empty → 01_get.sh resolves current stable from kernel.org.
KERNEL_VER ?=
export KERNEL_VER

STAMP := build/stamps

# Rootfs overlay inputs (kernel config fragments are separate).
ZFILES_ROOTFS := $(shell find zfiles -type f ! -name 'config*' 2>/dev/null | sort)
KCONFIG_FRAGMENTS := zfiles/config.minimal $(wildcard zfiles/config.local)

.PHONY: help fetch packages rootfs kconfig configure menuconfig \
	prepare build boot test install clean

help: ## Show targets (default)
	@printf '%s\n' \
		'Lifeboat Linux' \
		'' \
		'Usage:' \
		'  make build                 Build dist/LifeboatLinux.efi' \
		'  make KERNEL_VER=7.2.15 build  Pin kernel (else latest stable)' \
		'  make boot                  QEMU serial (existing EFI, no rebuild)' \
		'  make test                  OVMF + ESP (existing EFI, no rebuild)' \
		'  (runtime GUI)              after boot + network: doas setup-gui' \
		'' \
		'Targets:'
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_-]+:.*?## / {printf "  %-18s %s\n", $$1, $$2}' \
		$(MAKEFILE_LIST)

$(STAMP):
	mkdir -p $@

# Re-run fetch when the pin changes (empty KERNEL_VER counts as "auto").
$(STAMP)/kernel-want: | $(STAMP)
	@echo "$(KERNEL_VER)" > $@.new
	@if ! cmp -s $@.new $@ 2>/dev/null; then mv $@.new $@; else rm -f $@.new; fi

# --- stages (stamp files; skipped when inputs unchanged) ---

$(STAMP)/fetched: 01_get.sh $(STAMP)/kernel-want | $(STAMP)
	./01_get.sh
	@touch $@

$(STAMP)/packages: 02_chrootandinstall.sh zfiles/resolv.conf $(STAMP)/fetched
	./02_chrootandinstall.sh
	@touch $@

$(STAMP)/rootfs: 03_alpine_config.sh $(ZFILES_ROOTFS) $(STAMP)/packages
	./03_alpine_config.sh
	@touch $@

$(STAMP)/kconfig: 04_kernel_config.sh $(KCONFIG_FRAGMENTS) $(STAMP)/fetched
	./04_kernel_config.sh
	@touch $@

dist/LifeboatLinux.efi: 05_build.sh $(STAMP)/rootfs $(STAMP)/kconfig
	./05_build.sh
	@test -f dist/LifeboatLinux.efi

# --- convenience names ---

fetch: $(STAMP)/fetched ## Download Alpine minirootfs + kernel sources

packages: $(STAMP)/packages ## apk add into minirootfs

rootfs: $(STAMP)/rootfs ## Apply zfiles overlay + services

kconfig: $(STAMP)/kconfig ## Merge kernel config fragments
configure: kconfig ## Alias for kconfig

prepare: $(STAMP)/rootfs $(STAMP)/kconfig ## fetch + packages + rootfs + kconfig

build: dist/LifeboatLinux.efi ## Build EFI (incremental via stamps)

menuconfig: $(STAMP)/fetched ## Interactive kernel nconfig
	cd build/linux && make -s nconfig
	@rm -f $(STAMP)/kconfig
	@echo "Note: .config edited in-tree. Re-run make kconfig to re-merge fragments,"
	@echo "      or make build to link with the current .config."

# boot/test/install use the EFI on disk; they do not walk the stamp graph.
# Rebuild explicitly with `make build` when you want a new image.
require-efi = \
	@test -f dist/LifeboatLinux.efi || { \
		echo "dist/LifeboatLinux.efi missing — run 'make build' first" >&2; \
		exit 1; \
	}

boot: ## Boot existing EFI in QEMU (serial); does not rebuild
	$(require-efi)
	@qemu-system-x86_64 -enable-kvm -cpu host -m 6G -kernel dist/LifeboatLinux.efi \
		-display none -serial stdio \
		-append "console=ttyS0,115200 rows=$(shell tput lines) cols=$(shell tput cols)"
	@reset

test: ## Boot existing EFI via OVMF + ESP; does not rebuild
	@$(MAKE) --no-print-directory vm/disk.img
	./10_run_on_kvm.sh

install: ## Install EFI to /boot (backs up previous to LifeboatLinux-old.efi)
	$(require-efi)
	@if $(SUDO) test -e /boot/LifeboatLinux.efi; then \
		echo "Backing up /boot/LifeboatLinux.efi -> /boot/LifeboatLinux-old.efi"; \
		$(SUDO) mv /boot/LifeboatLinux.efi /boot/LifeboatLinux-old.efi; \
	fi
	$(SUDO) install dist/LifeboatLinux.efi /boot/LifeboatLinux.efi

# Phony so we can compare against the EFI mtime inside the recipe without
# listing dist/LifeboatLinux.efi as a Make prerequisite (that would rebuild it).
# One shell: a bare `exit 0` on its own recipe line does not skip later lines.
.PHONY: vm/disk.img
vm/disk.img:
	$(require-efi)
	@if [ -f vm/disk.img ] && \
	   [ ! dist/LifeboatLinux.efi -nt vm/disk.img ] && \
	   [ ! 06_test.sh -nt vm/disk.img ]; then \
		exit 0; \
	fi; \
	rm -f vm/disk.img; \
	mkdir -p vm/tmp/EFI/BOOT; \
	cp dist/LifeboatLinux.efi vm/tmp/EFI/BOOT/bootx64.efi; \
	./06_test.sh

clean: ## Remove build tree (keeps dist/)
	rm -rf build/alpine-minirootfs* build/linux* build/config.initramfs_root build/stamps
