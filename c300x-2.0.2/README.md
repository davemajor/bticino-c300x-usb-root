# C300X 2.0.2 USB root payload

ARMhf USB-root payload for the previous-generation BTicino Classe 300X
(344642, i.MX6 Solo) running stock firmware **2.0.2**.

## Stock firmware

```text
/Users/dtm/Downloads/C300x/stock_2_0_2/bt_344642_2_0_2.bin
SHA-256 95fae54d1989e47d3a666226f20d2612335d54d4f0819a41b9d983ac35b30cdc
```

The 2.0.2 rootfs reports `Poky (Yocto Project Reference Distro) 2.4.3`.
Hardware rev4 is supported (`zia_rev4.dtb` present).

## Payload shape

Same add-needed design as 1.7.19:

- `libcrypto.so.1.0.2` is the stock OpenSSL library with
  `patchelf --add-needed libcrreal.so` applied.
- `libcrreal.so` is the constructor library.

Payload hashes:

```text
libcrypto.so.1.0.2  48cf09192158c9258fc4484108653717ac2181e16587d5082d22e5b7e13f93bd
libcrreal.so        d48cfdbaf20a78e9c41d2dc376415c59843c86067f2edcf141158119ec957644
```

## Install

```sh
./install.sh /Volumes/C300X ~/.ssh/c300x_rsa.pub
```

Eject cleanly, shut down through the UI, and boot. The constructor restores the
normal stack, creates missing Flexisip state, installs public-key Dropbear,
disables automatic updates, suppresses reduced operations, and remounts the
rootfs read-only.

Check `C300X_ROOT_PROOF.txt` for:

```text
uid=0 euid=0 stack_restore=0 flexisip_state=0 root_access=0
```

## SSH note — RSA algorithm

The 2.0.2 Dropbear is **2017.75** and does not accept the `rsa-sha2-256` /
`rsa-sha2-512` signatures that modern OpenSSH clients use by default for RSA
keys. Force the legacy `ssh-rsa` algorithm on the client:

```sh
ssh -o PubkeyAcceptedAlgorithms=+ssh-rsa \
  -i ~/.ssh/c300x_rsa -o IdentitiesOnly=yes root@DEVICE_IP
```

Or add to `~/.ssh/config`:

```sshconfig
Host 192.168.13.19
    PubkeyAcceptedAlgorithms +ssh-rsa
```

## Physical validation — 2026-11-30

Confirmed on hardware:

- Raw eMMC write of stock 2.0.2 boot/recovery/rootfs completed and verified.
- Constructor executed: `uid=0 euid=0 stack_restore=0 flexisip_state=0
  root_access=0` in 11 processes.
- Payload hashes on the device match the built package.
- Public-key Dropbear running with an independent pidfile.
- Root SSH returns `uid=0(root) gid=0(root) groups=0(root)` with
  `PubkeyAcceptedAlgorithms=+ssh-rsa`.
- Rootfs read-only; `WebDispatcher=` and `autoInstall=0` set.

## Downgrade note

The vendor updater on 3.0.6 refuses downgrade to 2.0.2
(`Version KO: current is 3.0.6, provided is 2.0.2`). This 2.0.2 installation
was written directly to eMMC partitions p2/p3/p5/p6 via the SDP/`ums` path.
