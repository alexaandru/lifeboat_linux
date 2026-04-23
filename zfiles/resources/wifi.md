**Tip:** switch TTYs with <alt>+<left-right arrow> to read this alongside doing the steps.


## Connecting to WiFi

Lifeboat uses `iwd` for wireless. WiFi drivers are modules and may need a moment to load after boot.


### Start the daemon

    rc-service iwd start


### Identify your wireless device

    iwctl device list

You'll see something like `wlan0`. Use that name below.


### Scan and list networks

    iwctl station wlan0 scan
    iwctl station wlan0 get-networks


### Connect

    iwctl station wlan0 connect <SSID>

You'll be prompted for the passphrase. For hidden networks:

    iwctl station wlan0 connect-hidden <SSID>


### Verify

    iwctl station wlan0 show
    ip a show wlan0
    ping -c 2 1.1.1.1


## Troubleshooting

### Radio blocked?

    iwctl adapter list

If `Powered off`, unblock with:

    iwctl adapter phy0 set-property Powered on


### Driver/firmware

Check `dmesg | grep -i -e wifi -e mt79 -e cfg80211` for firmware load errors. Most laptops need a `linux-firmware-*` blob — this image ships `linux-firmware-mediatek` for MT7921/MT7922 chipsets.


### Interactive mode

For exploration, just run:

    iwctl

...then use `help`, tab completion, and commands like `station wlan0 connect <SSID>`.
