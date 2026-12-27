#!/bin/sh

# Run only inside the temporary chroot extracted by image.sh.
set -eu
test -f /tmp/beam-image-test && test ! -e /proc/self || exit 1
test -x /usr/libexec/be7000-ppe
mkdir -p /tmp/.uci /tmp/run /tmp/lock /dev
touch /dev/null

# The default comes from the shipped firewall config, not from a script that
# merges into whatever is on the router.
test ! -e /etc/uci-defaults/93_be7000_flow_offload
test "$(uci -q get firewall.@defaults[0].flow_offloading)" = 1
test "$(uci -q get firewall.@defaults[0].flow_offloading_hw)" = 1

# An option LuCI deleted must read as off, not fall back to enabled.
uci delete firewall.@defaults[0].flow_offloading
uci commit firewall
test -z "$(uci -q get firewall.@defaults[0].flow_offloading)"

# The LuCI page sees the applied defaults through be7000-ppe status.
sed 's|/sys/module/qcom_ppe/parameters|/tmp/params|g' /usr/libexec/be7000-ppe >/tmp/ppe
# test-bql.sh leaves /tmp/params behind, its own fake parameter directory.
rm -rf /tmp/params
mkdir /tmp/params
echo N >/tmp/params/bridge_offload
echo N >/tmp/params/tx_bql
uci set firewall.@defaults[0].flow_offloading=1
uci set firewall.@defaults[0].flow_offloading_hw=1
uci commit firewall
result=$(/bin/sh /tmp/ppe status)
test "$(jsonfilter -s "$result" -e '@.nat')" = true
test "$(jsonfilter -s "$result" -e '@.present')" = 1
uci set firewall.@defaults[0].flow_offloading_hw=0
uci commit firewall
result=$(/bin/sh /tmp/ppe status)
test "$(jsonfilter -s "$result" -e '@.nat')" = false

echo 'PASS shipped firewall defaults, deleted option reads off, nat status'
