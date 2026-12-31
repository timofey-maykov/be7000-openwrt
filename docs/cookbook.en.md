# Recipes

[1.6.12 · Find and build packages in LuCI](store.en.md)

[Русский](cookbook.md) · [中文](cookbook.zh.md)

Ready recipes for common tasks. Commands run over SSH on the router (`ssh root@192.168.1.1`). Packages come from the build's feed, so the router needs internet. If something does not work, post the command output in the 4PDA topic or in issues.

Use the regular apk command. It looks for A73 packages first, then checks A53 and Generic if a package is missing. Kernel modules still require an exact ABI match.

We removed Beam Guard. The store now installs packages immediately. Back up your settings first because package installation no longer has automatic rollback.

## LTE or 5G USB modem

Most current modems need ModemManager and the QMI, MBIM and NCM drivers.

```
apk update
apk add modemmanager luci-proto-modemmanager kmod-usb-net-qmi-wwan kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-serial-option
```

Plug the modem in, wait half a minute and check that the system sees it.

```
mmcli -L
```

Then in LuCI open Network, Interfaces and press "Add". Pick the ModemManager protocol and the modem device, and enter the carrier's APN. Put it in the wan firewall zone. Huawei modems that work over NCM also need `kmod-usb-net-huawei-cdc-ncm`.

## Internet from a phone over USB

Android. Newer phones share over NCM, older ones over RNDIS, so install both drivers.

```
apk update
apk add kmod-usb-net-cdc-ncm kmod-usb-net-rndis
```

iPhone. It needs the ipheth driver and the usbmuxd service, which talks to the phone.

```
apk update
apk add kmod-usb-net-ipheth usbmuxd
/etc/init.d/usbmuxd enable
/etc/init.d/usbmuxd start
```

On the iPhone confirm "Trust This Computer" and turn on Personal Hotspot.

Plug the phone in and see which interface appeared.

```
dmesg | tail -20
```

It is usually `usb0` or an `eth` with a new number. In LuCI open Network, Interfaces and press "Add". Pick the DHCP client protocol, that device and the wan zone.

## Docker

Docker packages alone exceed the internal space on the BE7000. Set up extroot on a spare USB drive or unused partition and check df -h /overlay. Both LuCI migration and be7000-extroot use format the selected partition. Back up your data first. [storage.en.md](storage.en.md)

Run apk update and be7000-docker setup without --yes to preview the installation. The installer accounts for dependencies and extra space. It looks for a separate mounted Linux partition or uses /overlay/docker on USB extroot. Leave at least 1 GiB for data in addition to package space. --data-root only changes the data directory. Packages still go into /overlay.

```
be7000-docker setup --yes
```

### Watching videos on a TV

In LuCI open Services → Docker: stacks → Ready-made. Choose Plex or Jellyfin, click Choose folder, enter an existing directory such as `/mnt/usb/Movies`, review the configuration and save and start the stack. The first image download requires internet access. Start with one server.

