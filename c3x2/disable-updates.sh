#!/bin/sh
# Disable normal automatic C3X2 firmware download/install without killing services.
# Run on the rooted C3X2. Set C3X2_ROOT only for offline/test images.
set -eu

ROOT=${C3X2_ROOT:-}
CONFIG=$ROOT/home/bticino/cfg/fw_manager
BACKUP_DIR=$ROOT/home/bticino/cfg/extra/root-access
BACKUP=$BACKUP_DIR/fw_manager.before-disable-updates

if [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
    echo "Run as root on the C3X2." >&2
    exit 1
fi
if [ ! -f "$CONFIG" ]; then
    echo "Missing $CONFIG" >&2
    exit 1
fi
if ! grep -q '^\[firwareUpdate\]$' "$CONFIG"; then
    echo "Expected [firwareUpdate] section not found in $CONFIG" >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"
if [ ! -f "$BACKUP" ]; then
    cp -p "$CONFIG" "$BACKUP"
fi

if [ -z "$ROOT" ]; then
    mount -o remount,rw /
    trap 'mount -o remount,ro / 2>/dev/null || true' EXIT INT TERM
fi

TMP=$CONFIG.disable-updates.$$
awk '
BEGIN { in_target = 0; found = 0 }
/^\[firwareUpdate\][[:space:]]*$/ {
    found = 1
    in_target = 1
    print
    next
}
/^\[/ {
    if (in_target) {
        print "auto_install=0"
        print "auto_download=0"
        in_target = 0
    }
    print
    next
}
{
    if (in_target && $0 ~ /^auto_(install|download)[[:space:]]*=/)
        next
    print
}
END {
    if (!found)
        exit 42
    if (in_target) {
        print "auto_install=0"
        print "auto_download=0"
    }
}
' "$CONFIG" > "$TMP"

# Verify the result before replacing the original.
awk '
BEGIN { FS = "="; section = 0; found = 0; download = 1; install = 1 }
/^\[/ { section = ($0 == "[firwareUpdate]"); if (section) found = 1 }
section && /^auto_download[[:space:]]*=/ { download = ($2 + 0) }
section && /^auto_install[[:space:]]*=/ { install = ($2 + 0) }
END { exit !(found && download == 0 && install == 0) }
' "$TMP"

cat "$TMP" > "$CONFIG"
rm -f "$TMP"
chmod 644 "$CONFIG"
if [ -z "$ROOT" ]; then
    chown root:root "$CONFIG"
    sync
    mount -o remount,ro /
    trap - EXIT INT TERM
fi

printf 'Automatic firmware download and installation disabled in %s\n' "$CONFIG"
printf 'Original preserved at %s\n' "$BACKUP"
printf 'Reboot while the device remains isolated from WAN to apply the policy.\n'

if [ -f "$ROOT/home/bticino/cfg/extra/FW/UPGRADE.fwz" ]; then
    printf 'WARNING: a staged UPGRADE.fwz exists; inspect/quarantine it before reboot.\n' >&2
fi
