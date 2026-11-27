#!/bin/sh
# Guard the normal C3X2 firmware installer, then set update policy flags.
# Run on the rooted C3X2. Offline tests require C3X2_TEST_MODE=1 and C3X2_ROOT.
set -eu

ROOT=${C3X2_ROOT:-}
CONFIG=$ROOT/home/bticino/cfg/fw_manager
BACKUP_DIR=$ROOT/home/bticino/cfg/extra/root-access
BACKUP=$BACKUP_DIR/fw_manager.before-disable-updates
UPDATER=$ROOT/home/bticino/bin/dedrifupdater
REAL_UPDATER=$UPDATER.original
GUARD_DIR=$BACKUP_DIR/update-guard
HASH_FILE=$GUARD_DIR/active.sha256
GUARD_MARKER=C3X2_UPDATE_GUARD_V1
REMOUNT_NEEDED=0

if [ -n "$ROOT" ]; then
    if [ "${C3X2_TEST_MODE:-}" != 1 ] || [ "$ROOT" = / ]; then
        echo "C3X2_ROOT requires C3X2_TEST_MODE=1 and a non-/ test root." >&2
        exit 1
    fi
elif [ "$(id -u)" -ne 0 ]; then
    echo "Run as root on the C3X2." >&2
    exit 1
fi

cleanup()
{
    STATUS=$?
    trap - EXIT HUP INT TERM
    if [ "$REMOUNT_NEEDED" -eq 1 ]; then
        if ! mount -o remount,ro /; then
            echo "ERROR: could not restore / read-only." >&2
            STATUS=1
        fi
    fi
    exit "$STATUS"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

valid_sha()
{
    [ "${#1}" -eq 64 ] && case "$1" in *[!0-9a-f]*) false ;; *) true ;; esac
}

sha256_of()
{
    OUTPUT=$(sha256sum "$1") || return 1
    HASH=${OUTPUT%% *}
    valid_sha "$HASH" || return 1
    printf '%s\n' "$HASH"
}

for REQUIRED in "$CONFIG" "$UPDATER"; do
    if [ ! -f "$REQUIRED" ]; then
        echo "Missing $REQUIRED" >&2
        exit 1
    fi
done
if ! grep -q '^\[firwareUpdate\]$' "$CONFIG"; then
    echo "Expected [firwareUpdate] section not found in $CONFIG" >&2
    exit 1
fi

CONFIG_SHA=$(sha256_of "$CONFIG") || {
    echo "Could not calculate the updater-configuration SHA-256." >&2
    exit 1
}
VERSIONED_BACKUP=$BACKUP_DIR/fw_manager.$CONFIG_SHA.before-disable-updates
mkdir -p "$BACKUP_DIR" "$GUARD_DIR"
if [ ! -f "$BACKUP" ]; then
    cp -p "$CONFIG" "$BACKUP"
fi
if [ ! -f "$VERSIONED_BACKUP" ]; then
    cp -p "$CONFIG" "$VERSIONED_BACKUP"
    chmod 600 "$VERSIONED_BACKUP"
fi

if [ -z "$ROOT" ]; then
    mount -o remount,rw /
    REMOUNT_NEEDED=1
fi

# Establish the installation gate before changing any policy configuration.
if grep -q "$GUARD_MARKER" "$UPDATER" 2>/dev/null; then
    if [ ! -f "$HASH_FILE" ] || [ ! -f "$REAL_UPDATER" ]; then
        echo "Guard is active but its preserved installer or hash is missing." >&2
        exit 1
    fi
    EXPECTED_SHA=$(awk 'NR == 1 { print $1 }' "$HASH_FILE")
    valid_sha "$EXPECTED_SHA" || {
        echo "Invalid preserved-installer hash in $HASH_FILE" >&2
        exit 1
    }
