#!/bin/sh
# Executed by the MX constructor to install persistent public-key SSH access.
set -eu

EXTRA=/home/bticino/cfg/extra
PAYLOAD=$EXTRA/usbkey_dir/lib
BACKUP=$EXTRA/root-access-originals
SSH_INIT=/etc/init.d/mx-ssh
SSH_LINK=/etc/rc5.d/S99mx-ssh
APPS=/etc/init.d/bt_daemon-apps.sh

[ "$(id -u)" -eq 0 ]
[ -s "$PAYLOAD/authorized_keys" ]
[ -s "$PAYLOAD/mx-ssh" ]

mkdir -p "$BACKUP"
for file in "$APPS" "$SSH_INIT" /home/root/.ssh/authorized_keys; do
    if [ -e "$file" ] && [ ! -e "$BACKUP/$(basename "$file")" ]; then
        cp -p "$file" "$BACKUP/$(basename "$file")"
    fi
done

mount -o remount,rw /
trap 'mount -o remount,ro / 2>/dev/null || true' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p /home/root/.ssh
chown root:root /home/root /home/root/.ssh
chmod 700 /home/root/.ssh
cp "$PAYLOAD/authorized_keys" /home/root/.ssh/authorized_keys
chown root:root /home/root/.ssh/authorized_keys
chmod 600 /home/root/.ssh/authorized_keys

cp "$PAYLOAD/mx-ssh" "$SSH_INIT"
chown root:root "$SSH_INIT"
chmod 755 "$SSH_INIT"
ln -sfn ../init.d/mx-ssh "$SSH_LINK"

# Keep the USB library path but suppress reduced operations.
sed -i '/ls -A \$USER_LIBDIR/ s/^[[:space:]]*if .*$/\tif false; then/' "$APPS"
grep -Eq '^[[:space:]]*if false; then$' "$APPS"

sync
mount -o remount,ro /
trap - EXIT INT TERM

"$SSH_INIT" start

# Confirm the independent daemon created a live pid before reporting success.
tries=0
while [ "$tries" -lt 15 ]; do
    if "$SSH_INIT" status >/dev/null 2>&1; then
        break
    fi
    sleep 1
    tries=$((tries + 1))
done
"$SSH_INIT" status >/dev/null

printf 'Persistent public-key Dropbear installed and running.\n'
printf 'Reduced-operations branch disabled; rootfs remounted read-only.\n'
