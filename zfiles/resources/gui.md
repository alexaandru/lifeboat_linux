## GUI (runtime): mango + noctalia + ghostty

The EFI stays lean. After boot with network, install and start the stack:

    doas setup-gui

That installs the compositor packages (hardcoded in the script), enables
**eudev** (sysinit) and **dbus / seatd / bluetooth** (boot) the same way the
old baked GUI image did, and verifies `/run/dbus/system_bus_socket` and
`/run/seatd.sock` exist.

RAM root: installs are lost on reboot — re-run `setup-gui` after each boot
(or automate via UserScripts).


### After setup

On tty1, log out/in — profile auto-starts mango when `seatd` is up. Or:

    dbus-run-session -- mango

tty2–6 stay plain consoles.


### Bluetooth mouse

`btusb` / `btmtk` / `uhid` are in `/etc/modules`. After `setup-gui`:

    bluetoothctl
    # power on / scan on / pair / trust / connect


### Config

If `$XDG_CONFIG_HOME/mango` exists at **build**, it is copied into
`/home/lifeboat/.config/mango` (and `/root/.config/mango`). Missing config
skips the copy. Rebuild after editing the host config.


### Troubleshooting

    ls -l /run/dbus/system_bus_socket /run/seatd.sock
    ls -ld /run/user/$(id -u)
    rc-service dbus status
    rc-service seatd status
    dmesg | grep -iE 'amdgpu|firmware|drm|bluetooth|btusb'

If OpenRC says "already started" but sockets are missing:

    doas rc-service dbus zap && doas rc-service dbus start
    doas rc-service seatd zap && doas rc-service seatd start

Home must be owned by lifeboat (`doas chown -R lifeboat:lifeboat /home/lifeboat`).
apk on this RAM root needs `--force-non-repository` (setup-gui passes it).
