# C3X2 local root — single-stage release

Physical, public-key-only root access for the **BTicino Classe 300X v2 / C3X2
(344743), Rockchip PX30, aarch64**. One installation and one reboot start a root
SSH server. No firmware-update bypass, bootloader modification, UART wiring, or
rootfs write is required.

Use this only on your own device. The package intentionally makes the device
accessible over SSH; use a trusted, preferably isolated, network.

## Compatibility

| Firmware | Status |
| --- | --- |
| **1.1.2** | **Confirmed on physical hardware** — root SSH obtained |
| **1.0.8** | Vulnerable by direct firmware analysis; not physically tested |
| **1.1.5** | Vulnerable by direct firmware analysis; real `bt_daemon` passed QEMU loading tests; not physically tested |
| **1.2.1** | Vulnerable by direct firmware analysis; not physically tested |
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
```

At boot, BTicino's root `bt_daemon-apps.sh` exports that directory through
`LD_LIBRARY_PATH`. The `libcrypto` constructor runs once per boot, copies the SSH
configuration and key to `extra/root-access`, inserts narrow WiFi SSH firewall
exceptions, and launches OpenSSH with public-key-only authentication.

The root filesystem and signed boot chain are not modified. The writable
`extra/root-access` directory is created on the device. The SSH daemon uses the
existing rootfs host key read-only.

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
sshd diagnostics captured; stage2 complete: ... error=0 (ok)
```

## Update safety

Use an isolated WiFi network or VLAN with no usable WAN connection for the first
boot. Domain/DNS blocking alone is not a reliable update safeguard.

The stock firewall has an anti-tamper branch that restricts WiFi when `lib/` is
non-empty. This package adds only the rules needed for an SSH conversation:

```sh
iptables -I INPUT 1 -i wlan0 -p tcp --dport 22 -j ACCEPT
iptables -I OUTPUT 1 -o wlan0 -p tcp --sport 22 -j ACCEPT
```

These rules are not a general update-management feature. After obtaining the
shell, back up the eMMC and configure a deliberate update policy before giving
the device Internet access.

### Policy flags and installer guard

After obtaining root, copy both helpers and run `disable-updates.sh` **on the
C3X2**:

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
Handle the constructor's anti-tamper firewall separately before an online update.

The base rooting installer itself does not write the rootfs; these optional
update-control helpers modify the updater configuration and installer path.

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

From the root shell, stop the alternate daemon and remove its on-device config:

```sh
kill "$(cat /var/run/sshd-c3x2.pid)"
rm -rf /home/bticino/cfg/extra/root-access
```

Then restore the USB-key backup, or remove only these four installed files from
`lib/` on the host:

```text
libcrypto.so.3
libcrreal.so
sshd_config
authorized_keys
```

Remove any old proof/status files you no longer need, eject, and reboot. Do not
remove your only working access method before testing a replacement.

The update-disable policy is independent of the root payload. Removing the
payload does not restore automatic updates. To re-enable them, restore the
preserved `fw_manager.before-disable-updates` file and reboot while connected to
the intended update network.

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
