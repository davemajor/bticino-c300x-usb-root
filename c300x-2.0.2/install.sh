#!/bin/sh
# Install the non-destructive C300X 1.7.x/2.0.2 ARMhf USB root payload.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
VOLUME=${1:-/Volumes/C300X}
VOLUME=${VOLUME%/}
PUBKEY=${2:-$HOME/.ssh/c300x_rsa.pub}

if [ ! -d "$VOLUME" ]; then
    echo "Volume not found: $VOLUME" >&2
    exit 1
fi
if [ ! -f "$VOLUME/README" ] || [ ! -d "$VOLUME/common-licenses" ]; then
    echo "Missing README/common-licenses; this does not look like the C300X USB-key." >&2
    exit 1
fi
if [ ! -s "$PUBKEY" ] || ! ssh-keygen -lf "$PUBKEY" >/dev/null; then
    echo "Invalid or missing SSH public key: $PUBKEY" >&2
    exit 1
fi
for file in "$BASE/access/c300x-ssh" "$BASE/access/enable-root.sh"; do
    if [ ! -s "$file" ]; then
        echo "Missing access payload: $file" >&2
        exit 1
    fi
done

BACKUP=${BACKUP_DIR:-$PWD/c300x-usbkey-backup-$(date +%Y%m%d-%H%M%S)}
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
copy_payload "$BASE/payload/libcrypto.so.1.0.2" "$VOLUME/lib/libcrypto.so.1.0.2"
copy_payload "$BASE/payload/libcrreal.so" "$VOLUME/lib/libcrreal.so"
copy_payload "$BASE/access/enable-root.sh" "$VOLUME/lib/enable-root.sh"
copy_payload "$BASE/access/c300x-ssh" "$VOLUME/lib/c300x-ssh"
copy_payload "$PUBKEY" "$VOLUME/lib/authorized_keys"
find "$VOLUME/lib" -name '._*' -delete
cmp "$BASE/payload/libcrypto.so.1.0.2" "$VOLUME/lib/libcrypto.so.1.0.2"
cmp "$BASE/payload/libcrreal.so" "$VOLUME/lib/libcrreal.so"
cmp "$BASE/access/enable-root.sh" "$VOLUME/lib/enable-root.sh"
cmp "$BASE/access/c300x-ssh" "$VOLUME/lib/c300x-ssh"
cmp "$PUBKEY" "$VOLUME/lib/authorized_keys"
sync

cat <<EOF
USB root payload installed and byte-verified with public key: $PUBKEY

  1. Eject the C300X volume and shut down cleanly through the normal UI.
     Do not power-cut immediately after copying.
  2. Power on. The constructor installs public-key Dropbear, disables automatic
     updates, suppresses reduced operations, and remounts the rootfs read-only.
  3. Check C300X_ROOT_PROOF.txt for uid=0, stack_restore=0, flexisip_state=0,
     and root_access=0.
  4. Connect with the matching private key:

     ssh -i /path/to/matching_private_key root@DEVICE_IP

Once the rc5 Dropbear link is installed, the USB constructor is no longer needed.
EOF
