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

### Clean automatic-update disable

After obtaining root, copy and run the included `disable-updates.sh` **on the
C3X2**, for example:

```sh
scp -i ~/.ssh/id_ed25519 disable-updates.sh root@DEVICE_IP:/var/tmp/
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/disable-updates.sh'
```

It edits `/home/bticino/cfg/fw_manager` to add/update:

```ini
[firwareUpdate]
auto_install=0
auto_download=0
```

These integer keys are present in the 1.1.5 and 1.2.1 `fw_manager` code and
default to 1 when omitted. They disable the normal automatic download and
install stages without killing the supervised manager. The script preserves the
original under `extra/root-access`, syncs, restores the rootfs read-only, and
does not reboot automatically. Reboot while still isolated from WAN to apply
the startup policy.

On the physical 1.1.2 unit, both zero values survived a deliberate reboot, the
supervised `fw_manager` was running, and root SSH returned normally.

This optional hardening step modifies that one rootfs configuration file; the
base rooting installer itself does not write the rootfs. Inspect any staged
`extra/FW/UPGRADE.fwz` separately—the automatic flags do not roll back an
already-running or explicit manual installation.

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
