# Rebuilding the payload

Installation does not require a compiler. To rebuild the shim, install Zig and
use an original `libcrypto.so.3` from a supported C3X2 rootfs. The known
cross-release donor SHA-256 is:

```text
7c9e2160810f169ed223655d905e7b01dfee593ddae69441884df5cb0b7945b2
```

Run from this `source/` directory:

```sh
python3 build.py \
  --zig /path/to/zig \
  --source stage2.c \
  --version-script openssl-shim.map \
  /path/to/original/libcrypto.so.3 \
  new-output-directory
```

Copy `payload/sshd_config` from the release into the output separately, and let
`install.sh` supply the user's public key. The builder parses the ELF program
headers and patches only the companion's `DT_SONAME`; it does not globally
replace strings.

The known working release shim SHA-256 is:

```text
945332abc84d45c1970cde6d060ab53aa6f37df532a328e1dc967019f1aa7955
```

A source rebuild was verified to have identical loadable/disassembled code and a
byte-identical companion library. Different absolute source paths can change
non-allocatable debug sections and the ELF build ID, so byte-for-byte shim hashes
are path-dependent unless debug/path normalization is added. This metadata does
not affect execution.
