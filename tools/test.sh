#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/c300x-usb-root-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM

ssh-keygen -q -t ed25519 -N '' -f "$TMP/testkey"

for script in \
    "$ROOT/c300x/install.sh" \
    "$ROOT/c300x/access/enable-root.sh" \
    "$ROOT/c300x/access/c300x-ssh" \
    "$ROOT/c3x2/install.sh" \
    "$ROOT/c3x2/disable-updates.sh" \
    "$ROOT/c3x2/allow-update.sh" \
    "$ROOT/c3x2/enable-normal-network.sh" \
    "$ROOT/c3x2/tests/update-guard.sh" \
    "$ROOT/c3x2/tests/normal-network.sh"; do
    sh -n "$script"
done

sh "$ROOT/c3x2/tests/update-guard.sh"
sh "$ROOT/c3x2/tests/normal-network.sh"

PYTHONPYCACHEPREFIX="$TMP/pycache" python3 -m py_compile \
    "$ROOT/c300x/source/build.py" "$ROOT/c3x2/source/build.py"

for kit in c300x c3x2; do
    if [ "$kit" = c300x ]; then
        volume_name=C300X
    else
        volume_name=C300X2
    fi
    volume=$TMP/$volume_name
    mkdir -p "$volume/common-licenses"
    printf 'Test C300X USB-key volume\n' > "$volume/README"

    BACKUP_DIR="$TMP/$kit-backup" \
        "$ROOT/$kit/install.sh" "$volume" "$TMP/testkey.pub" >/dev/null

    cmp "$ROOT/$kit/payload/libcrypto.so.3" "$volume/lib/libcrypto.so.3"
    cmp "$ROOT/$kit/payload/libcrreal.so" "$volume/lib/libcrreal.so"
    cmp "$TMP/testkey.pub" "$volume/lib/authorized_keys"
    test -f "$TMP/$kit-backup/README"

    if [ "$kit" = c300x ]; then
        cmp "$ROOT/c300x/access/c300x-ssh" "$volume/lib/c300x-ssh"
        cmp "$ROOT/c300x/access/enable-root.sh" "$volume/lib/enable-root.sh"
    else
        cmp "$ROOT/c3x2/payload/sshd_config" "$volume/lib/sshd_config"
        for helper in disable-updates.sh allow-update.sh enable-normal-network.sh; do
            cmp "$ROOT/c3x2/$helper" "$volume/lib/$helper"
        done
    fi
    printf '%s simulated-volume install: PASS\n' "$kit"
done

printf 'Shell and Python syntax checks: PASS\n'
printf 'All offline tests passed.\n'
