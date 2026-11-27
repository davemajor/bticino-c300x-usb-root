# Technical notes — C3X2 local-root path

## Platform

- BTicino 344743 / C3X2 / Classe 300X v2.
- Rockchip PX30, Cortex-A35, aarch64.
- Poky/Yocto 4.0.23, sysvinit.
- eMMC `mmcblk2`; rootfs `p9`; writable `extra` `p10`.
- Tested physical firmware: **1.1.2**.
- Available analyzed images: **1.0.8, 1.1.5, 1.2.1**.

## Vulnerability chain

`/etc/init.d/bt_daemon-apps.sh` defines:

```sh
USBKEY_BASEDIR=/home/bticino/cfg/extra
DIR_USBKEY=${USBKEY_BASEDIR}/usbkey_dir
USER_LIBDIR=${DIR_USBKEY}/lib
```

After `setup_usbkey` mounts the FAT image, its `start()` runs:

```sh
export LD_LIBRARY_PATH=${USER_LIBDIR}:/home/bticino/lib:/home/bticino/libcoso
...
bin/bt_daemon &
```

`/etc/usb_config_multi` exports the same backing image to the host:

```sh
ums_file=/home/bticino/cfg/extra/usbkey
ums_mountpoint=/home/bticino/cfg/extra/usbkey_dir
ums_ro=0
```

Therefore a USB host can provide a library that a root-launched, dynamically
linked BTicino process loads during boot. No update signature, PAM challenge, or
secure-boot decision is involved in this userspace path.

`bt_daemon` directly imports `libcrypto.so.3`. That library is byte-identical in
the 1.0.8, 1.1.5, and 1.2.1 packages:

```text
SHA-256 7c9e2160810f169ed223655d905e7b01dfee593ddae69441884df5cb0b7945b2
```

The same startup script and `ums_ro=0` configuration are present in all three.
Physical 1.1.2 execution confirms that the intermediate version is vulnerable.

## Shim construction

The shim uses the original SONAME `libcrypto.so.3` and has a `DT_NEEDED` entry
for `libcrreal.so`. The companion is the original OpenSSL library with only its
`DT_SONAME` changed to `libcrreal.so`; its implementation and versioned symbols
remain intact.

This avoids incomplete replacement stubs. The constructor uses the original
OpenSSL version nodes so `libssl` and other dependents do not emit missing
version-metadata errors.

## Root SSH setup

The first constructor per boot:

1. Creates `/home/bticino/cfg/extra/root-access`.
2. Copies the supplied SSH configuration and public key there.
3. Creates `/var/run/sshd`.
4. Starts `/usr/sbin/sshd` in a double-forked process.
5. Writes status and early PID/log files to the USB-key image.

The alternate configuration uses:

```text
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
UsePAM no
StrictModes no
AuthorizedKeysFile /home/bticino/cfg/extra/root-access/authorized_keys
```

`StrictModes no` is required in the tested firmware because BTicino changes the
`extra/root-access` ownership to `bticino:bticino` after the copy. The key file
itself remains mode 0600.

OpenSSH is exec'd with absolute `argv[0]` `/usr/sbin/sshd`; a basename causes
`sshd re-exec requires execution with an absolute path`. The child environment
uses `LD_LIBRARY_PATH=/usr/lib:/lib` so the daemon does not retain FAT-backed
library mappings during gadget export.

## Firewall

The stock `/etc/network/if-pre-up.d/iptables` permits TCP 22 only on `usb0`.
It also contains an anti-tamper branch when the USB `lib/` directory is
non-empty:

```sh
iptables -A INPUT -i wlan0 -j DROP
iptables -A OUTPUT -o wlan0 -j DROP
```

The constructor inserts these ahead of existing drops:

```sh
iptables -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT
iptables -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT
```

Only WiFi SSH traffic is exempted. RNDIS uses `192.168.129.1/30` and is permitted
by the stock firewall.

## Validation history

1. Static analysis of the startup script, gadget configuration, ELF imports,
   PAM, SSH configuration, and firewall.
2. AArch64 QEMU tests with firmware glibc and actual dependency chains.
3. The real 1.1.5 `bt_daemon` loaded the final `libcrypto` constructor.
4. Physical 1.1.2 stage 1 produced 15 root marker lines (`uid=0 euid=0`).
5. Physical stage 2 reached `Server listening on 0.0.0.0 port 22`.
6. WiFi firewall exceptions were confirmed on hardware.
7. Physical SSH returned an interactive `root@pit` shell.

The UART and hardware proof artifacts are retained in the research workspace;
they are not required by this release.

## Scope and recovery

The method does not defeat or modify secure boot and does not require Maskrom.
It does not rely on the RSA UART challenge or a cracked password. The stock
rootfs can remain read-only and unchanged.

Removing the USB-key `lib/` files disables the constructor on the next boot.
The alternate SSH configuration under `extra/root-access` is persistent until
removed. Backups are strongly recommended before any later persistent rootfs
changes.
