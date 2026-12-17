# C3X2 local root — single-stage release

Physical, public-key-only root access for the **BTicino Classe 300X v2 / C3X2
(344743), Rockchip PX30, aarch64**. One installation and one reboot start a root
SSH server, install a fail-closed firmware-update guard, and preserve normal
networking. No firmware-update bypass, bootloader modification, or UART wiring is
required. Device-side setup writes only the updater and firewall configuration,
then restores the rootfs read-only.

Use this only on your own device. The package intentionally makes the device
accessible over SSH; use a trusted, preferably isolated, network.

## Compatibility

| Firmware | Status |
| --- | --- |
| **1.1.2** | **Confirmed on physical hardware** — root SSH obtained |
| **1.0.8** | Vulnerable by direct firmware analysis; not physically tested |
| **1.1.5** | Vulnerable by direct firmware analysis; real `bt_daemon` passed QEMU loading tests; not physically tested |
| **1.2.1** | **Confirmed on physical hardware** — official OTA update, root SSH, update guard, and normal networking after fresh-path reboot |
| Other versions | Unknown; compare the files listed in `TECHNICAL.md` first |

This package is **not** a drop-in payload for the older i.MX6 C300X firmware;
that generation is armhf and needs a separate build even if its script-level
condition is present.

**Current public firmware:** 1.2.1 as of 2026-11-27, based on BTicino's 344743
product page and Legrand's firmware catalog. No newer public package was found.
A device-specific OTA manifest is not public, so an individual cloud rollout can
only be proven by observing that device's update response.

## What you need

- A C3X2 with its normal USB-C mass-storage/RNDIS gadget available.
- A USB data cable and a Mac or Linux host.
- An SSH client and an SSH key pair.
- For WiFi access: the device and computer on the same reachable network.
- For the safest first boot: no Internet route for the device.

The installer creates a backup before replacing anything. A private key is never
included in or copied by this package.

## Install

1. Boot the C3X2 normally and connect USB-C until the `C300X2` volume appears.
2. Run:

   ```sh
   chmod +x install.sh
   ./install.sh /Volumes/C300X2 ~/.ssh/id_ed25519.pub
   ```

   On Linux the volume path will differ. The second argument can be any valid
   public-key file, including an `authorized_keys` file with multiple keys.

   The installer prints the backup location. To choose it explicitly:

   ```sh
   BACKUP_DIR=/path/to/new-backup-directory \
     ./install.sh /Volumes/C300X2 /path/to/key.pub
   ```

   The installed sshd's `LogLevel` defaults to `ERROR`. `DEBUG1` generated over
   1 MB of logs in RAM in under 10 hours on one physical unit, so it isn't the
   default; use it only while actively debugging a connection issue, and
   `QUIET` to suppress logging entirely:

   ```sh
   SSH_LOG_LEVEL=DEBUG1 ./install.sh /Volumes/C300X2 /path/to/key.pub
   ```

3. Cleanly eject the volume and reboot the C3X2.
4. Wait for normal userspace startup and connect:

   ```sh
   # Replace with the C3X2's actual WiFi DHCP address:
   ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes root@DEVICE_IP

   # Direct RNDIS path:
   ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes root@192.168.129.1
   ```

Expected identity:

```text
uid=0(root) gid=0(root)
```

## What the installer changes

It creates `lib/` on the USB-key FAT image and installs:

```text
libcrypto.so.3
libcrreal.so
sshd_config
authorized_keys
disable-updates.sh
allow-update.sh
enable-normal-network.sh
```

At boot, BTicino's root `bt_daemon-apps.sh` exports that directory through
`LD_LIBRARY_PATH`. The `libcrypto` constructor runs once per boot, copies the SSH
configuration, key, and setup helpers to `extra/root-access`, inserts narrow WiFi
SSH firewall exceptions, and launches OpenSSH with public-key-only
authentication.

