# Classe 300EOS / MX — public-key root SSH

Physically validated on **MX firmware 4.0.18**, AArch64.

The tested shim was built using the original OpenSSL **1.1.1k** library.

The USB-backed library constructor installs public-key-only Dropbear access.
It does not modify the bootloader, update controls, or firewall. It does make
persistent rootfs changes to install SSH startup and disable reduced operations.

Use only on your own device, on a trusted or isolated network. Keep a recovery
route available and protect your private SSH key.

## Confirmed results on MX 4.0.18

- Constructor execution as `uid=0 euid=0`.
- Root SSH over WLAN using the supplied Ed25519 public key.
- Normal application stack restored.
- Reduced-operations branch disabled.
- Root filesystem remounted read-only.
- Independent Dropbear launcher and rc5 startup link installed.
- Root SSH survived multiple reboots.
- Root SSH also survived a reboot with the constructor directory renamed.
  **The constructor is not required after successful installation.**

Other firmware versions and recovery environments have not been validated.
No QEMU validation is claimed.

## Compatibility

The tested library is AArch64 ELF64 with SONAME `libcrypto.so.1.1`.

The inspected MX startup script selects a reduced application stack when USB
`lib/` is nonempty. The constructor restores the normal stack, and the access
helper disables that condition for subsequent boots.

## Installation

On the normal **`C300EOS`** USB volume, place these five files inside `lib/`:

```text
lib/
├── libcrypto.so.1.1
├── libcrreal.so
├── enable-root.sh
├── mx-ssh
└── authorized_keys
```

- Use the two MX build outputs, not the inherited C300X prebuilt payload.
- Copy the scripts from `access/`.
- `authorized_keys` contains your SSH public key, never your private key.
  Ensure the filename has no additional extension.

Cleanly eject the volume, disconnect USB, and reboot through the device UI.
Do not abruptly disconnect power.

### Windows: USB appears only as RNDIS

On the tested Windows system, a vendor RNDIS driver was bound to the entire
composite USB device, preventing its storage interface from appearing.

Changing the parent device's driver to **USB Composite Device** exposed the
`C300EOS` FAT volume.

## Verification and SSH

The current constructor writes
`MX_ROOT_PROOF.txt` on the USB volume. Successful entries include:

```text
uid=0 euid=0 ... stack_restore=0 root_access=0
```

Multiple BTicino processes may append markers. The lock prevents repeated SSH
setup within a boot; `root_access=0` in later processes can also mean setup was
already attempted, so verify the server independently.

Connect using the matching private key and the device's WLAN address:

```sh
ssh -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes root@DEVICE_IP
```

Read-only checks on the device:

```sh
id
/etc/init.d/mx-ssh status
ls -l /etc/rc5.d/S99mx-ssh
ls -l /var/tmp/stack_open.xml
awk '$2 == "/" {print}' /proc/mounts
```

Expected: root identity, a running independent Dropbear instance, the startup
link, the normal stack target `/home/bticino/cfg/stack_open.xml`, and `/` mounted
read-only.

The launcher uses Dropbear's `-s -g` options for public-key-only access. It does
not use `-w`, which would prohibit root login entirely.

## What the access stage installs

1. Preserves originals under
   `/home/bticino/cfg/extra/root-access-originals`.
2. Installs `/home/root/.ssh/authorized_keys` as root-owned mode `0600`,
   with `.ssh` mode `0700`.
3. Installs `/etc/init.d/mx-ssh`, using `/var/run/mx-ssh.pid` and persistent
   RSA/ECDSA host keys under `/home/bticino/cfg/extra/dropbear`.
4. Creates `/etc/rc5.d/S99mx-ssh` for persistent startup.
5. Disables the reduced-operations condition in
   `/etc/init.d/bt_daemon-apps.sh`, retaining USB library loading.
6. Restores `/` read-only, starts Dropbear, and checks its live pid.

The launcher also starts a watchdog to restart its independent Dropbear
instance if it exits. No update-control or firewall changes are made.

## Troubleshooting

### `Permission denied (publickey)`

Check that `authorized_keys` contains the public key matching the private key
used by your client, and that its filename has no `.pub` or `.txt` extension
on the USB volume. Verify installed ownership and permissions. Use `-s -g`,
not `-w`, in the Dropbear launcher.

### Loading errors or missing constructor marker

Check copied-file hashes and architecture before drawing compatibility
conclusions. Do not assume a successful build proves loader compatibility.
Preserve logs and avoid repeated uncontrolled power cuts. Do not unmount or
rewrite the backing image while the host is using the exported USB volume.

## Tested build hashes

Original donor: MX 3.4.13 `/usr/lib/libcrypto.so.1.1` (OpenSSL 1.1.1k):

```text
1c614fa27db9fc63d14bddd6096c5a73c495fbe66fad757e2c967d6cb512c2d2
```

Files used in the successful MX 4.0.18 device test:

```text
libcrreal.so      0c291920adfdb59e0ec59ac9635a654b8d059c2e20ff1486dfcce1742ddff028
libcrypto.so.1.1  f428e33eeb3f26e1e859a8d4a4f7986cb2aae36a089c20d9b2e55de6031e808b
```

Current rebuilt shim (MX naming cleanup; not yet device-tested):

```text
libcrypto.so.1.1  56271487b58a44b32e432c9d6cad3000147d471561062f6d8ffd5a627c4265d4
```

The companion is the original library with its `DT_SONAME` string changed.
Its implementation and OpenSSL 1.1 symbol-version definitions are retained.
These hashes identify the tested artifacts, not every future rebuild.
Renaming constructor identifiers or changing source/build inputs requires
rebuilding and recording new output hashes.

## Source and validation scope

- `source/proof.c` — constructor, based on the simpler C300X implementation,
  without its Flexisip state repair.
- `source/build.py` — ELF32/ELF64-capable builder configured for
  `aarch64-linux-gnu.2.33` and `libcrypto.so.1.1`.
- `source/openssl-shim.map` — OpenSSL 1.1 symbol-version node declarations.
- `access/enable-root.sh` — persistent SSH installation and reduced-stack fix.
- `access/mx-ssh` — independent public-key Dropbear launcher.

Physical observations cover root constructor markers, WLAN key authentication,
startup files, permissions, normal-stack selection, read-only rootfs, and
constructor-free persistence after reboot.

The bundled OpenSSL 1.1 library uses the OpenSSL and original SSLeay licences,
reproduced from the donor firmware in `licenses/OpenSSL-LICENSE.txt`.
The inherited Apache-2.0 text is not the licence for this OpenSSL 1.1 library.

This product includes software developed by the OpenSSL Project for use in the
OpenSSL Toolkit (http://www.openssl.org/).
This product includes cryptographic software written by Eric Young
(eay@cryptsoft.com). This product includes software written by Tim Hudson
(tjh@cryptsoft.com).

No warranty is provided.

## Support this work

If this has been valuable for you, you can say thanks here:

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/B0B6DU4A3)
