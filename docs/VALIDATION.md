# Validation evidence

## C3X2

### Physical 1.1.2

- The USB-backed constructor executed in 15 BTicino processes with
  `uid=0 euid=0 gid=0 egid=0`.
- The device completed its boot normally.
- The alternate OpenSSH configuration reached
  `Server listening on 0.0.0.0 port 22`.
- WiFi firewall exceptions were confirmed on hardware.
- Public-key authentication produced a `root@pit` shell.
- The update helper installed `auto_install=0` and `auto_download=0`; both values
  survived a deliberate reboot with `fw_manager` running normally.
- With both values still zero, the device later downloaded the complete
  220,584,483-byte 1.2.1 OTA package. This disproved download blocking by the
  policy flags for that flow; no installation occurred during the download.
- The fail-closed installer guard returned 126 on direct invocation with the
  package staged, preserved the original hash, and survived a clean reboot.
- A fresh UI **Install now** request was recorded by a temporary diagnostic
  invocation marker, returned to the update menu, and entered `DownloadStatus=3`
  without running the preserved installer, changing the package, or rebooting.
  The diagnostic marker is not part of the released wrapper.
- Offline fake-root tests cover guard installation, blocked execution,
  idempotence, exact restoration, non-executable preserved copies, and tamper
  rejection.

### Physical 1.2.1

- The official OTA 1.2.1 package completed its normal and recovery update stages
  and rebooted successfully into 1.2.1.
- The existing payload was byte-compared with the release before re-enabling it.
- The constructor reported zero errors through SSH launch and diagnostic capture.
- Public-key SSH returned `uid=0(root) gid=0(root) groups=0(root)`; the device
  version XML independently reported `1.2.1`.
- The firmware update had removed the old guard and omitted the zero policy keys,
  as expected for a rootfs replacement. The guard was reinstalled before WAN
  access was restored.
- The distinct 1.2.1 updater was preserved as a non-executable original with
  SHA-256 `20663b7e440cfaf563db16bd4a494cc1bab4db6412679fec4b9af0a47f901f48`.
  Direct guarded execution returned 126, and `/` was restored read-only.
- The persistent network helper patched both stock firewall scripts, retained
  IPv4/IPv6 WiFi SSH exceptions, removed active anti-tamper drops, and restored
  `/` read-only.
- Executing both patched scripts simulated firewall reinitialization without
  losing SSH or network access. A subsequent full reboot retained root SSH,
  gateway/DNS, guard, and normal firewall behavior without manual cleanup.
- A fresh-path hardware test then restored the stock 1.2.1 updater, firewall,
  and policy files before installing the revised payload. On one boot, the
  constructor automatically recorded `update guard setup error=0` and
  `normal network setup error=0`; root, networking, guard, and read-only rootfs
  all passed without manual helper execution.
- The earlier isolated tests also demonstrated the failure mechanism: blocked
  gateway/DNS caused repeated Netatmo restarts and supervisor
  `REBOOT (bt_netatmo.sh)` events. No new such event appeared after the fix.

### Emulation

- AArch64 QEMU tests used firmware glibc and actual library dependency chains.
- The real 1.1.5 `bt_daemon` loaded the earlier `libcrypto` shim and ran its
  constructor.
- The revised constructor also ran under the real firmware daemon in QEMU. Its
  test-only console variant showed SSH setup and diagnostics succeeding; when
  the deliberately minimal VM lacked `/bin/sh`, guard setup failed and normal
  networking remained disabled as designed.
- The release constructor compiled cleanly with `-Wall -Wextra -Werror`.
- The firmware `sshd -t` accepted the alternate configuration.

### Static versions

The vulnerable startup script and writable USB configuration are present in
1.0.8, 1.1.5, and 1.2.1. Physical execution confirms 1.1.2 and 1.2.1. Versions
1.0.8 and 1.1.5 remain untested on hardware; the revised helper path is claimed
only for the two physical releases.

## C300X 3.0.6

### Emulation

The real 3.0.6 `bt_daemon` and its 29-library dependency closure were run under
ARM QEMU. The ARMhf constructor executed successfully, including the access-stage
launch test.

### Physical fresh-stock result

- Eleven processes recorded `uid=0 euid=0`.
- The v3 state checks returned `stack_restore=0 flexisip_state=0`.
- The access installer returned `root_access=0`.
- Public-key root SSH returned `uid=0(root) gid=0(root) groups=0(root)`.
- `/` was read-only after installation.
- `WebDispatcher=` and `autoInstall=0` were confirmed.
- The independent Dropbear pidfile and `S99c300x-ssh` link were confirmed.
- The final launcher uses `-s -g`; passwords and root-password login are disabled
  without blocking public-key root access.

### Persistence after constructor removal

The USB `lib/` directory was renamed to disable the constructor, the volume was
cleanly ejected, and the device was rebooted through root SSH. On the next boot:

- Root SSH returned normally.
- Dropbear was running through the persistent rc5 link.
- The root account remained UID 0.
- `WebDispatcher=` and `autoInstall=0` remained set.

The normal USB-only rooting path therefore does not require the constructor
after installation, and no eMMC/SDP rewrite is needed.

## C300X 2.0.2

### Downgrade path

The 3.0.6 vendor updater refuses downgrade to 2.0.2:

```text
<dedrifu> Object model compatibility OK
<dedrifu> Version KO: current is 3.0.6, provided is 2.0.2
```

1.7.19 is also blocked on rev4 hardware because its bundle has no
`zia_rev4.dtb`. The 2.0.2 installation therefore used the raw SDP/`ums` eMMC
write path: stock 2.0.2 boot (p2/p5), recovery (p3), and rootfs (p6) images were
written and read-back verified.

### Payload

The 2.0.2 payload uses the add-needed design required by the OpenSSL 1.0.2 ABI:
the stock `libcrypto.so.1.0.2` is preserved with `patchelf --add-needed
libcrreal.so`, and `libcrreal.so` is the constructor library. An empty-version
shim fails on 2.0.2 because `libssl` has immediate versioned relocations.

### Physical result

- Constructor executed: `uid=0 euid=0 stack_restore=0 flexisip_state=0
  root_access=0` in 11 processes.
- Payload hashes on the device match the built package.
- Public-key Dropbear running with an independent pidfile and persistent host
  keys on p7.
- Root SSH returns `uid=0(root) gid=0(root) groups=0(root)`.
- Rootfs read-only; `WebDispatcher=` and `autoInstall=0` set.
- SSH persists after the USB constructor is disabled and the device is
  rebooted.

### Client-side note

The 2.0.2 Dropbear is 2017.75 and requires the legacy `ssh-rsa` signature
algorithm from modern OpenSSH clients:

```sh
ssh -o PubkeyAcceptedAlgorithms=+ssh-rsa \
  -i ~/.ssh/c300x_rsa -o IdentitiesOnly=yes root@DEVICE_IP
```

### FAT-corruption lesson

An initial install failed because the USB-key FAT volume was not cleanly
unmounted, corrupting the payload (`ld-linux` reported the shim as
"statically linked"). After `fsck.vfat` and a clean reinstall with a proper
`diskutil eject`, the payload ran correctly. Always eject the USB-key volume
cleanly before rebooting.
