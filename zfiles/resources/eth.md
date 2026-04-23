**Tip:** switch TTYs with <alt>+<left-right arrow> to read this alongside doing the steps.


## Ethernet on Lifeboat

Wired interface auto-DHCPs as `eth0` on boot (see `/etc/network/interfaces`). USB dongles work too — `r8152` (Realtek RTL8152/8153) and `cdc_ether` drivers are included.


### Quick status check

    ip link
    ip addr show eth0
    ip route


### Manually restart networking

    rc-service networking restart

Or drop/raise a single interface:

    ifdown eth0
    ifup eth0


### Got a link but no IP? Run DHCP by hand

    udhcpc -i eth0


### Interface missing after plugging in a USB dongle

Trigger driver load:

    modprobe r8152
    modprobe cdc_ether

Then check it showed up:

    dmesg | tail -30
    ip link

If it appears as `eth1` (not `eth0` — e.g. another NIC was up first), bring it up directly:

    udhcpc -i eth1


### DNS not resolving?

    cat /etc/resolv.conf
    ping -c 2 1.1.1.1           # raw connectivity
    nslookup example.com        # DNS

If `/etc/resolv.conf` is empty, DHCP didn't populate it. Write it yourself:

    echo "nameserver 1.1.1.1" > /etc/resolv.conf


### Is the cable even connected?

    ip link show eth0

`LOWER_UP` in the flags = link is live. Missing = bad cable, dead switch port, or NIC not powered.


### Starting from scratch

    rc-service networking stop
    ip link set eth0 down
    ip addr flush dev eth0
    ip link set eth0 up
    udhcpc -i eth0
