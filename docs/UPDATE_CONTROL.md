# Update controls

Update notification, package download, and firmware installation are separate
stages. A setting that affects one stage must not be presented as proof that the
others are blocked.

## C300X (2.0.2 and 3.0.6)

Both the 2.0.2 and 3.0.6 USB constructors install the proven `SmartToolHLS`
configuration:

```ini
/home/bticino/cfg/SmartToolHLS
TestMode=0
WebDispatcher=
autoInstall=0
ManageCloudRegistration=0
```

- Blank `WebDispatcher=` disables the normal update-check/download flow.
- `autoInstall=0` independently controls automatic post-download installation.
- `autoInstall=0` alone does not prevent downloading.
- Keep `TestMode=0`; test mode can obtain the dispatcher elsewhere.

The current physical units returned these values after installation and after a
reboot with the constructor disabled.

### Separate local package path

On 2.0.2, `/etc/rcS.d/S96-dedrifu.sh` also checks for:

```text
/home/bticino/cfg/extra/UPGRADE.fwz
```

That is separate from the SmartToolHLS cloud path (`extra/FW/UPGRADE.fwz`).
Inspect a staged local package before rebooting after recovery. The 3.0.6 image
has `S95-dedrifu_env.sh` but no corresponding `S96-dedrifu.sh` apply link.

The 3.0.6 vendor updater refuses downgrade to 2.0.2
(`Version KO: current is 3.0.6, provided is 2.0.2`), so 2.0.2 must be written
directly to eMMC partitions p2/p3/p5/p6 via the SDP/`ums` path.

## C3X2

### Policy flags are not enforcement

The current C3X2 constructor runs `disable-updates.sh` automatically before it
enables normal WiFi networking. The manual commands below are for reapplication
after a later firmware update or when upgrading an older rooted installation.

`c3x2/disable-updates.sh` sets:

```ini
/home/bticino/cfg/fw_manager
[firwareUpdate]
auto_install=0
auto_download=0
```

The section name is deliberately misspelled in the vendor implementation. Both
keys are integers and default to 1 when omitted. Do not use the C300X
SmartToolHLS names on C3X2, and do not place policy in `extra/94/fw_manager`,
which contains runtime state.

On the physical 1.1.2 unit, both zero values survived a deliberate reboot and
`fw_manager` restarted normally. Later, with both values still zero, the unit:

1. Received a notification advertising C3X2 1.2.1.
2. Downloaded a 220,584,483-byte package to `extra/FW/UPGRADE.fwz`.
3. Reported download completion without starting `dedrifupdater`.

The repeated complete download retained SHA-256
`0ee751fe1a0fbe30169d7aa7c05de2a0c0534f33fe638ce745287701413a4c67`.

Therefore **`auto_download=0` is not a reliable download block for this OTA
flow**. No equivalent physical negative test has been made for every automatic
or explicit installation request, so `auto_install=0` is retained only as
defence in depth.

### Installer guard

The same helper enforces a separate gate at the normal installer entry point:

```text
/home/bticino/bin/dedrifupdater
```

Copy and run both helpers on the rooted device:

```sh
scp -i ~/.ssh/id_ed25519 c3x2/disable-updates.sh c3x2/allow-update.sh \
  root@DEVICE_IP:/var/tmp/
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/disable-updates.sh'
```

The disable helper:

- Preserves the updater configuration under `extra/root-access`, including a
  hash-named backup for each firmware's original configuration.
- Calculates the real installer's SHA-256.
- Preserves it as `/home/bticino/bin/dedrifupdater.original`.
- Saves another version-specific copy under
  `extra/root-access/update-guard/`.
- Byte-compares and hashes both preserved copies.
- Atomically installs a wrapper containing `C3X2_UPDATE_GUARD_V1`.
- Syncs and restores the rootfs read-only.
- Does not kill `fw_manager` or reboot.

The wrapper fails closed. It prints a refusal on stderr and exits 126 without
creating files, starting subprocesses, or executing the preserved original. The
guard is active immediately and survives reboots; it does not depend on the USB
constructor. A temporary diagnostic invocation marker was used during physical
validation and is not part of the released wrapper.

Physical 1.1.2 validation with the 1.2.1 package staged confirmed all of the
following:

- Direct invocation returned 126 and the expected refusal.
- The guard and preserved-original hash survived a clean reboot.
- A fresh UI **Install now** request invoked the wrapper, as recorded by the
  temporary diagnostic PID/PPID marker, then returned to the update menu without
  starting the real installer or rebooting.
- The runtime entered `DownloadStatus=3`, the package remained staged, and `/`
  remained read-only.

This validates the normal UI/`fw_manager` path. It is not a claim about every
possible recovery or root-initiated path.

### Allowing an intentional update

`allow-update.sh` verifies the preserved installer against its recorded SHA-256
and independent backup, atomically restores it, verifies the final hash, and
removes the temporary `.original` copy only after all checks pass. If a final
check fails, it rolls the guard back into place. It does not change policy flags
or reboot.

```sh
ssh -i ~/.ssh/id_ed25519 root@DEVICE_IP 'sh /var/tmp/allow-update.sh'
```

After this command, **the guard is off and the next normal update request can
install firmware**. Run it only when an update is intended. The current
constructor's persistent network fix handles the anti-tamper firewall; an older
rooted installation should apply `enable-normal-network.sh` before an online
update.

### Scope and staged packages

The guard covers the normal `fw_manager` path that invokes
`/home/bticino/bin/dedrifupdater`. It does not stop:

- Update notifications or downloads.
- A root user deliberately running another preserved updater copy.
- A separate recovery environment with its own updater.
- An installer that was already running before the guard was installed.

Inspect `extra/FW/UPGRADE.fwz` and updater processes separately. Removing a
package is housekeeping, not a substitute for the installation gate.

A no-WAN VLAN remains a useful independent safeguard, but it persists only while
the network policy does and does not neutralize an already downloaded package.
The stock constructor-triggered anti-tamper rules are not an update-management
feature and previously caused network supervision reboots. The current package
installs `enable-normal-network.sh` automatically after the guard succeeds. This
disables only the anti-tamper condition, preserves the normal IPv4/IPv6 firewall,
and retains WiFi SSH across reinitializations and reboots.

Do not remove unrelated init services:

- C3X2 `S20fwr_upgrade.sh` updates the auxiliary Cortex-M0, not Linux firmware.
- C3X2 `S95dedrifu_env.sh` only records the kernel command line.
- Killing the supervised `fw_manager` is unnecessary and may cause supervision
  failures.
