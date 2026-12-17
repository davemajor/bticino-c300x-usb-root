#!/bin/sh
# Install the single-stage C3X2 local-root payload onto its USB-key volume.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    echo "Usage: $0 /path/to/C300X2 [/path/to/authorized_key.pub]" >&2
    exit 2
fi

VOLUME=${1%/}
PUBKEY=${2:-$HOME/.ssh/id_ed25519.pub}

if [ ! -d "$VOLUME" ]; then
    echo "Volume not found: $VOLUME" >&2
    exit 1
fi
if [ ! -f "$VOLUME/README" ] || [ ! -d "$VOLUME/common-licenses" ]; then
    echo "This does not look like the C3X2 USB-key volume (missing README/common-licenses)." >&2
    exit 1
fi
if [ ! -s "$PUBKEY" ]; then
    echo "Public key not found or empty: $PUBKEY" >&2
    exit 1
fi
if ! ssh-keygen -lf "$PUBKEY" >/dev/null; then
    echo "Invalid SSH public key file: $PUBKEY" >&2
    exit 1
fi

SSH_LOG_LEVEL=${SSH_LOG_LEVEL:-ERROR}
case "$SSH_LOG_LEVEL" in
    QUIET|ERROR|DEBUG1) ;;
    *)
        echo "Invalid SSH_LOG_LEVEL: $SSH_LOG_LEVEL (use QUIET, ERROR, or DEBUG1)" >&2
        exit 1
        ;;
esac

for file in libcrypto.so.3 libcrreal.so sshd_config; do
    if [ ! -s "$BASE/payload/$file" ]; then
        echo "Missing payload file: $BASE/payload/$file" >&2
        exit 1
    fi
done
for file in disable-updates.sh allow-update.sh enable-normal-network.sh; do
    if [ ! -s "$BASE/$file" ]; then
        echo "Missing setup helper: $BASE/$file" >&2
        exit 1
    fi
done

BACKUP=${BACKUP_DIR:-$PWD/c3x2-usbkey-backup-$(date +%Y%m%d-%H%M%S)}
if [ -e "$BACKUP" ]; then
    echo "Backup destination already exists: $BACKUP" >&2
    exit 1
fi

if command -v ditto >/dev/null 2>&1; then
    ditto "$VOLUME" "$BACKUP"
else
    mkdir -p "$BACKUP"
    cp -a "$VOLUME"/. "$BACKUP"/
fi
printf 'USB-key backup: %s\n' "$BACKUP"

copy_payload() {
    if [ "$(uname -s)" = "Darwin" ]; then
        cp -X "$1" "$2"
    else
        cp "$1" "$2"
    fi
}

mkdir -p "$VOLUME/lib"
copy_payload "$BASE/payload/libcrypto.so.3" "$VOLUME/lib/libcrypto.so.3"
copy_payload "$BASE/payload/libcrreal.so" "$VOLUME/lib/libcrreal.so"
RENDERED_SSHD_CONFIG=$(mktemp "${TMPDIR:-/tmp}/c3x2-sshd_config.XXXXXX")
trap 'rm -f "$RENDERED_SSHD_CONFIG"' EXIT
sed "s/@@SSH_LOG_LEVEL@@/$SSH_LOG_LEVEL/" "$BASE/payload/sshd_config" > "$RENDERED_SSHD_CONFIG"
copy_payload "$RENDERED_SSHD_CONFIG" "$VOLUME/lib/sshd_config"
copy_payload "$PUBKEY" "$VOLUME/lib/authorized_keys"
for file in disable-updates.sh allow-update.sh enable-normal-network.sh; do
    copy_payload "$BASE/$file" "$VOLUME/lib/$file"
done
find "$VOLUME/lib" -name '._*' -delete

cmp "$BASE/payload/libcrypto.so.3" "$VOLUME/lib/libcrypto.so.3"
cmp "$BASE/payload/libcrreal.so" "$VOLUME/lib/libcrreal.so"
cmp "$RENDERED_SSHD_CONFIG" "$VOLUME/lib/sshd_config"
cmp "$PUBKEY" "$VOLUME/lib/authorized_keys"
for file in disable-updates.sh allow-update.sh enable-normal-network.sh; do
    cmp "$BASE/$file" "$VOLUME/lib/$file"
done
sync

cat <<EOF

Installation verified. The host installer changed only the USB-key volume.

At boot, the device constructor will install the update guard and disable the
stock USB-lib anti-tamper branch while retaining the normal firewall and SSH.
The device rootfs is restored read-only after those setup steps.

sshd LogLevel: $SSH_LOG_LEVEL (override with SSH_LOG_LEVEL=QUIET|ERROR|DEBUG1).

Next:
  1. Cleanly eject the C300X2 volume.
  2. Reboot the C3X2. An isolated first-boot network remains a useful safeguard.
  3. SSH as root using the private key matching $PUBKEY

     WiFi:  ssh -i /path/to/private_key root@DEVICE_IP
     RNDIS: ssh -i /path/to/private_key root@192.168.129.1

The volume will contain C3X2_STAGE2.txt with installation/launch status.
EOF
