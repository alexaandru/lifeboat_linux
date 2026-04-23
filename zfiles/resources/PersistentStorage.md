**Tip:** switch TTYs with <alt>+<left-right arrow> to read this alongside doing the steps.


## Persisting customizations across reboots

Lifeboat's rootfs is the initramfs — it lives in RAM and resets on every boot. There is no `/etc` or package state that survives. But the ESP **does** persist, and the project has a built-in hook for that.


## The UserScripts mechanism

On boot, Lifeboat looks for `<ESP>/EFI/Boot/Lifeboat/UserScripts/` and copies it to `/root/UserScripts/`. On login, `/etc/profile` sources `/root/UserScripts/init` if present.

So anything you want at every boot goes in that `init` file.


## Example: always-available extra packages

On your ESP, create `<ESP>/EFI/Boot/Lifeboat/UserScripts/apks`:

    htop
    tmux
    bat
    mtr

And `<ESP>/EFI/Boot/Lifeboat/UserScripts/init`:

    #!/bin/sh
    [ -f /root/UserScripts/apks ] && apk add --no-progress $(cat /root/UserScripts/apks)

Every login re-installs them. `apk` is idempotent, so subsequent runs are near-instant once the cache is warm. **Needs network.**


## Offline package cache

Pre-download the `.apk` files on your main system:

    apk fetch --recursive -o /path/to/esp/UserScripts/packages htop tmux bat

Then `init` becomes:

    #!/bin/sh
    apk add --allow-untrusted --no-network \
        /root/UserScripts/packages/*.apk 2>/dev/null || true


## Persisting config files too

The same hook works for any customization you want. Example — pre-populate WiFi credentials for `iwd`:

    mkdir -p /var/lib/iwd
    cp /root/UserScripts/iwd/*.psk /var/lib/iwd/


## Full-state persistence (advanced)

For true "everything I changed, remembered" behavior — saved iwd networks, shell history, aliases, installed packages, etc. — Alpine's native answer is **`lbu`** (Local Backup Utility). It snapshots `/etc` + package list into a single `.apkovl.tar.gz` that's loaded at boot.

Lifeboat's init script doesn't currently scan for apkovl files. Wiring this up would require modifying `zfiles/init` to detect and restore an apkovl before handing off to `/sbin/init`. Not implemented yet.
