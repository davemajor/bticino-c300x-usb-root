#!/bin/sh
set -eu

KIT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/c3x2-update-guard-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM
DEVICE=$TMP/device
export C3X2_ROOT=$DEVICE
export C3X2_TEST_MODE=1

mkdir -p "$DEVICE/home/bticino/cfg/extra/FW" "$DEVICE/home/bticino/bin"
cat > "$DEVICE/home/bticino/cfg/fw_manager" <<'EOF'
[General Parameters]
Logfile=/var/tmp/fw_manager.log
[firwareUpdate]
install_time_range=1
auto_install=1
auto_download=1
EOF

# If the guard ever executes this original, the test detects its side effect.
cat > "$DEVICE/home/bticino/bin/dedrifupdater" <<EOF
#!/bin/sh
printf 'real updater ran\n' > '$TMP/original-ran'
exit 99
EOF
chmod 755 "$DEVICE/home/bticino/bin/dedrifupdater"
cp -p "$DEVICE/home/bticino/bin/dedrifupdater" "$TMP/original"
printf 'staged test package\n' > "$DEVICE/home/bticino/cfg/extra/FW/UPGRADE.fwz"
cp -p "$DEVICE/home/bticino/cfg/fw_manager" "$TMP/fw_manager.original"
CONFIG_OUTPUT=$(sha256sum "$DEVICE/home/bticino/cfg/fw_manager")
CONFIG_SHA=${CONFIG_OUTPUT%% *}

"$KIT/disable-updates.sh" > "$TMP/disable-1.out" 2>&1
grep -q C3X2_UPDATE_GUARD_V1 "$DEVICE/home/bticino/bin/dedrifupdater"
cmp "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater.original"
grep -q '^auto_install=0$' "$DEVICE/home/bticino/cfg/fw_manager"
grep -q '^auto_download=0$' "$DEVICE/home/bticino/cfg/fw_manager"
VERSIONED_CONFIG=$DEVICE/home/bticino/cfg/extra/root-access/fw_manager.$CONFIG_SHA.before-disable-updates
test -f "$VERSIONED_CONFIG"
cmp "$TMP/fw_manager.original" "$VERSIONED_CONFIG"
test ! -x "$VERSIONED_CONFIG"

set +e
"$DEVICE/home/bticino/bin/dedrifupdater" > "$TMP/block.out" 2>&1
STATUS=$?
set -e
test "$STATUS" -eq 126
test ! -e "$TMP/original-ran"
grep -q 'blocked dedrifupdater' "$TMP/block.out"
test ! -x "$DEVICE/home/bticino/bin/dedrifupdater.original"

# Reapplying the guard must not replace the preserved original with the wrapper.
"$KIT/disable-updates.sh" > "$TMP/disable-2.out" 2>&1
cmp "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater.original"

# Allowing an update restores the original exactly and is idempotent when off.
"$KIT/allow-update.sh" > "$TMP/allow-1.out" 2>&1
cmp "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater"
test ! -e "$DEVICE/home/bticino/bin/dedrifupdater.original"
"$KIT/allow-update.sh" > "$TMP/allow-2.out" 2>&1
cmp "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater"

# A changed preserved binary must never be restored over the active guard.
"$KIT/disable-updates.sh" > "$TMP/disable-3.out" 2>&1
printf 'tampered\n' >> "$DEVICE/home/bticino/bin/dedrifupdater.original"
set +e
"$KIT/allow-update.sh" > "$TMP/tamper.out" 2>&1
TAMPER_STATUS=$?
set -e
test "$TAMPER_STATUS" -ne 0
grep -q C3X2_UPDATE_GUARD_V1 "$DEVICE/home/bticino/bin/dedrifupdater"
test ! -e "$TMP/original-ran"

# Force the post-replacement hash to fail. EXIT cleanup must roll back the guard.
cp -p "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater.original"
chmod 600 "$DEVICE/home/bticino/bin/dedrifupdater.original"
mkdir -p "$TMP/fakebin"
REAL_SHA256SUM=$(command -v sha256sum)
cat > "$TMP/fakebin/sha256sum" <<EOF
#!/bin/sh
STATE='$TMP/sha256-calls'
N=0
if [ -f "\$STATE" ]; then read -r N < "\$STATE"; fi
N=\$((N + 1))
printf '%s\n' "\$N" > "\$STATE"
if [ "\$N" -eq 3 ]; then exit 1; fi
exec '$REAL_SHA256SUM' "\$@"
EOF
chmod 755 "$TMP/fakebin/sha256sum"
set +e
PATH="$TMP/fakebin:$PATH" "$KIT/allow-update.sh" > "$TMP/rollback.out" 2>&1
ROLLBACK_STATUS=$?
set -e
test "$ROLLBACK_STATUS" -ne 0
grep -q 'guard rolled back' "$TMP/rollback.out"
grep -q C3X2_UPDATE_GUARD_V1 "$DEVICE/home/bticino/bin/dedrifupdater"
cmp "$TMP/original" "$DEVICE/home/bticino/bin/dedrifupdater.original"
test ! -e "$TMP/original-ran"

printf 'C3X2 update guard fake-root tests: PASS\n'
