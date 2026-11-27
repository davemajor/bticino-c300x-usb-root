#!/bin/sh
# Restore the preserved C3X2 firmware installer for an intentional update.
# This does not change fw_manager policy flags or reboot the device.
# Offline tests require C3X2_TEST_MODE=1 and C3X2_ROOT.
set -eu

ROOT=${C3X2_ROOT:-}
UPDATER=$ROOT/home/bticino/bin/dedrifupdater
REAL_UPDATER=$UPDATER.original
GUARD_DIR=$ROOT/home/bticino/cfg/extra/root-access/update-guard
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

if [ ! -f "$UPDATER" ]; then
    echo "Missing $UPDATER" >&2
    exit 1
fi
if grep -q "$GUARD_MARKER" "$UPDATER" 2>/dev/null; then
    :
else
    STATUS=$?
    if [ "$STATUS" -gt 1 ]; then
        echo "Could not inspect $UPDATER for the guard marker." >&2
        exit 1
    fi
    if [ -e "$REAL_UPDATER" ]; then
        echo "Guard marker is absent but $REAL_UPDATER exists; refusing cleanup." >&2
        exit 1
    fi
    printf 'Installer guard is not active; no change made.\n'
    exit 0
fi
if [ ! -f "$REAL_UPDATER" ] || [ ! -f "$HASH_FILE" ]; then
    echo "Preserved installer or hash is missing; refusing to allow an update." >&2
    exit 1
fi

EXPECTED_SHA=$(awk 'NR == 1 { print $1 }' "$HASH_FILE")
if ! valid_sha "$EXPECTED_SHA"; then
    echo "Invalid preserved-installer hash in $HASH_FILE" >&2
    exit 1
fi
ORIGINAL_BACKUP=$GUARD_DIR/dedrifupdater.$EXPECTED_SHA.original
ACTUAL_SHA=$(sha256_of "$REAL_UPDATER") || {
    echo "Could not hash the preserved installer." >&2
    exit 1
}
if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then
    echo "Preserved installer SHA-256 mismatch; refusing to restore it." >&2
    exit 1
fi
if [ ! -f "$ORIGINAL_BACKUP" ] || ! cmp -s "$REAL_UPDATER" "$ORIGINAL_BACKUP"; then
    echo "Preserved installer backup mismatch; refusing to restore it." >&2
    exit 1
fi

if [ -z "$ROOT" ]; then
    mount -o remount,rw /
    REMOUNT_NEEDED=1
fi

TMP=$UPDATER.allow-update.$$
GUARD_SAVE=$UPDATER.guard-save.$$
cp -p "$REAL_UPDATER" "$TMP"
chmod 755 "$TMP"
TMP_SHA=$(sha256_of "$TMP") || {
    rm -f "$TMP"
    echo "Could not hash the restoration copy." >&2
    exit 1
}
if [ "$TMP_SHA" != "$EXPECTED_SHA" ]; then
    rm -f "$TMP"
    echo "Restoration copy failed SHA-256 verification." >&2
    exit 1
fi

# Keep an executable rollback guard and the real copy until every final check
# succeeds. Any post-replacement failure restores the guard, not an open path.
cp -p "$UPDATER" "$GUARD_SAVE"
chmod 755 "$GUARD_SAVE"
mv "$TMP" "$UPDATER"

RESTORED_SHA=''
if ! RESTORED_SHA=$(sha256_of "$UPDATER"); then
    mv "$GUARD_SAVE" "$UPDATER"
    echo "Could not verify the restored installer; guard rolled back." >&2
    exit 1
fi
if [ "$RESTORED_SHA" != "$EXPECTED_SHA" ]; then
    mv "$GUARD_SAVE" "$UPDATER"
    echo "Restored installer failed final SHA-256 verification; guard rolled back." >&2
    exit 1
fi
if grep -q "$GUARD_MARKER" "$UPDATER" 2>/dev/null; then
    mv "$GUARD_SAVE" "$UPDATER"
    echo "Guard marker remains after restoration; guard rolled back." >&2
    exit 1
else
    STATUS=$?
    if [ "$STATUS" -gt 1 ]; then
        mv "$GUARD_SAVE" "$UPDATER"
        echo "Could not verify guard removal; guard rolled back." >&2
        exit 1
    fi
fi

rm -f "$GUARD_SAVE" "$REAL_UPDATER"
if [ -z "$ROOT" ]; then
    chown root:root "$UPDATER"
    sync
    mount -o remount,ro /
    REMOUNT_NEEDED=0
fi

printf 'Original installer restored and verified at %s\n' "$UPDATER"
printf 'Installer guard is OFF. Explicit and normal update invocations are unguarded.\n'
printf 'fw_manager policy flags were not changed and remain zero if previously set.\n'