It then installs the update guard. Only after that succeeds does it disable the
stock USB-lib anti-tamper branch in both firewall scripts, retain WiFi SSH rules,
and restore normal networking. This prevents the stock network/Netatmo reboot
loop. The signed boot chain is not modified. The rootfs is synced and restored
read-only after setup; the SSH daemon uses its existing rootfs host key.

Keep these USB-key files installed if you want SSH to return after a reboot.
There is no separate proof stage in this release.

## Boot verification

On the next exported volume, inspect:

- `C3X2_STAGE2.txt` — constructor, firewall, and launch status.
- `C3X2_SSHD_PID.txt` — early daemon PID.
- `C3X2_SSHD_LOG.txt` — early daemon log; a good log includes
  `Server listening on 0.0.0.0 port 22.`

Successful status lines include:

```text
stage2 files installed: ... error=0 (ok)
wlan SSH input firewall rule: ... error=0 (ok)
wlan SSH output firewall rule: ... error=0 (ok)
update guard setup: ... error=0 (ok)
normal network setup: ... error=0 (ok)
sshd diagnostics captured; stage2 complete: ... error=0 (ok)
```

## Update safety and normal networking

An isolated first-boot network remains a useful independent safeguard, but
`auto_download=0` alone is not reliable. The constructor installs the installer
guard before enabling general WiFi traffic. If guard setup fails, the normal
network helper is not run and WiFi remains restricted to SSH.

The stock firewall otherwise exits early when `lib/` is non-empty, dropping
normal WiFi traffic. On an unpatched unit this repeatedly restarted ConnMan and
`bt_netatmo`, eventually causing supervisor reboots. The included network helper
changes only that condition to `if false` in the IPv4 and IPv6 scripts and adds
persistent public-key SSH exceptions. The normal firewall bodies are preserved.
Originals are hash-verified and saved under `extra/root-access/network-fix`.

Verify after boot:

```sh
grep C3X2_NORMAL_NETWORK_V1 /etc/network/if-pre-up.d/iptables
grep C3X2_NORMAL_NETWORK_V1 /etc/network/if-pre-up.d/iptables6
grep C3X2_UPDATE_GUARD_V1 /home/bticino/bin/dedrifupdater
mount | grep ' on / '
```

To apply the network fix to an already rooted device with the old payload:

```sh
scp -i ~/.ssh/id_ed25519 enable-normal-network.sh root@DEVICE_IP:/var/tmp/
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/enable-normal-network.sh'
```

### Policy flags and installer guard

The current constructor runs this automatically. To reapply it after a firmware
update or when upgrading an older rooted installation, copy both helpers and run
`disable-updates.sh` **on the C3X2**:

```sh
scp -i ~/.ssh/id_ed25519 disable-updates.sh allow-update.sh \
  root@DEVICE_IP:/var/tmp/
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/disable-updates.sh'
```

The helper sets these integer keys in `/home/bticino/cfg/fw_manager`:

```ini
[firwareUpdate]
auto_install=0
auto_download=0
```

The section name is deliberately misspelled by the vendor. Both values survived
a reboot on the physical 1.1.2 unit. **They are policy settings, not a download
guarantee.** That unit later received an update notification and downloaded the
complete 1.2.1 package while both values remained zero. No installation occurred
during that observation.

For enforcement, the helper also guards the normal installer entry point:

```text
/home/bticino/bin/dedrifupdater
```

It preserves the real binary as non-executable `dedrifupdater.original`, saves
another non-executable copy and its SHA-256 under
`extra/root-access/update-guard`, and installs a fail-closed wrapper. The wrapper
prints a refusal and returns 126 without writing files, parsing a package,
launching the original, or rebooting. The guard is active immediately;
no service restart is required. The helper syncs and restores `/` read-only.

This blocks the normal `fw_manager` cloud/UI/scheduled installation path, but not
a root user deliberately running a preserved original or a separate recovery
procedure. Downloads, notifications, and staged packages can still exist.

