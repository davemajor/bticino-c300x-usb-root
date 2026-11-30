# Firmware compatibility

## Release matrix

| Device | Firmware | Vulnerability evidence | Supported in this release |
| --- | --- | --- | --- |
| C300X / i.MX6 / ARMhf | 3.0.6 | Root constructor, public-key Dropbear, update blocking, and constructor-free persistence physically confirmed | Yes |
| C300X / i.MX6 / ARMhf | 2.0.2 | Root constructor, public-key Dropbear, update blocking, and persistence physically confirmed after raw eMMC write; vendor updater blocks 3.0.6 → 2.0.2 downgrade | Yes |
| C300X / i.MX6 / ARMhf | 1.7.19 | Payload built and QEMU-validated, but the 1.7.19 bundle has no `zia_rev4.dtb` and is rejected by the updater on rev4 hardware | **No; blocked on rev4** |
| C3X2 / PX30 / AArch64 | 1.1.2 | Physical root constructor and public-key OpenSSH confirmed | Yes |
| C3X2 / PX30 / AArch64 | 1.0.8 | Same startup script, writable gadget, and compatible `libcrypto.so.3` found in firmware | Static support; not physically tested |
| C3X2 / PX30 / AArch64 | 1.1.5 | Same condition; real `bt_daemon` passed QEMU loading tests | Static support; not physically tested |
| C3X2 / PX30 / AArch64 | 1.2.1 | Physical root SSH and installer-guard block confirmed after official OTA update | Yes |
| C3X2 / PX30 / AArch64 | Other or newer | Not analyzed | Unknown |
| Recovery images | Any | Reduced startup environments may omit the USB-backed library path | No |

"Static support" means the required files and behavior are present. It is not a
claim of physical execution.

## Current public C3X2 version

As of 2026-11-27, BTicino's 344743 product page and Legrand's firmware catalog
publish **C3X2 1.2.1** as the current release. No newer public package was found.

Vendor sources:

- <https://www.bticino.com/products/bt-344743>
- <https://www.legrand.ae/en/taxonomy/term/846>
- <https://assets.legrand.com/pim/AUTRE/C3X2_1_2_1.fwz>
- <https://assets.legrand.com/pim/AUTRE/C3X2_010105.fwz>
- <https://assets.legrand.com/pim/AUTRE/C3X2_010008.fwz>

Vendor package sizes:

| Version | Size |
| --- | ---: |
| 1.2.1 | 220,518,182 bytes |
| 1.1.5 | 220,525,872 bytes |
| 1.0.8 | 245,659,186 bytes |

A device-specific OTA manifest was not observed. The exact result of an
individual cloud update could still depend on eligibility or staged rollout.

## Firmware-specific library requirements

| Target | Shim SONAME | Original library SHA-256 |
| --- | --- | --- |
| C300X 3.0.6 | `libcrypto.so.3` | `3ee928aa96c1664f7b2b92ab8727a211501236c2ae9f77df37f1230542deb2fe` |
| C3X2 | `libcrypto.so.3` | `7c9e2160810f169ed223655d905e7b01dfee593ddae69441884df5cb0b7945b2` |
| C300X 2.0.2 research | `libcrypto.so.1.0.2` | `4b953962122ba3e5461bb5067032951afc19d3b438a4311669899f3afb815673` |

The C3X2 donor is byte-identical in 1.0.8, 1.1.5, and 1.2.1. The 2.0.2 research
payload is not included in this release.

## Naming

- **C300X**: previous-generation Classe 300X, model 344642, i.MX6, ARMhf.
- **C3X2**: Classe 300X v2, model 344743, PX30, AArch64. The name follows the
  vendor firmware prefix and is not written C3CX2.
