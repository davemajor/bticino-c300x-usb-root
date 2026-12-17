# C300X USB root

Local-root toolkits for the BTicino Classe 300X, Classe 300X v2, and Classe 300EOS.

The repository name uses **C300X** for the previous-generation i.MX6 device.
The newer PX30 device is called **C3X2**, matching its vendor firmware prefix
(`C3X2_1_2_1.fwz`). "C3CX2" is not used.

## Supported targets

| Toolkit | Device | Firmware | Validation |
| --- | --- | --- | --- |
| `c300x/` | Classe 300X, 344642, i.MX6 Solo, ARMhf | 3.0.6 | Physical root SSH, update blocking, and persistence after constructor removal confirmed |
| `c300x-2.0.2/` | Classe 300X, 344642, i.MX6 Solo, ARMhf | 2.0.2 | Physical root SSH, update blocking, and persistence confirmed; requires raw eMMC write because the 3.0.6 updater blocks downgrade |
| `c3x2/` | Classe 300X v2, 344743, Rockchip PX30, AArch64 | 1.1.2, 1.2.1 | Physical root constructor and public-key OpenSSH confirmed; installer guard tested |
| `c3x2/` | Same | 1.0.8, 1.1.5 | Vulnerable by direct firmware analysis; not physically tested |
| `mx/` | Classe 300EOS / MX, AArch64 | 4.0.18 | Root constructor, public-key Dropbear over WLAN, read-only rootfs, and persistence with constructor disabled physically confirmed using the earlier build |
| C300X 1.7.19 | Previous generation | 1.7.19 | **Blocked on rev4 hardware**; the 1.7.19 bundle has no `zia_rev4.dtb` |

The current public C3X2 firmware is 1.2.1 as of 2026-11-27. A device-specific
OTA manifest is not public, so staged rollouts remain possible.

See `docs/COMPATIBILITY.md` for the full matrix and `docs/VALIDATION.md` for the
physical and emulation evidence.

## Quick start

Use only on your own device. Keep it off the Internet while installing or
testing, and back up its storage first.

### C300X 3.0.6

With the normal unit's `C300X` volume mounted:

```sh
./c300x/install.sh /Volumes/C300X ~/.ssh/id_ed25519.pub
```

Eject and perform an orderly shutdown through the normal UI. Do not power-cut
immediately after copying. On the next boot, the constructor installs
public-key-only Dropbear access, disables automatic updates, suppresses the
reduced-operations branch, and restores the rootfs read-only.

Connect using the matching private key:

```sh
ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes root@DEVICE_IP
```

After confirming the persistent rc5 startup link, the USB constructor can be
disabled without losing SSH. Full instructions: `c300x/README.md`.

### C300X 2.0.2

The 3.0.6 vendor updater refuses downgrade to 2.0.2, so 2.0.2 must be written
directly to eMMC partitions p2/p3/p5/p6 via the SDP/`ums` path (see
`c300x-2.0.2/README.md`). Once 2.0.2 is running, install the payload with the
normal unit's `C300X` volume mounted:

```sh
./c300x-2.0.2/install.sh /Volumes/C300X ~/.ssh/c300x_rsa.pub
```

Eject and perform an orderly shutdown. On the next boot the constructor installs
public-key-only Dropbear, disables automatic updates, suppresses the
reduced-operations branch, and restores the rootfs read-only.

The 2.0.2 Dropbear is 2017.75 and requires the legacy `ssh-rsa` signature
algorithm from modern OpenSSH clients:

```sh
ssh -o PubkeyAcceptedAlgorithms=+ssh-rsa \
  -i ~/.ssh/c300x_rsa -o IdentitiesOnly=yes root@DEVICE_IP
```

Full instructions: `c300x-2.0.2/README.md`.

### C3X2

With the C3X2's `C300X2` volume mounted:

```sh
./c3x2/install.sh /Volumes/C300X2 ~/.ssh/id_ed25519.pub
```

Eject and reboot. The constructor starts public-key-only OpenSSH, installs the
firmware-update guard, and disables the stock anti-tamper branch while retaining
the normal IPv4/IPv6 firewall. WiFi and RNDIS SSH are supported; RNDIS uses
`192.168.129.1`. This prevents the network/Netatmo reboot loop seen with the old
SSH-only firewall exception.

