#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/c300x-usb-root-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM

ssh-keygen -q -t ed25519 -N '' -f "$TMP/testkey"
ssh-keygen -q -t rsa -b 2048 -N '' -f "$TMP/testkey-rsa"

for script in \
    "$ROOT/c300x/install.sh" \
    "$ROOT/c300x/access/enable-root.sh" \
    "$ROOT/c300x/access/c300x-ssh" \
    "$ROOT/c300x-2.0.2/install.sh" \
    "$ROOT/c300x-2.0.2/access/enable-root.sh" \
    "$ROOT/c300x-2.0.2/access/c300x-ssh" \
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
    "$ROOT/c300x/source/build.py" \
    "$ROOT/c300x-2.0.2/source/build.py" \
    "$ROOT/c3x2/source/build.py"

# C300X 3.0.6 and C3X2 use Ed25519; C300X 2.0.2 Dropbear 2017.75 needs RSA.
for kit in c300x c300x-2.0.2 c3x2; do
    case "$kit" in
        c300x)
            volume_name=C300X
            pubkey=$TMP/testkey.pub
            shim=libcrypto.so.3
            real=libcrreal.so
            ;;
        c300x-2.0.2)
            volume_name=C300X
            pubkey=$TMP/testkey-rsa.pub
            shim=libcrypto.so.1.0.2
            real=libcrreal.so
            ;;
        c3x2)
            volume_name=C300X2
            pubkey=$TMP/testkey.pub
            shim=libcrypto.so.3
            real=libcrreal.so
            ;;
    esac

    volume=$TMP/$kit-volume
    mkdir -p "$volume/common-licenses"
    printf 'Test C300X USB-key volume\n' > "$volume/README"

    BACKUP_DIR="$TMP/$kit-backup" \
        "$ROOT/$kit/install.sh" "$volume" "$pubkey" >/dev/null

    cmp "$ROOT/$kit/payload/$shim" "$volume/lib/$shim"
    cmp "$ROOT/$kit/payload/$real" "$volume/lib/$real"
    cmp "$pubkey" "$volume/lib/authorized_keys"
    test -f "$TMP/$kit-backup/README"

    if [ "$kit" = c300x ] || [ "$kit" = c300x-2.0.2 ]; then
        cmp "$ROOT/$kit/access/c300x-ssh" "$volume/lib/c300x-ssh"
        cmp "$ROOT/$kit/access/enable-root.sh" "$volume/lib/enable-root.sh"
    else
        sed 's/@@SSH_LOG_LEVEL@@/ERROR/' "$ROOT/c3x2/payload/sshd_config" > "$TMP/expected-sshd_config"
        cmp "$TMP/expected-sshd_config" "$volume/lib/sshd_config"
        for helper in disable-updates.sh allow-update.sh enable-normal-network.sh; do
            cmp "$ROOT/c3x2/$helper" "$volume/lib/$helper"
        done
    fi
    printf '%s simulated-volume install: PASS\n' "$kit"
done

# c3x2 install.sh: SSH_LOG_LEVEL default, override, and validation.
c3x2_volume=$TMP/c3x2-loglevel-volume
mkdir -p "$c3x2_volume/common-licenses"
printf 'Test C300X USB-key volume\n' > "$c3x2_volume/README"

SSH_LOG_LEVEL=DEBUG1 BACKUP_DIR="$TMP/c3x2-loglevel-backup" \
    "$ROOT/c3x2/install.sh" "$c3x2_volume" "$TMP/testkey.pub" >/dev/null
sed 's/@@SSH_LOG_LEVEL@@/DEBUG1/' "$ROOT/c3x2/payload/sshd_config" > "$TMP/expected-sshd_config-debug1"
cmp "$TMP/expected-sshd_config-debug1" "$c3x2_volume/lib/sshd_config"

if SSH_LOG_LEVEL=VERBOSE "$ROOT/c3x2/install.sh" "$c3x2_volume" "$TMP/testkey.pub" \
    >/dev/null 2>&1; then
    echo "c3x2/install.sh accepted an invalid SSH_LOG_LEVEL" >&2
    exit 1
fi
printf 'c3x2 SSH_LOG_LEVEL override/validation: PASS\n'

printf 'Shell and Python syntax checks: PASS\n'
printf 'All offline tests passed.\n'