On your LAN open [Plex](https://docs.linuxserver.io/images/docker-plex/) at `http://IP:32400/web` or [Jellyfin](https://docs.linuxserver.io/images/docker-jellyfin/) at `http://IP:8096`. Replace IP with the router address. Complete setup and add `/library` to your library. Both servers use host networking. Keep their ports closed on WAN.

If the library is empty, check that the drive is mounted and UID/GID 1000 can read the files and traverse the directories. The mount is read-only. Settings and metadata persist in `/overlay/beam-media/plex` or `/overlay/beam-media/jellyfin` after stack removal. Monitor extroot space and prefer direct play to avoid transcoding on the router.

For basic DLNA playback install `minidlna` and `luci-app-minidlna` without Docker. In Services → miniDLNA select the LAN interface, replace `/mnt` with the specific video directory, enable the server and apply. Once indexing finishes, select the server on your TV.

### Containers without internet

If qBittorrent downloads nothing, another container cannot get online, or a container web interface does not open from the local network, the cause is the firewall. Docker creates a separate docker zone for its containers, but the router firewall forwards nothing between zones by default. Two forwardings are needed, docker to wan for the way out to the internet and lan to docker for access to published ports. The docker0 bridge also has to be named in the zone itself. Without that the firewall never sends container packets into the zone and drops them even though both forwardings exist. Bridges of user networks and stacks are added to the zone automatically.

Installing with be7000-docker setup does this by itself. If Docker was installed earlier, run the command below or press the "Allow" button on Services, "Docker: stacks".

```
be7000-docker firewall
```

By hand the same is done like this, it works on any version. The docker zone has to exist already, which means Docker must have started at least once.

```
uci set firewall.docker_wan=forwarding
uci set firewall.docker_wan.src='docker'
uci set firewall.docker_wan.dest='wan'
uci set firewall.docker_lan=forwarding
uci set firewall.docker_lan.src='lan'
uci set firewall.docker_lan.dest='docker'
uci add_list firewall.docker.device='docker0'
uci commit firewall
/etc/init.d/firewall restart
```

If the forwardings are in place but `uci show firewall` shows no docker zone, stop Docker and create it with the standard command.

```
/etc/init.d/dockerd stop
/etc/init.d/dockerd uciadd
/etc/init.d/dockerd start
```

If a container still has no network, `be7000-docker diag` prints the firewall zones and rules, the interfaces and the state of dockerd. Its output is handy to attach to a bug report.

The latest Hybrid Failover treats containers like the other devices on the network and picks up the Docker bridges by itself. With an older version `be7000-docker firewall` gives the containers public DNS servers, because they would otherwise get the service addresses of Hybrid Failover from the router and could not connect to them. Without Hybrid Failover the DNS is left alone.

## 5 GHz modes

The mode is chosen in the "5 GHz mode" block at the top of Network, Wireless. The router does not reboot on a mode change, 5 GHz Wi-Fi is down for about half a minute.

- One radio. One network for the whole band, every channel, up to 160 MHz. The highest speed for a single device.
- Two radios, like 5G-1 and 5G-2 on stock. The lower one runs on channels 36-64, the upper one from 149. The lower one can take 160 MHz in its settings, the upper one up to 80 MHz. Handy with many devices.
- MLO. One Wi-Fi 7 network on both radios, a client connection on one link has been tested, simultaneous use of two links by one client has not been verified.

In the two-radio and MLO modes each radio gets half of the antennas. So one device is slower than in one-radio mode. The numbers are in [benchmarks.en.md](benchmarks.en.md).

Set the country where the router operates. Both 5 GHz radios share the setting. The default uses the radio's own region when available. If the driver restricts Wi-Fi 7 on the selected channel, try Wi-Fi 6.

Channel 36 at 160 MHz also uses channels 52-64. DFS checks can delay startup by a minute or longer. Wait for completion. If the AP does not start, check the region and system log. For faster startup, use 80 MHz where permitted.

From the console the mode changes like this.

```
be7000-5g-split mode           # the mode now
be7000-5g-split mode split     # two radios
be7000-5g-split mode mlo       # MLO
be7000-5g-split mode single    # one radio
```

## Settings from stock

If the router came from stock with Wi-Fi and internet already set up, on its first boot Beam WRT takes the Wi-Fi names and passwords, the internet connection (PPPoE, DHCP or a static address) and the router address from there. Status, Overview shows what was taken, with an undo button.

To see what stock has without changing anything, run this.

```
be7000-stock-import preview
```

To take the settings by hand and to undo it, run these.

```
be7000-stock-import apply
be7000-stock-import undo
```

Stock keeps its settings in an encrypted container. The script opens it read-only and from a copy, so stock finds them untouched if the router goes back.

## Slots and going back to stock

The factory flash layout has two slots. System, Slots shows what each one holds, which one runs and which one boots by default, and switches to the other one. The firmware that boots makes its own slot the default, so a switch is for good. Before the switch the page tells how to come back from stock. More about the bootloader in [bootloader.en.md](bootloader.en.md).

## Hardware offload

Offload is turned on at Network, Hardware offload. The PPE network engine can take over NAT and routing, and the LAN port bridge too. Hardware NAT offload of routed flows also ships in the released builds; the Wi-Fi series, 0925 to 0934, belongs to the candidate169 profile, the unreleased 1.6.9-rc1 branch image, and adds the routing flows of wireless clients. On a fresh install of that image NAT offload is on by default, and an upgrade keeps the choice you made, including off. The LAN port bridge is a separate setting, off by default, and applies after a reboot; the wireless bridge path exists only in builds that carry 0931 to 0934. With bridge offload on, the PPE carries the forwarding decision of an offloaded bridge in hardware, so a Linux bridge forward rule is no longer in the path for a station the hardware FDB holds, keep that in mind if you filter with bridge rules. The page explains what is offloaded and what it does not mix with, for example SQM.

From the console it is turned on like this.

```
/usr/libexec/be7000-ppe status
/usr/libexec/be7000-ppe nat on        # at once
/usr/libexec/be7000-ppe bridge on     # after a reboot
```

This command counts offloaded connections of both kinds: a hardware offloaded connection shows `[HW_OFFLOAD]`, a software flowtable offload shows `[OFFLOAD]` and does not use the PPE. For PPE hardware flows only use `grep -c HW_OFFLOAD`.

```
grep -c OFFLOAD /proc/net/nf_conntrack
```

### How to check the offload on your router

The separate-subnet requirement below applies to the case where the tested traffic crosses the router only at layer 2. An access point sharing the LAN subnet still reaches the internet through the router's normal lan-to-wan forwarding, and that routed traffic can use the flowtable as usual. Offload of routed flows through fw4 needs the wireless clients on their own subnet only when the traffic itself is bridged: an access point bridged into the same subnet as the LAN never reaches the firewall forwarding chain the flowtable hangs off, so a routed flow through it never enters the table. Bridged traffic offloads separately, through the PPE itself: with patches 0931 to 0934 the station entries point at the Wi-Fi virtual port. The download comparisons, which ran different builds, found no throughput loss. Upload has no controlled A/B yet: an earlier same-image comparison reported 90.1 Mbit/s with bridge offload on against 408 Mbit/s with it off, measured over an unvalidated relay path, so neither number is a router measurement and the values are superseded; no upload cost is established and the [benchmarks page](benchmarks.en.md) holds the details. For offload through fw4 give the access points a bridge with its own address and a firewall zone, for example 192.168.77.1/24, with forwarding to the LAN zone and masquerade on the LAN zone towards the upstream router.

Run one routed stream, for example an `iperf3` download from the internet to a wireless client, and compare the three settings: off, software and hardware. Ping alone proves nothing, a ping is one small flow.

The switch on Network, Hardware offload sets software and hardware offloading together. Software only is set from the console and applies on the reload.

```
uci set firewall.@defaults[0].flow_offloading=1
uci set firewall.@defaults[0].flow_offloading_hw=0
uci commit firewall
/etc/init.d/firewall reload
```

While the stream runs, check that the access points are in the flowtable. This step and the offload marker below apply to the software and hardware modes only: with flow offloading disabled the resolver returns no devices and there is no flowtable to look at.

```
nft list flowtable inet fw4 ft
```

Check the stream's own connection for the offload marker.

```
grep OFFLOAD /proc/net/nf_conntrack
```

In hardware mode an offloaded connection shows `[HW_OFFLOAD]`, in software-only mode it shows `[OFFLOAD]`. Either marker stays while the connection runs, so the marker does not tell whether the PPE is carrying it. Read the PPE flow table twice during the stream and compare `packets` and `bytes` on the line of the stream, the one whose `sw:` addresses and ports match the connection. The `sw:` line lives in `flow_rows`, not in `flows`: `flows` prints the same addresses without the prefix.

```
cat /sys/kernel/debug/ppe/flow_rows
```

If that line is missing, or its counters stay the same, the PPE is not taking the flow. Repeat the same check after a radio restart and after a client reconnects over MLO. Traffic of a VPN set up on the router itself is not offloaded, so check with the VPN switched off. If you use policy routing or select queues by marks, check that such connections still go where they should.

The counters in `/sys/kernel/debug/ppe/reason_counters` count the packets the PPE passed to the CPU or dropped, by reason. They are global, not per stream, so other traffic on the router changes them too, and a couple of the unlabelled rows count forwarded frames rather than drops. Read them as a hint when packets go missing, not as proof that a given stream was untouched.

## Updating

The router asks GitHub by itself once a day whether a new version is out. When there is one, a block appears on Status, Overview and a button in the top bar of the Nimbus theme. The check can be turned off on System, Build update, where the new version also installs in one click. Settings are kept. From the console the same is done like this.

```
be7000-update check     # is there a new version
be7000-update apply     # download, verify and install
```

Packages you installed are installed again for the new kernel after the update, once the router is online. If you update to 1.4 from 1.x, first read the section on it at the top of docs/instruction/2-update-en.txt. The file is in the release archive too.

## Package updates

Refresh the indexes and check which packages can be updated. The last command only shows the plan.

```sh
apk update
apk list --upgradable
apk upgrade --simulate
```

Packages installed from a local APK can be pinned to that file. If Arrakis appears in the list of updates but is missing from the plan, request the feed package by name.

```sh
apk add --simulate --upgrade luci-theme-arrakis
apk add --upgrade luci-theme-arrakis
```

Review the first command’s output before running the second. For Nimbus use `luci-theme-nimbus`, for the NFC page use `luci-app-be7000-nfc`. Only request installed packages unless you intend to install new ones. Check `apk list --upgradable` again and reload LuCI without the browser cache.

## Zapret Manager and Steer

The Steer removal fix for Beam WRT 1.5.7–1.6.6 is in `zapret-manager-beam` version `9.90.3.97-r6`. Run `apk update && apk add --upgrade zapret-manager-beam` to update the package on your current firmware.