else
    STATUS=$?
    if [ "$STATUS" -gt 1 ]; then
        echo "Could not inspect $UPDATER for the guard marker." >&2
        exit 1
    fi
    EXPECTED_SHA=$(sha256_of "$UPDATER") || {
        echo "Could not calculate the installer SHA-256." >&2
        exit 1
    }

    ORIGINAL_BACKUP=$GUARD_DIR/dedrifupdater.$EXPECTED_SHA.original
    if [ -f "$ORIGINAL_BACKUP" ] && ! cmp -s "$UPDATER" "$ORIGINAL_BACKUP"; then
        echo "Installer backup hash collision or corruption: $ORIGINAL_BACKUP" >&2
        exit 1
    fi
    if [ ! -f "$ORIGINAL_BACKUP" ]; then
        BACKUP_TMP=$ORIGINAL_BACKUP.tmp.$$
        cp -p "$UPDATER" "$BACKUP_TMP"
        chmod 600 "$BACKUP_TMP"
        mv "$BACKUP_TMP" "$ORIGINAL_BACKUP"
    fi

    if [ -e "$REAL_UPDATER" ] && ! cmp -s "$UPDATER" "$REAL_UPDATER"; then
        echo "Refusing to overwrite an unrelated $REAL_UPDATER" >&2
        exit 1
    fi
    if [ ! -f "$REAL_UPDATER" ]; then
        REAL_TMP=$REAL_UPDATER.tmp.$$
        cp -p "$UPDATER" "$REAL_TMP"
        chmod 600 "$REAL_TMP"
        mv "$REAL_TMP" "$REAL_UPDATER"
    fi

    HASH_TMP=$HASH_FILE.tmp.$$
    printf '%s\n' "$EXPECTED_SHA" > "$HASH_TMP"
    chmod 600 "$HASH_TMP"
    mv "$HASH_TMP" "$HASH_FILE"
fi

ORIGINAL_BACKUP=$GUARD_DIR/dedrifupdater.$EXPECTED_SHA.original
ACTUAL_SHA=$(sha256_of "$REAL_UPDATER") || {
    echo "Could not hash the preserved installer." >&2
    exit 1
}
if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ] || ! cmp -s "$REAL_UPDATER" "$ORIGINAL_BACKUP"; then
    echo "Preserved installer failed hash or byte verification." >&2
    exit 1
fi
chmod 600 "$REAL_UPDATER" "$ORIGINAL_BACKUP"

# This guard has no path to execute the real installer. allow-update.sh restores
# the verified original atomically and retains a rollback copy until verified.
GUARD_TMP=$UPDATER.guard.$$
cat > "$GUARD_TMP" <<'EOF'
#!/bin/sh
# C3X2_UPDATE_GUARD_V1
# Fail closed: no subprocesses, file writes, package parsing, or reboot.
printf '%s\n' "C3X2 update guard: blocked dedrifupdater pid=$$" >&2
printf '%s\n' "Run allow-update.sh as root only for an intentional firmware update." >&2
exit 126
EOF
chmod 755 "$GUARD_TMP"
mv "$GUARD_TMP" "$UPDATER"
if ! grep -q "$GUARD_MARKER" "$UPDATER"; then
    echo "Guard verification failed after installation." >&2
    exit 1
fi
# Replace policy configuration atomically only after the guard is verified.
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

awk '
BEGIN { FS = "="; section = 0; found = 0; download = 1; install = 1 }
/^\[/ { section = ($0 == "[firwareUpdate]"); if (section) found = 1 }
section && /^auto_download[[:space:]]*=/ { download = ($2 + 0) }
section && /^auto_install[[:space:]]*=/ { install = ($2 + 0) }
END { exit !(found && download == 0 && install == 0) }
' "$TMP"
chmod 644 "$TMP"
mv "$TMP" "$CONFIG"

if [ -z "$ROOT" ]; then
    chown root:root "$CONFIG" "$UPDATER" "$REAL_UPDATER"
    sync
    mount -o remount,ro /
    REMOUNT_NEEDED=0
fi

printf 'Installer guard active at %s\n' "$UPDATER"
printf 'Original installer preserved, non-executable, and verified at %s\n' "$REAL_UPDATER"
printf 'Policy flags set to zero in %s\n' "$CONFIG"
printf 'Downloads and notifications may still occur; normal installation is blocked.\n'
printf 'Use allow-update.sh only for an intentional firmware update.\n'

if [ -f "$ROOT/home/bticino/cfg/extra/FW/UPGRADE.fwz" ]; then
    printf 'NOTICE: a staged UPGRADE.fwz exists; the installer guard remains necessary.\n' >&2
fi
