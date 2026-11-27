#!/bin/sh
# Executed once by the ARMhf constructor to install persistent root SSH access.
set -eu

EXTRA=/home/bticino/cfg/extra
PAYLOAD=$EXTRA/usbkey_dir/lib
BACKUP=$EXTRA/root-access-originals
SSH_INIT=/etc/init.d/c300x-ssh
SSH_LINK=/etc/rc5.d/S99c300x-ssh
UPDATER=/home/bticino/cfg/SmartToolHLS
APPS=/etc/init.d/bt_daemon-apps.sh

[ "$(id -u)" -eq 0 ]
[ -s "$PAYLOAD/authorized_keys" ]
[ -s "$PAYLOAD/c300x-ssh" ]

mkdir -p "$BACKUP"
for file in "$UPDATER" "$APPS" "$SSH_INIT" /home/root/.ssh/authorized_keys; do
    [ ! -e "$file" ] || cp -p "$file" "$BACKUP/$(basename "$file")"
done

mount -o remount,rw /
trap 'mount -o remount,ro / 2>/dev/null || true' EXIT INT TERM

mkdir -p /home/root/.ssh
chown root:root /home/root /home/root/.ssh
chmod 700 /home/root/.ssh
cp "$PAYLOAD/authorized_keys" /home/root/.ssh/authorized_keys
chown root:root /home/root/.ssh/authorized_keys
chmod 600 /home/root/.ssh/authorized_keys

cp "$PAYLOAD/c300x-ssh" "$SSH_INIT"
chown root:root "$SSH_INIT"
chmod 755 "$SSH_INIT"
ln -sfn ../init.d/c300x-ssh "$SSH_LINK"

# Keep the USB library path but suppress reduced operations and SIP deletion.
sed -i '/ls -A \$USER_LIBDIR/ s/^[[:space:]]*if .*$/\tif false; then/' "$APPS"
grep -Eq '^[[:space:]]*if false; then$' "$APPS"

# Proven SmartToolHLS automatic-update controls from the minimal mod.
sed -i 's/^WebDispatcher=.*/WebDispatcher=/' "$UPDATER"
sed -i 's/^autoInstall=.*/autoInstall=0/' "$UPDATER"
grep -q '^WebDispatcher=$' "$UPDATER"
grep -q '^autoInstall=0$' "$UPDATER"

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
printf 'Update download/install policy: WebDispatcher blank, autoInstall=0.\n'
printf 'Reduced-operations branch disabled; rootfs remounted read-only.\n'
