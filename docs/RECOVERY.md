# Recovery and failure handling

## Backups

Before modifying a device, preserve:

- A full eMMC image where practical.
- The writable configuration partition (`extra`).
- Provisioned Flexisip users and routing files.
- The original updater configuration and startup scripts.
- The USB-key FAT image before replacing payload files.

The FAT backup alone does not include the complete device configuration.

## Storage write consistency

The previous-generation `g_multi` path lost unflushed writes during an immediate
power-on reset, producing an `invalid ELF header` error. Use an orderly UI
shutdown or a known root shell with `sync` followed by `/sbin/reboot`.

For an already rooted C300X, a device-side FAT remount and hash check can be used:

```sh
cd /
umount /home/bticino/cfg/extra/usbkey_dir
mount -o sync /dev/loop2 /home/bticino/cfg/extra/usbkey_dir
sha256sum /home/bticino/cfg/extra/usbkey_dir/lib/libcrypto.so.3
sha256sum /home/bticino/cfg/extra/usbkey_dir/lib/libcrreal.so
```

Compare against the values in `c300x/README.md` before rebooting. An invalid ELF
header is a storage-integrity error, not evidence of an unsupported CPU.

## Reduced-operations state

A non-empty C300X USB `lib/` triggers a stock branch that can select a reduced
stack and delete Flexisip user state. The final constructor restores the normal
stack, creates missing state files as empty unprovisioned files, and disables the
branch for later boots.

A supervisor message such as `REBOOT (bt_answering_machine)` after a missing
`users.db.txt` indicates damaged provisioned state. Restore a known-good p7 backup
if the user state matters. Fresh-stock validation does not establish preservation
of provisioned credentials.

## SSH authorization

C300X uses Dropbear. The correct options are:

```text
-s  Disable password logins
-g  Disable root-password login while preserving public-key root access
```

Do not use `-w`; it disallows root login entirely.

C3X2's alternate OpenSSH instance deliberately uses `StrictModes no` because the
vendor changes ownership of the `extra` hierarchy to `bticino:bticino`. The key
file itself remains mode 0600.

## C3X2 network/Netatmo reboot loop

With an older SSH-only C3X2 payload, a non-empty `lib/` activates the stock
anti-tamper firewall. Persistent logs may show gateway-ping failures followed by
`REBOOT (bt_netatmo.sh)`. This is a software supervision reboot, not proof of a
hardware watchdog fault.

Apply the current `enable-normal-network.sh` from a root shell, or install the
current constructor payload. It installs the update guard first, disables only
the anti-tamper branch, and preserves normal IPv4/IPv6 firewall and SSH rules.
Verify `C3X2_NORMAL_NETWORK_V1` and `C3X2_LOCAL_ROOT_SSH_V1` after reboot.

## Rootfs and recovery

The supported installations restore the rootfs to read-only after making their
persistent changes. If a device fails to boot, preserve UART output and use the
known-good recovery image and procedure for that exact model. Do not write a p6,
p7, or full-disk image to the wrong partition or host disk.

The reduced recovery rootfs is not equivalent to the normal system for this root
method. Keep a separate recovery route available even though normal rooting does
not require SDP or an eMMC short.
