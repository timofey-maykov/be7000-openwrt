# Beam Guard UI checks

Run `node scripts/guard-ui/check.mjs` and `node scripts/home/test-updates.mjs` from the repository root. These checks use no router. The first verifies the read/write ACL split, the remote and read-only restrictions in Home, the state labels in Russian, English and Chinese, and the snapshot conditions for offering rollback.

## Browser integration

Use a fresh, disposable QEMU guest per write test. The guest must have an isolated network, a temporary root password and no real router data. For example, use QEMU user networking with `restrict=on,hostfwd=tcp:127.0.0.1:19394-:80` and a virtio NIC. Use a bootable lab kernel with overlayfs and the usual proc, dev, sys, tmp mounts.

In Linux staging, run `bash scripts/guard/install "$ROOT" "$CLONE"` on the extracted firmware with its compiled clone helper. That installer already includes the UI. Copy `fixture.sh` into `$ROOT/stage/`, put a unique temporary password in the guest file /stage/pass from "$LAB/pass" (mode 0600), create the empty marker `$ROOT/stage/beam-guard-disposable`, then boot the staged root with a fresh writable overlay. Keep the fixture and marker out of all shipped images.

In the test guest, before launching services, run the following from the same shell. The fixture substitutes only UBI discovery and an initial journal for the guard CLI.

```sh
. /stage/fixture.sh
(cat /stage/pass; cat /stage/pass) | busybox passwd root
ip link set lo up
ip link set eth0 up
ip addr add 10.0.2.15/24 dev eth0
mkdir -p /tmp/run/ubus /tmp/lock /tmp/etc
uci set luci.main.lang=ru
uci commit luci
touch /etc/beam-home.done
ubusd &
sleep 1
rpcd &
sleep 1
ubus call beam-guard status
ubus call beam-guard rollback '{"active":"new-3","previous":"old-2"}'
grep '^confirmed ' /tmp/state/.beam-guard/current || exit 1
uhttpd -f -h /www -p 0.0.0.0:80 -x /cgi-bin -u /ubus &
```

The sessionless rollback must return `{"ok":false}`. On the host use Node with `playwright-core` and Chrome. Run `node scripts/guard-ui/browser.cjs luci <"$LAB/pass"`, then repeat on a fresh guest with `home` as the argument. Set `SCREENSHOTS=1` to save PNGs in the current working directory. Both width profiles are tested with light and dark preferences. Arrakis retains its own theme. Without an argument the test only checks read and cancel paths.

Both runs must leave exactly one history line matching `^[0-9]+ rollback op-1 user$` and state `rollback new-3 old-2 op-1 user` in the guest journal. The test verifies the request and persistence across page reload, including stale duplicate confirmation in a second tab. The actual boot switch is tested separately.

## Local HTTPS recovery without LuCI or APK

Open `https://<router-lan-ip>/cgi-bin/beam-guard` from a directly connected IPv4 LAN neighbour. Verify the router certificate before entering the root password. Never bypass an unverified certificate warning. The page requires the existing HTTPS listener on 443, the stock authenticated `/ubus` endpoint, netifd, ubusd, rpcd, a non-empty hashed root account, and access to the ROM. If those services or the known certificate are missing, this route cannot restore access. No additional listener, ACL or fallback password is installed.

The read-only CGI checks the first running private IPv4 LAN address, prefix and complete neighbour entry, exact Host and optional Origin. It rejects POST. Its content policy blocks frames and external resources. It does not receive passwords. The page uses the existing same-origin JSON-RPC endpoint directly, with no cookies or stored session. Each action performs a new root login with a 10-second idle timeout. Remote administration through an existing authorized API is a separate path whose access rules are unchanged. Untrusted reverse proxies must not be deployed inside the trusted LAN.

For the browser check use an isolated guest as described above, forwarding additional host port 19395 to guest port 443. Remove LuCI and APK from the disposable overlay only. Run netifd with a static LAN on eth0 at 10.0.2.15/24, a temporary test password, and uhttpd with an ephemeral certificate for the guest IP. Source the fixture before starting rpcd. Chromium maps the guest address to the loopback forward, trusts the selected test certificate by SPKI for this process, and the initial probe checks the exact certificate and lab marker.

```sh
BEAM_LAB_CERT="$LAB/crt" node scripts/guard-ui/recover.cjs confirmed <"$LAB/pass"
```

On a fresh guest repeat with `safe` and `queued`, setting the first journal line respectively to `safe new-3 old-2 op-1 missing-storage 0 usb-test test` and `queued new-3 none op-1 none 0 internal test`. Only the confirmed scenario may queue a rollback. The other cases must leave the journal unchanged. Check on the guest that a root RPC session appears immediately after a successful test action, then expires after 12 seconds with no activity.

## Protected store transaction on 1.6.11

The store presents a single install action using `beam-store.install(name,hash)`. The plan hash still binds this request to the confirmation screen. A queued request reports `guard_pending` until reboot. No fallback to ordinary installation is permitted.

Run `node scripts/guard-ui/store.cjs install <"$LAB/pass"` on the disposable guest with working LuCI, a temporary root password, the sentinel file from the fixture, a clean journal, a local signed APK index containing tree and a local store search service returning only tree. Repeat on a fresh boot with `rejected` and the same tree version quarantined. A protected request should leave the live package DB unchanged and create a queued journal record. A refusal should create neither a live installation nor a transaction. Check the guest journal and the installed package inventory after each test.

## Cold login and navigation on macOS

The QEMU user network in the local lab accepts a very short queue per forwarded port. For parallel browser connections replace the single netdev above with the following argument and the existing virtio NIC. Start one relay alongside the guest. All listeners are on loopback. The relay forwards a byte stream per connection without HTTP caching or retries.

```sh
-netdev "$(node scripts/guard-ui/relay.cjs --netdev)" -device virtio-net-device,netdev=n0
```

Run the scripts from an empty screenshot directory with Playwright and Chrome available. Use a temporary test password on stdin and the lab marker. The profile check expects a staged guard_pending status for the fixes panel. Check both the test exit status and the relay exit status. A TCP reset is recorded even if Chrome has already finished all requests.

```sh
node "$src/relay.cjs" >bridge.log 2>&1 &
relay=$!
node "$src/cold.cjs" 48 <"$LAB/pass"
node "$src/profile.cjs" <"$LAB/pass"
kill -TERM "$relay"
wait "$relay"
```
