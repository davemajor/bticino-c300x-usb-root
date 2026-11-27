# Security and safe use

These toolkits are for hardware you own or are authorized to modify. They create
persistent root access and can affect a door-entry security device.

## Network exposure

- Keep the device off the Internet during installation and testing.
- Use a trusted or isolated LAN.
- Use public-key authentication and protect the private key.
- Do not use default passwords or ship a private key with the toolkit.
- Do not restore automatic updates until the intended update policy is verified.

## Device state and recovery

- Back up the eMMC or at least the writable configuration partition first.
- Back up provisioned Flexisip state separately; the FAT-volume backup alone is
  not a complete configuration backup.
- Keep a known-good recovery image and a tested recovery procedure.
- Do not remove the only working root-access method before testing its
  replacement.
- Preserve UART logs when testing abnormal boot behavior.

## Firmware and update risk

Firmware updates can overwrite the rootfs and remove local modifications. The
C300X constructor installs the proven SmartToolHLS update-disable settings. The
current C3X2 constructor sets its policy flags and installs the fail-closed
installer guard before enabling normal networking. Downloads and notifications
can still occur, so verify `C3X2_UPDATE_GUARD_V1` after every firmware update or
reinstallation; do not rely on the flags alone.

The stock update mechanisms and any local staged package are separate. Inspect
an already downloaded `UPGRADE.fwz` before rebooting after a recovery or policy
change.

## Key handling

The repository intentionally contains no private keys, user key examples, device
secrets, or full firmware backups. Generated host keys remain on the device. If
you add diagnostics or release evidence, remove credentials, tokens, certificates,
serials, MAC addresses, and private network details before sharing it.

## Legal and operational responsibility

This software is provided without warranty. The user is responsible for device
access authorization, backups, electrical safety, network isolation, and any
changes made to a door-entry installation.
