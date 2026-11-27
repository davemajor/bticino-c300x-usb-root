# Update controls

## C300X 3.0.6

The USB constructor installs the proven `SmartToolHLS` configuration:

```ini
/home/bticino/cfg/SmartToolHLS
TestMode=0
WebDispatcher=
autoInstall=0
ManageCloudRegistration=0
```

- Blank `WebDispatcher=` disables the normal update-check/download flow.
- `autoInstall=0` independently blocks automatic post-download installation.
- `autoInstall=0` alone does not prevent downloading.
- Keep `TestMode=0`; test mode can obtain the dispatcher elsewhere.

The current physical unit returned these values after installation and after a
reboot with the constructor disabled.

### Separate local package path

On 2.0.2, `/etc/rcS.d/S96-dedrifu.sh` also checks for:

```text
/home/bticino/cfg/extra/UPGRADE.fwz
```

That is separate from the SmartToolHLS cloud path (`extra/FW/UPGRADE.fwz`).
Inspect a staged local package before rebooting after recovery. The C300X 2.0.2
research port is not included in this release.

## C3X2

After obtaining root, run `c3x2/disable-updates.sh` on the device. It sets:

```ini
/home/bticino/cfg/fw_manager
[firwareUpdate]
auto_install=0
auto_download=0
```

The section name is deliberately misspelled in the vendor implementation. Both
keys are integers and default to 1 when omitted.

- `auto_download=0` suppresses the normal download after
  `gateway.fwAvailable`.
- `auto_install=0` prevents automatic installation after a download.
- Do not use the C300X SmartToolHLS settings on C3X2.
- Do not place these policy keys in `extra/94/fw_manager`; that file contains
  runtime state, not policy.

The helper preserves the original configuration, validates both values, syncs,
and restores the rootfs read-only. Reboot while isolated from WAN so the
supervised `fw_manager` reads the policy at startup.

On the physical 1.1.2 unit, both zero values survived a deliberate reboot, the
manager restarted normally, and root SSH returned.

## What the settings do not cover

These controls disable the normal automatic flow. They do not stop every explicit
manual request, remove an already staged package, or roll back an installer that
is already running. Inspect pending state separately.

A no-WAN VLAN is an independent safeguard, but it is not equivalent to disabling
the updater. It stops downloads only while the network policy persists and does
not neutralize an already downloaded package.

Do not remove unrelated init services:

- C3X2 `S20fwr_upgrade.sh` updates the auxiliary Cortex-M0, not the Linux system.
- C3X2 `S95dedrifu_env.sh` only records the kernel command line.
- Killing the supervised manager is unnecessary once the correct policy keys are
  installed.
