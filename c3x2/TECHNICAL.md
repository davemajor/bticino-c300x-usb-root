# Technical notes — C3X2 local-root path

## Platform

- BTicino 344743 / C3X2 / Classe 300X v2.
- Rockchip PX30, Cortex-A35, aarch64.
- Poky/Yocto 4.0.23, sysvinit.
- eMMC `mmcblk2`; rootfs `p9`; writable `extra` `p10`.
- Tested physical firmware: **1.1.2 and 1.2.1**.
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
Physical execution confirms both 1.1.2 and the current 1.2.1 release.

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
2. Copies the supplied SSH configuration, public key, and setup helpers there.
3. Creates `/var/run/sshd` and starts `/usr/sbin/sshd` in a double-forked process.
4. Runs `disable-updates.sh` with a clean stock-library environment.
5. Only if the guard succeeds, runs `enable-normal-network.sh`.
6. Restores the rootfs read-only and writes status/PID/log files to the USB image.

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

## Firewall and update guard

The stock IPv4/IPv6 `if-pre-up.d` scripts exit early when USB `lib/` is non-empty,
adding `wlan0` input/output drops. Repeated gateway failure caused ConnMan and
Netatmo restarts; after repeated short Netatmo runs, its wrapper exited and the
supervisor rebooted the unit.

The constructor first installs a fail-closed wrapper at
`/home/bticino/bin/dedrifupdater`, preserving hash-verified non-executable
originals. It then changes only the exact anti-tamper condition to `if false` in
both firewall scripts. Their normal firewall bodies remain intact.

To preserve WiFi root SSH across firewall reinitialization, both scripts also
receive:

```sh
iptables -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT
iptables -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT
```

The IPv6 helper emits the equivalent `ip6tables` rules. Active anti-tamper drops
are removed, originals are preserved under `extra/root-access/network-fix`, and
`/` returns to read-only. RNDIS remains available at `192.168.129.1/30`.

## Validation history

1. Static analysis of the startup script, gadget configuration, ELF imports,
   PAM, SSH configuration, and firewall.
2. AArch64 QEMU tests with firmware glibc and actual dependency chains.
3. The real 1.1.5 `bt_daemon` loaded the final `libcrypto` constructor.
4. Physical 1.1.2 stage 1 produced 15 root marker lines (`uid=0 euid=0`).
5. Physical stage 2 reached `Server listening on 0.0.0.0 port 22`.
6. WiFi firewall exceptions were confirmed on hardware.
7. Physical SSH returned an interactive `root@pit` shell.
8. The official 1.2.1 OTA package completed its signed update/recovery flow.
9. The existing constructor rooted physical 1.2.1 and accepted the update guard.
10. The network helper survived a full 1.2.1 reboot with root SSH, gateway/DNS,
    no anti-tamper drops, and no new Netatmo restart loop.
11. Starting from restored stock updater/firewall/configuration, the revised
    constructor automatically produced `update guard setup error=0` and
    `normal network setup error=0` on physical 1.2.1.

The UART and hardware proof artifacts are retained in the research workspace;
they are not required by this release.

## Scope and recovery

The method does not defeat or modify secure boot and does not require Maskrom.
It does not rely on the RSA UART challenge or a cracked password. Device setup
changes only the updater configuration/installer and two firewall scripts; it
preserves originals and restores the rootfs read-only.

Removing the USB-key `lib/` files disables the constructor on the next boot.
The alternate SSH configuration under `extra/root-access` is persistent until
removed. Backups are strongly recommended before any later persistent rootfs
changes.
