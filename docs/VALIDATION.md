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

### Emulation

- AArch64 QEMU tests used firmware glibc and actual library dependency chains.
- The real 1.1.5 `bt_daemon` loaded the final `libcrypto` shim and ran its
  constructor.
- The firmware `sshd -t` accepted the alternate configuration.

### Static versions

The vulnerable startup script and writable USB configuration are present in
1.0.8, 1.1.5, and 1.2.1. Physical 1.1.2 execution confirms the intermediate
version. The other versions have not been physically tested.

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

## C300X 2.0.2 research

A separate ARMhf `libcrypto.so.1.0.2` payload has been built for research. It is
excluded from this release and is not presented as supported or physically
confirmed. A future release needs its own QEMU, physical, access, update-control,
and persistence validation.
