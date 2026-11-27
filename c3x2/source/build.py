#!/usr/bin/env python3
"""Build a non-destructive C3X2 shared-library constructor shim.

Input must be an original library from the target firmware. The output
contains a shim using the original SONAME and a renamed original library
that preserves its complete implementation and exported symbols.
"""

import argparse
import hashlib
from pathlib import Path
import struct
import subprocess


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def find_soname_offset(data: bytes, expected: bytes) -> int:
    """Locate only the DT_SONAME string in an ELF64 shared object."""
    phoff = struct.unpack_from("<Q", data, 0x20)[0]
    phentsize = struct.unpack_from("<H", data, 0x36)[0]
    phnum = struct.unpack_from("<H", data, 0x38)[0]
    dynamic = None
    loads = []

    for index in range(phnum):
        offset = phoff + index * phentsize
        p_type, _flags, p_offset, p_vaddr, _paddr, p_filesz, _memsz, _align = \
            struct.unpack_from("<IIQQQQQQ", data, offset)
        if p_type == 1:
            loads.append((p_offset, p_vaddr, p_filesz))
        elif p_type == 2:
            dynamic = (p_offset, p_filesz)

    if dynamic is None:
        raise SystemExit("input has no PT_DYNAMIC segment")

    strtab_vaddr = None
    soname_index = None
    for offset in range(dynamic[0], dynamic[0] + dynamic[1], 16):
        tag, value = struct.unpack_from("<qQ", data, offset)
        if tag == 0:
            break
        if tag == 5:
            strtab_vaddr = value
        elif tag == 14:
            if soname_index is not None:
                raise SystemExit("input has multiple DT_SONAME entries")
            soname_index = value

    if strtab_vaddr is None or soname_index is None:
        raise SystemExit("input has no usable DT_SONAME entry")

    for p_offset, p_vaddr, p_filesz in loads:
        if p_vaddr <= strtab_vaddr < p_vaddr + p_filesz:
            strtab_offset = p_offset + strtab_vaddr - p_vaddr
            result = strtab_offset + soname_index
            if data[result:result + len(expected)] != expected:
                raise SystemExit("DT_SONAME does not match --soname")
            return result
    raise SystemExit("could not map the ELF dynamic string table")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path,
                        help="original shared library from the firmware")
    parser.add_argument("output", type=Path,
                        help="empty or new output directory")
    parser.add_argument("--zig", default="zig", help="Zig compiler executable")
    parser.add_argument("--soname", default="libcrypto.so.3",
                        help="original SONAME (default: %(default)s)")
    parser.add_argument("--real-soname", default="libcrreal.so",
                        help="renamed companion SONAME (default: %(default)s)")
    parser.add_argument("--source", type=Path,
                        help="constructor C source (default: proof.c beside this script)")
    parser.add_argument("--version-script", type=Path,
                        help="optional linker version script for the shim")
    args = parser.parse_args()

    if Path(args.soname).name != args.soname or Path(args.real_soname).name != args.real_soname:
        raise SystemExit("SONAME values must be plain file names")
    original_soname = args.soname.encode("ascii") + b"\0"
    real_soname = args.real_soname.encode("ascii") + b"\0"
    if len(real_soname) > len(original_soname):
        raise SystemExit("replacement SONAME must not be longer than the original")

    source = args.original.read_bytes()
    if source[:4] != b"\x7fELF" or source[4:6] != b"\x02\x01":
        raise SystemExit("input is not a little-endian ELF64 file")
    if int.from_bytes(source[18:20], "little") != 183:
        raise SystemExit("input is not an AArch64 ELF file")
    soname_offset = find_soname_offset(source, original_soname)

    args.output.mkdir(parents=True, exist_ok=False)
    real_path = args.output / args.real_soname
    shim_path = args.output / args.soname

    patched = bytearray(source)
    patched[soname_offset:soname_offset + len(original_soname)] = (
        real_soname + bytes(len(original_soname) - len(real_soname))
    )
    real_path.write_bytes(patched)
    real_path.chmod(0o755)

    proof_source = args.source or Path(__file__).resolve().with_name("proof.c")
    command = [
        args.zig, "cc", "-target", "aarch64-linux-gnu.2.17",
        "-O2", "-fPIC", "-shared", str(proof_source),
        "-o", str(shim_path),
        "-Wl,-soname," + args.soname,
        "-Wl,--no-as-needed", str(real_path),
        "-Wl,--allow-shlib-undefined",
    ]
    if args.version_script:
        command.append("-Wl,--version-script=" + str(args.version_script))
    subprocess.run(command, check=True)

    manifest = (
        f"Original input SHA-256:       {sha256(args.original)}\n"
        f"{args.real_soname} SHA-256: {sha256(real_path)}\n"
        f"{args.soname} SHA-256: {sha256(shim_path)}\n"
    )
    (args.output / "BUILD-SHA256.txt").write_text(manifest)
    print(manifest, end="")
    print(f"Built {shim_path} and {real_path}")


if __name__ == "__main__":
    main()