The current installer applies update blocking automatically. To reapply it after
a later firmware update or on an older rooted installation:

```sh
scp -i ~/.ssh/id_ed25519 c3x2/disable-updates.sh c3x2/allow-update.sh \
  root@DEVICE_IP:/var/tmp/
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/disable-updates.sh'
```

The guard blocks installation immediately; notifications and downloads may still
occur. For an intentional update, `allow-update.sh` verifies and restores the
original installer. Older rooted installs can apply `enable-normal-network.sh`
separately. Full instructions: `c3x2/README.md`.

### Classe 300EOS / MX

Physically tested on **4.0.18**, using an OpenSSL 1.1.1k donor library from
**MX 3.4.13**. With the normal unit's `C300EOS` volume mounted:

```sh
./mx/install.sh /Volumes/C300EOS ~/.ssh/id_ed25519.pub
```

The installer has been tested on a simulated volume; physical installation used
manual file copying. Cleanly eject and reboot through the device UI. The helper
installs persistent public-key-only Dropbear access and disables reduced
operations, without changing update controls or firewall rules.

On Windows, if only RNDIS appears, check that the parent device uses the
**USB Composite Device** driver. Full instructions and the distinction between
the physically tested and renamed/rebuilt artifacts: [mx/README.md](mx/README.md).

## Update controls

- **C300X (2.0.2 and 3.0.6):** the constructor installs `WebDispatcher=` and
  `autoInstall=0` in `/home/bticino/cfg/SmartToolHLS`.
- **C3X2:** `c3x2/disable-updates.sh` sets `auto_download=0` and
  `auto_install=0`, then guards `/home/bticino/bin/dedrifupdater`. The flags are
  not a download guarantee: a physical 1.1.2 unit downloaded 1.2.1 with both set
  to zero. The guard is the installation enforcement mechanism and is installed
  automatically by the current constructor before normal networking is enabled.
- **MX:** update controls are unchanged; this toolkit does not block updates.

The two generations have different implementations and are not interchangeable.
See `docs/UPDATE_CONTROL.md`.

## Repository layout

```text
c300x/                 C300X 3.0.6 installer, payload, access stage, and source
c300x-2.0.2/           C300X 2.0.2 installer, payload, access stage, and source
c3x2/                  C3X2 installer, payload, update guard helpers, and source
mx/                    Classe 300EOS installer, payload, Dropbear access, and source
docs/                  Compatibility, validation, update controls, and recovery
licenses/              Shared OpenSSL license materials
tools/test.sh          Offline installer and syntax tests
tools/package.sh       Creates per-device ZIP archives under dist/
```

No private keys, firmware packages, device backups, or raw hardware logs are
included. OpenSSL companion libraries are included with their license notices.

## Test and package

Installation requires no compiler. Offline tests require a POSIX shell, Python 3,
and `ssh-keygen`:

```sh
make test
```

The test creates a temporary key pair, installs the C300X/C3X2 toolkits into simulated
USB volume, verifies all copied files, checks shell/Python syntax, exercises the
C3X2 update guard and persistent-network paths, and removes its temporary files.

To create distribution ZIPs:

```sh
make package
```

This runs the tests and writes device-specific archives and SHA-256 checksums
under `dist/`.

The shared test/package scripts do not yet include MX.

## Security

These toolkits intentionally create persistent root access. Use public keys,
protect the corresponding private key, and do not expose the device to an
untrusted network. Read `SECURITY.md` before installation.

The firmware's normal update path may overwrite modifications. Keep the device
offline until the appropriate update controls are installed. On C3X2, verify
that the installer guard is active rather than relying on policy flags alone.
MX does not install update blocking.

## License and affiliation

The project source is under the MIT license in `LICENSE`. Included
OpenSSL-derived libraries retain the notices in `licenses/`.

This is independent research and is not affiliated with or endorsed by BTicino,
Legrand, NXP, Rockchip, or Home Assistant.

## Credits

The `mx/` Classe 300EOS toolkit was contributed by
[r0bb10](https://github.com/r0bb10), including the physical validation on
firmware 4.0.18 that confirms it works.

## Support this work

If this has been valuable for you, you can say thanks here:

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/B0B6DU4A3)