Verify the guard before relying on it:

```sh
grep C3X2_UPDATE_GUARD_V1 /home/bticino/bin/dedrifupdater
sha256sum /home/bticino/bin/dedrifupdater.original
mount | grep ' on / '
```

For an **intentional** update, run:

```sh
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/allow-update.sh'
```

This restores the original only after its hash and backup match, then turns the
guard **off**. It does not change the policy flags, disable the constructor, or
reboot. Do not run it until you intend to allow the next normal update request.
The current payload already handles the anti-tamper firewall; an older rooted
installation should run `enable-normal-network.sh` first.

The host installer writes only the USB-key volume. Device-side setup modifies
the updater configuration, installer path, and two firewall scripts, then
restores `/` read-only. Per-version configuration and binary backups are retained
under `extra/root-access`.

## Troubleshooting

### No USB volume

Use a known data cable and boot normally. Check the host's USB device list. Keep
UART logs if you have a console attached; UART is not required by this package.

### WiFi SSH times out

Confirm the address belongs to the C3X2 rather than your own computer. Check the
firewall status lines above. Use direct RNDIS at `192.168.129.1` as a control.
The stock firewall permits SSH on RNDIS without the WiFi exceptions.

### `Permission denied (publickey)`

Verify that `lib/authorized_keys` contains the intended public key. The included
alternate SSH configuration deliberately uses `StrictModes no`, because BTicino
changes ownership of the `extra` hierarchy to `bticino:bticino` during startup.
PAM, passwords, and keyboard-interactive authentication are disabled.

### Daemon status is missing

Preserve `C3X2_STAGE2.txt` and any UART output. A successful launch requires the
absolute OpenSSH `argv[0]`; the included constructor already handles this. The
daemon is exec'd with `LD_LIBRARY_PATH=/usr/lib:/lib`, avoiding FAT-backed
library mappings when USB gadget export unmounts the volume.

## Removal

The update guard and network fix intentionally survive removal of the USB
constructor. Do not delete `extra/root-access` while you still need its backups.

For full stock restoration:

1. Restore the preserved updater with `allow-update.sh`, understanding that this
   turns the installation guard **off**.
2. Remount `/` writable and restore the correct current-firmware originals of
   `fw_manager`, `iptables`, and `iptables6` from the hash-named backups under
   `extra/root-access`. Verify their hashes against your saved copies, restore
   modes/ownership, sync, and return `/` to read-only. Do not substitute an older
   firmware's backup.
3. Stop the alternate SSH daemon and remove the constructor files from `lib/`:

   ```text
   libcrypto.so.3
   libcrreal.so
   sshd_config
   authorized_keys
   disable-updates.sh
   allow-update.sh
   enable-normal-network.sh
   ```

4. Cleanly eject and reboot. Only remove `extra/root-access` after every intended
   restoration has been verified and you no longer need those backups.

Do not remove your only working access method before testing a replacement. If
you want updates to remain blocked, leave the installer guard and its backups in
place even if you disable the root constructor.

## Source and verification

`source/` contains the complete constructor and reproducible builder.
`payload/BUILD-SHA256.txt` identifies the OpenSSL donor and binary outputs.
`SHA256SUMS.txt` covers the release files. The included builder requires Zig
only when rebuilding; installation does not require a compiler.

The renamed `libcrreal.so` is the original cross-release `libcrypto.so.3` with
only its ELF `DT_SONAME` changed. This preserves the full implementation and
versioned symbols. The constructor adds the original `OPENSSL_3.0.0`, `3.0.3`,
`3.0.8`, and `3.0.9` version nodes.

OpenSSL license materials are included under `licenses/`. No warranty is
provided; keep a recovery path and use only on hardware you own.

## Support this work

If this has been valuable for you, you can say thanks here:

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/B0B6DU4A3)
