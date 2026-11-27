# C300X 3.0.6 USB-only root with public-key SSH

This package roots the normal **C300X 3.0.6** firmware through its own writable
USB-key and root `bt_daemon` startup path. It installs public-key-only Dropbear
access and disables automatic firmware updates. No eMMC shorting, SDP recovery,
raw flash write, or bootloader modification is used by the normal installation.

Use it only on your own device. Root SSH is exposed on the device's network; use
a trusted or isolated network and keep a recovery image available.

## Confirmed result

On fresh stock 3.0.6 hardware:

- The ARMhf constructor executed as `uid=0 euid=0`.
- Public-key root SSH worked with the caller's Ed25519 key.
- `/` was remounted read-only after installation.
- `WebDispatcher=` and `autoInstall=0` were confirmed.
- The independent Dropbear pidfile and `S99c300x-ssh` link were confirmed.
- After the USB `lib/` directory was renamed to disable the constructor, a clean
  reboot still returned root SSH. **The constructor is not needed after the
  initial installation.**

The real 3.0.6 `bt_daemon` also loaded the payload under ARM QEMU with its full
dependency chain.

## Compatibility and state warning

Supported target: **normal C300X 3.0.6**, ARM ELF32 hard-float.

Not supported by this package:

- C3X2/PX30, which is AArch64 and has a separate release.
- C300X 2.0.2, which needs a `libcrypto.so.1.0.2` port.
- The reduced recovery rootfs, which lacks the USB-backed loader path.

The stock init script has a reduced-operations branch when `lib/` is non-empty.
It can delete Flexisip user state before the constructor runs. The constructor
restores the normal stack, creates missing state files as empty unprovisioned
files, and disables that branch for later boots.

**Back up p7 before running this on a provisioned unit.** The fresh-stock physical
validation did not test preservation of provisioned Flexisip credentials. The
installer's FAT backup is not a full p7 backup.

## Install

When the normal system exposes its `C300X` volume:

```sh
./install.sh /Volumes/C300X ~/.ssh/id_ed25519.pub
```

The second argument can be any valid public-key or multi-key `authorized_keys`
file. The private key is never included in the package.

The installer:

- Validates the volume and public key.
- Creates a timestamped backup of the USB-key volume.
- Installs the ARMhf shim, renamed original OpenSSL library, access installer,
  Dropbear init script, and public key.
- Removes macOS AppleDouble side files and byte-compares every installed file.

Eject cleanly, then **shut down through the normal UI/power menu**. Do not
power-cut immediately after copying. This old `g_multi` implementation lost
unflushed writes in an early test, causing an invalid ELF header before the
constructor could run.

If you already have root SSH, a clean `/sbin/reboot` after `sync` is another
valid shutdown method.

## First boot and SSH

`C300X_ROOT_PROOF.txt` should contain lines with:

```text
uid=0 euid=0 stack_restore=0 flexisip_state=0 root_access=0
```

Multiple BTicino processes may append markers. `root_access=0` means the access
installer completed and verified a live independent Dropbear pid.

Connect using the matching private key and the device's actual address:

```sh
ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes root@DEVICE_IP
```

Expected:

```text
uid=0(root) gid=0(root) groups=0(root)
```

Password login and root-password login are disabled. Dropbear uses `-s -g`; an
earlier `-w` correctly disabled root login entirely and was removed.

## What the constructor installs

The access stage:

1. Preserves original files under `extra/root-access-originals`.
2. Installs `/home/root/.ssh/authorized_keys` as root-owned mode 0600.
3. Installs `/etc/init.d/c300x-ssh` with an independent pidfile and persistent
   RSA/ECDSA host keys on p7.
4. Creates `/etc/rc5.d/S99c300x-ssh` for persistent startup.
5. Sets `WebDispatcher=` and `autoInstall=0` in
   `/home/bticino/cfg/SmartToolHLS`.
6. Disables the reduced-operations condition in `bt_daemon-apps.sh` while
   retaining the USB library path.
7. Restores `/` to read-only, starts Dropbear, and confirms its live pid.

The rootfs changes are made through the root constructor at runtime. No separate
eMMC flashing step is used.

## Remove the constructor after success

Once SSH and the rc5 link are confirmed, the USB constructor can be disabled:

```sh
mv /Volumes/C300X/lib /Volumes/C300X/lib.constructor-disabled
sync
```

Eject cleanly and perform an orderly `/sbin/reboot` from the root shell. SSH
should return through the installed rc5 link. This exact sequence passed on the
physical unit.

Removing the constructor does **not** remove the installed SSH server or
re-enable automatic updates. That is intentional.

## Full removal

To remove persistent access, restore the originals saved under
`extra/root-access-originals`, remove `/etc/rc5.d/S99c300x-ssh`, stop the
independent Dropbear instance, and remove `/home/root/.ssh/authorized_keys`.
Restore the original updater configuration only if you intentionally want
automatic updates enabled again.

Do not remove your only working access method before a replacement has been
tested.

## Troubleshooting

### `invalid ELF header`

The payload was corrupted or the device used a stale FAT view. Eject and perform
a clean shutdown. If the unit is already rooted, force a device-side remount and
verify both hashes before rebooting:

```sh
cd /
umount /home/bticino/cfg/extra/usbkey_dir
mount -o sync /dev/loop2 /home/bticino/cfg/extra/usbkey_dir
sha256sum /home/bticino/cfg/extra/usbkey_dir/lib/libcrypto.so.3
sha256sum /home/bticino/cfg/extra/usbkey_dir/lib/libcrreal.so
```

### `Permission denied (publickey)`

Verify that the supplied public key matches the private key. The installed
launcher must contain `-s -g`, not `-w`. The physical unit's accepted key has
SHA-256 `2c7a6e521619c03f35735ae0a9b5145bbf57d8cb65b861b7abb78ac29e7b13df`
only for the original test key; your key will differ.

### Reboot loop

Preserve UART output. `REBOOT (bt_answering_machine)` previously followed the
reduced-operations branch deleting `users.db.txt`. V4 restores the stack, creates
missing state files, and disables that branch. Restore provisioned state from a
p7 backup if user credentials matter.

## Payload hashes

Original 3.0.6 `/usr/lib/libcrypto.so.3`:

```text
3ee928aa96c1664f7b2b92ab8727a211501236c2ae9f77df37f1230542deb2fe
```

Generated v4 files:

```text
libcrypto.so.3  22f78b1dee0f27dd4575ffd42d4eb71c1c86cd45db6994f1262367f5542c11ae
libcrreal.so    c753284ecf2029358e78175ab0f57c2b220d2d2a17dd522373897ca99fd6d1b1
```

The companion is the original OpenSSL library with only its ELF `DT_SONAME`
changed. All original implementation and OpenSSL 3.0.0/3.0.3/3.0.8/3.0.9 version
metadata remain available.

## Source and evidence

- `source/proof.c` — complete constructor.
- `source/build.py` — ELF32 builder patching only `DT_SONAME`.
- `access/enable-root.sh` — persistent access/update installation.
- `access/c300x-ssh` — independent public-key Dropbear launcher.
- `C300X_ROOT_PROOF.usb-root-v4.txt` — physical root-constructor markers.
- `SSH_ROOT_CONFIRMED.txt` — live root SSH, update policy, and constructor-removal
  verification.

OpenSSL/Apache-2.0 license material is included under `licenses/`. No warranty is
provided.

## Support this work

If this has been valuable for you, you can say thanks here:

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/B0B6DU4A3)
