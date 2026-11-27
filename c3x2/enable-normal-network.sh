#!/bin/sh
# Disable only the C3X2 USB-lib anti-tamper branch, preserving normal firewalling.
# Run on the rooted C3X2. Offline tests require C3X2_TEST_MODE=1 and C3X2_ROOT.
set -eu

ROOT=${C3X2_ROOT:-}
SCRIPT4=$ROOT/etc/network/if-pre-up.d/iptables
SCRIPT6=$ROOT/etc/network/if-pre-up.d/iptables6
BACKUP_DIR=$ROOT/home/bticino/cfg/extra/root-access/network-fix
MARKER=C3X2_NORMAL_NETWORK_V1
SSH_MARKER=C3X2_LOCAL_ROOT_SSH_V1
ORIGINAL_LINE='if [ "$(ls -A $USER_LIBDIR 2> /dev/null)" ]; then'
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

prepare_script()
{
    SOURCE=$1
    TOOL=$2
    RESULT=$SOURCE.normal-network.$$

    if grep -q "$MARKER" "$SOURCE"; then
        # Idempotent: validate and stage an unchanged replacement.
        grep -q "$SSH_MARKER" "$SOURCE"
        cp -p "$SOURCE" "$RESULT"
        chmod 755 "$RESULT"
        bash -n "$RESULT"
        return 0
    fi
    if ! grep -Fqx "$ORIGINAL_LINE" "$SOURCE"; then
        echo "Unrecognized anti-tamper condition in $SOURCE; no patch applied." >&2
        return 1
    fi

    SOURCE_SHA=$(sha256_of "$SOURCE") || return 1
    BACKUP=$BACKUP_DIR/$(basename "$SOURCE").$SOURCE_SHA.original
    if [ -f "$BACKUP" ] && ! cmp -s "$SOURCE" "$BACKUP"; then
        echo "Backup mismatch: $BACKUP" >&2
        return 1
    fi
    if [ ! -f "$BACKUP" ]; then
        BACKUP_TMP=$BACKUP.tmp.$$
        cp -p "$SOURCE" "$BACKUP_TMP"
        chmod 600 "$BACKUP_TMP"
        mv "$BACKUP_TMP" "$BACKUP"
    fi

    awk -v marker="$MARKER" -v ssh_marker="$SSH_MARKER" \
        -v original="$ORIGINAL_LINE" -v tool="$TOOL" '
    BEGIN { replacements = 0 }
    $0 == original {
        print "if false; then # " marker
        replacements++
        next
    }
    { print }
    END {
        if (replacements != 1)
            exit 42
        print ""
        print "# " ssh_marker
        print tool " -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT"
        print tool " -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT"
    }
    ' "$SOURCE" > "$RESULT"
    chmod 755 "$RESULT"
    bash -n "$RESULT"
    grep -q "$MARKER" "$RESULT"
    grep -q "$SSH_MARKER" "$RESULT"
}

for REQUIRED in "$SCRIPT4" "$SCRIPT6"; do
    if [ ! -f "$REQUIRED" ]; then
        echo "Missing $REQUIRED" >&2
        exit 1
    fi
done
mkdir -p "$BACKUP_DIR"

if [ -z "$ROOT" ]; then
    mount -o remount,rw /
    REMOUNT_NEEDED=1
fi

# Prepare and syntax-check both before replacing either one.
prepare_script "$SCRIPT4" iptables
TMP4=$RESULT
prepare_script "$SCRIPT6" ip6tables
TMP6=$RESULT
mv "$TMP4" "$SCRIPT4"
mv "$TMP6" "$SCRIPT6"
grep -q "$MARKER" "$SCRIPT4"
grep -q "$MARKER" "$SCRIPT6"

if [ -z "$ROOT" ]; then
    chown root:root "$SCRIPT4" "$SCRIPT6"

    # Remove only the anti-tamper rules. All normal firewall rules remain.
    while iptables -C INPUT -i wlan0 -j DROP 2>/dev/null; do
        iptables -D INPUT -i wlan0 -j DROP
    done
    while iptables -C OUTPUT -o wlan0 -j DROP 2>/dev/null; do
        iptables -D OUTPUT -o wlan0 -j DROP
    done
    while ip6tables -C INPUT -i wlan0 -j DROP 2>/dev/null; do
        ip6tables -D INPUT -i wlan0 -j DROP
    done
    while ip6tables -C OUTPUT -o wlan0 -j DROP 2>/dev/null; do
        ip6tables -D OUTPUT -o wlan0 -j DROP
    done

    sync
    mount -o remount,ro /
    REMOUNT_NEEDED=0
fi

printf 'Normal IPv4/IPv6 firewall paths enabled; USB-lib anti-tamper branch disabled.\n'
printf 'Originals and hashes preserved under %s\n' "$BACKUP_DIR"
