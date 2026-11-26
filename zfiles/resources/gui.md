## GUI (runtime): mango + noctalia + ghostty

The EFI stays lean. GUI packages are listed in `/etc/apk/world.gui`
(edge main + community + testing). Pull them when you have network.


### Enable

    gui

That runs `apk add -t gui …`, enables dbus/seatd/bluetooth, and starts them.
On the next tty1 login, `mango` auto-starts. Or launch manually:

    dbus-run-session -- mango

tty2–6 stay plain consoles for rescue work.


### Disable

    apk del gui


### Bluetooth mouse

`btusb` / `btmtk` / `uhid` are in `/etc/modules`. After `gui`:

    bluetoothctl
    # power on / scan on / pair / trust / connect

BlueZ AutoEnable is on (`/etc/bluetooth/main.conf`).


### Config

Mango config is copied at **build** from `$XDG_CONFIG_HOME/mango`
(into `/root/.config/mango`). Rebuild after editing your host config.


### Troubleshooting

    rc-service seatd status
    rc-service dbus status
    dmesg | grep -iE 'amdgpu|firmware|drm|bluetooth|btusb'
