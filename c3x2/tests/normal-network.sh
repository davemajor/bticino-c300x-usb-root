#!/bin/sh
set -eu

KIT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/c3x2-network-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM
DEVICE=$TMP/device
export C3X2_ROOT=$DEVICE
export C3X2_TEST_MODE=1

mkdir -p "$DEVICE/etc/network/if-pre-up.d"
cat > "$DEVICE/etc/network/if-pre-up.d/iptables" <<'EOF'
#!/bin/bash
DIR_USBKEY=/home/bticino/cfg/extra/usbkey_dir
USER_LIBDIR=${DIR_USBKEY}/lib
if [ "$(ls -A $USER_LIBDIR 2> /dev/null)" ]; then
    echo "anti-tamper branch used"
    iptables -A INPUT -i wlan0 -j DROP
    iptables -A OUTPUT -o wlan0 -j DROP
    exit 0
fi
iptables -F INPUT
iptables -P INPUT DROP
iptables -P OUTPUT ACCEPT
EOF
cat > "$DEVICE/etc/network/if-pre-up.d/iptables6" <<'EOF'
#!/bin/bash
DIR_USBKEY=/home/bticino/cfg/extra/usbkey_dir
USER_LIBDIR=${DIR_USBKEY}/lib
if [ "$(ls -A $USER_LIBDIR 2> /dev/null)" ]; then
    ip6tables -A INPUT -i wlan0 -j DROP
    ip6tables -A OUTPUT -o wlan0 -j DROP
    exit 0
fi
ip6tables -F INPUT
ip6tables -P INPUT DROP
ip6tables -P OUTPUT ACCEPT
EOF
chmod 755 "$DEVICE/etc/network/if-pre-up.d/iptables" \
    "$DEVICE/etc/network/if-pre-up.d/iptables6"
cp -p "$DEVICE/etc/network/if-pre-up.d/iptables" "$TMP/iptables.original"
cp -p "$DEVICE/etc/network/if-pre-up.d/iptables6" "$TMP/iptables6.original"

"$KIT/enable-normal-network.sh" > "$TMP/enable-1.out" 2>&1
grep -q C3X2_NORMAL_NETWORK_V1 "$DEVICE/etc/network/if-pre-up.d/iptables"
grep -q C3X2_NORMAL_NETWORK_V1 "$DEVICE/etc/network/if-pre-up.d/iptables6"
bash -n "$DEVICE/etc/network/if-pre-up.d/iptables"
bash -n "$DEVICE/etc/network/if-pre-up.d/iptables6"

FIRST4=$(sha256sum "$DEVICE/etc/network/if-pre-up.d/iptables")
FIRST6=$(sha256sum "$DEVICE/etc/network/if-pre-up.d/iptables6")
"$KIT/enable-normal-network.sh" > "$TMP/enable-2.out" 2>&1
test "$FIRST4" = "$(sha256sum "$DEVICE/etc/network/if-pre-up.d/iptables")"
test "$FIRST6" = "$(sha256sum "$DEVICE/etc/network/if-pre-up.d/iptables6")"

# Execute both patched scripts with fake firewall commands. They must reach the
# normal firewall body without emitting either anti-tamper wlan0 DROP rule.
mkdir -p "$TMP/fakebin"
for COMMAND in iptables ip6tables; do
    cat > "$TMP/fakebin/$COMMAND" <<EOF
#!/bin/sh
printf '$COMMAND %s\n' "\$*" >> '$TMP/firewall-calls'
EOF
    chmod 755 "$TMP/fakebin/$COMMAND"
done
PATH="$TMP/fakebin:$PATH" bash "$DEVICE/etc/network/if-pre-up.d/iptables"
PATH="$TMP/fakebin:$PATH" bash "$DEVICE/etc/network/if-pre-up.d/iptables6"
grep -q 'iptables -P OUTPUT ACCEPT' "$TMP/firewall-calls"
grep -q 'ip6tables -P OUTPUT ACCEPT' "$TMP/firewall-calls"
grep -q 'iptables -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT' "$TMP/firewall-calls"
grep -q 'iptables -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT' "$TMP/firewall-calls"
grep -q 'ip6tables -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT' "$TMP/firewall-calls"
grep -q 'ip6tables -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT' "$TMP/firewall-calls"
if grep -q 'wlan0 -j DROP' "$TMP/firewall-calls"; then
    echo "Patched script still emitted an anti-tamper drop." >&2
    exit 1
fi

BACKUPS=$DEVICE/home/bticino/cfg/extra/root-access/network-fix
test -n "$(find "$BACKUPS" -name 'iptables.*.original' -print -quit)"
test -n "$(find "$BACKUPS" -name 'iptables6.*.original' -print -quit)"
ORIGINAL4=$(find "$BACKUPS" -name 'iptables.*.original' -print -quit)
ORIGINAL6=$(find "$BACKUPS" -name 'iptables6.*.original' -print -quit)
cmp "$TMP/iptables.original" "$ORIGINAL4"
cmp "$TMP/iptables6.original" "$ORIGINAL6"
test ! -x "$ORIGINAL4"
test ! -x "$ORIGINAL6"

printf 'C3X2 normal-network fake-root tests: PASS\n'
