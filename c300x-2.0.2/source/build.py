#!/usr/bin/env python3
"""Build a C300X 1.7.x/2.0.2 ARMhf constructor payload.

For this OpenSSL 1.0.2 ABI, the safe payload shape is:

- keep the stock libcrypto.so.1.0.2 intact so every versioned symbol remains
  available to libssl and other dependents;
- add a small DT_NEEDED entry to it for libcrreal.so;
- build libcrreal.so as the constructor-only library.

This avoids the empty-version shim problem seen with immediate libssl
relocations on 1.7.19/2.0.2.
"""

import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def validate_armhf_elf(path: Path, soname: str) -> None:
    data = path.read_bytes()
    if data[:4] != b"\x7fELF" or data[4] != 1 or data[5] != 1:
        raise SystemExit("input is not a little-endian ELF32 file")
    if int.from_bytes(data[18:20], "little") != 40:
        raise SystemExit("input is not an ARM ELF file")
    if soname.encode("ascii") + b"\0" not in data:
        raise SystemExit(f"input does not contain expected SONAME string: {soname}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path,
                        help="original libcrypto.so.1.0.2 from the firmware")
    parser.add_argument("output", type=Path,
                        help="empty or new output directory")
    parser.add_argument("--zig", default="zig", help="Zig compiler executable")
    parser.add_argument("--patchelf", default="patchelf",
                        help="patchelf executable (default: %(default)s)")
    parser.add_argument("--soname", default="libcrypto.so.1.0.2",
                        help="stock library SONAME (default: %(default)s)")
    parser.add_argument("--constructor-soname", default="libcrreal.so",
                        help="constructor library SONAME (default: %(default)s)")
    parser.add_argument("--source", type=Path,
                        help="constructor C source (default: proof.c beside this script)")
    parser.add_argument("--target", default="arm-linux-gnueabihf.2.26",
                        help="Zig target (default: %(default)s)")
    args = parser.parse_args()

    if Path(args.soname).name != args.soname:
        raise SystemExit("SONAME must be a plain file name")
    if Path(args.constructor_soname).name != args.constructor_soname:
        raise SystemExit("constructor SONAME must be a plain file name")
    if shutil.which(args.patchelf) is None and not Path(args.patchelf).is_file():
        raise SystemExit(f"patchelf not found: {args.patchelf}")

    validate_armhf_elf(args.original, args.soname)
    source = args.source or Path(__file__).resolve().with_name("proof.c")

    args.output.mkdir(parents=True, exist_ok=False)
    constructor_path = args.output / args.constructor_soname
    shim_path = args.output / args.soname

    command = [
        args.zig, "cc", "-target", args.target,
        "-O2", "-fPIC", "-shared", str(source),
        "-o", str(constructor_path),
        "-Wl,-soname," + args.constructor_soname,
    ]
    subprocess.run(command, check=True)

    shutil.copy2(args.original, shim_path)
    subprocess.run([args.patchelf, "--add-needed", args.constructor_soname,
                    str(shim_path)], check=True)
    needed = subprocess.check_output(
        [args.patchelf, "--print-needed", str(shim_path)], text=True)
    if args.constructor_soname not in needed.splitlines():
        raise SystemExit("patchelf did not add the constructor dependency")

    manifest = (
        f"Original input SHA-256:       {sha256(args.original)}\n"
        f"{args.constructor_soname} SHA-256: {sha256(constructor_path)}\n"
        f"{args.soname} SHA-256: {sha256(shim_path)}\n"
        f"Target: {args.target}\n"
        f"Constructor dependency: {args.constructor_soname}\n"
    )
    (args.output / "BUILD-SHA256.txt").write_text(manifest)
    print(manifest, end="")


if __name__ == "__main__":
    main()
