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

for file in libcrypto.so.3 libcrreal.so sshd_config; do
    if [ ! -s "$BASE/payload/$file" ]; then
        echo "Missing payload file: $BASE/payload/$file" >&2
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
copy_payload "$BASE/payload/sshd_config" "$VOLUME/lib/sshd_config"
copy_payload "$PUBKEY" "$VOLUME/lib/authorized_keys"
find "$VOLUME/lib" -name '._*' -delete

cmp "$BASE/payload/libcrypto.so.3" "$VOLUME/lib/libcrypto.so.3"
cmp "$BASE/payload/libcrreal.so" "$VOLUME/lib/libcrreal.so"
cmp "$BASE/payload/sshd_config" "$VOLUME/lib/sshd_config"
cmp "$PUBKEY" "$VOLUME/lib/authorized_keys"
sync

cat <<EOF

Installation verified. No rootfs or boot-chain files were changed.

Next:
  1. Cleanly eject the C300X2 volume.
  2. Reboot the C3X2. For the first attempt, keep its WiFi network isolated
     from the Internet.
  3. SSH as root using the private key matching $PUBKEY

     WiFi:  ssh -i /path/to/private_key root@DEVICE_IP
     RNDIS: ssh -i /path/to/private_key root@192.168.129.1

The volume will contain C3X2_STAGE2.txt with installation/launch status.
EOF
