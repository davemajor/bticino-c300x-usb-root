#!/usr/bin/env python3
"""Build a non-destructive C300X 3.0.6 ARMhf constructor shim."""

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
    """Locate only the DT_SONAME string in a 32- or 64-bit ELF object."""
    if data[:4] != b"\x7fELF" or data[5] != 1:
        raise SystemExit("input is not a little-endian ELF file")
    elf_class = data[4]

    if elf_class == 1:
        phoff = struct.unpack_from("<I", data, 0x1c)[0]
        phentsize = struct.unpack_from("<H", data, 0x2a)[0]
        phnum = struct.unpack_from("<H", data, 0x2c)[0]
        ph_format = "<IIIIIIII"
        dynamic_format = "<iI"
        dynamic_size = 8
    elif elf_class == 2:
        phoff = struct.unpack_from("<Q", data, 0x20)[0]
        phentsize = struct.unpack_from("<H", data, 0x36)[0]
        phnum = struct.unpack_from("<H", data, 0x38)[0]
        ph_format = "<IIQQQQQQ"
        dynamic_format = "<qQ"
        dynamic_size = 16
    else:
        raise SystemExit("unsupported ELF class")

    dynamic = None
    loads = []
    for index in range(phnum):
        offset = phoff + index * phentsize
        fields = struct.unpack_from(ph_format, data, offset)
        if elf_class == 1:
            p_type, p_offset, p_vaddr, _paddr, p_filesz, _memsz, _flags, _align = fields
        else:
            p_type, _flags, p_offset, p_vaddr, _paddr, p_filesz, _memsz, _align = fields
        if p_type == 1:
            loads.append((p_offset, p_vaddr, p_filesz))
        elif p_type == 2:
            dynamic = (p_offset, p_filesz)

    if dynamic is None:
        raise SystemExit("input has no PT_DYNAMIC segment")

    strtab_vaddr = None
    soname_index = None
    for offset in range(dynamic[0], dynamic[0] + dynamic[1], dynamic_size):
        tag, value = struct.unpack_from(dynamic_format, data, offset)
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
            result = p_offset + strtab_vaddr - p_vaddr + soname_index
            if data[result:result + len(expected)] != expected:
                raise SystemExit("DT_SONAME does not match --soname")
            return result
    raise SystemExit("could not map the ELF dynamic string table")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--zig", default="zig")
    parser.add_argument("--target", default="arm-linux-gnueabihf.2.35")
    parser.add_argument("--machine", type=int, default=40,
                        help="required ELF e_machine (default: 40/ARM)")
    parser.add_argument("--soname", default="libcrypto.so.3")
    parser.add_argument("--real-soname", default="libcrreal.so")
    parser.add_argument("--source", type=Path)
    parser.add_argument("--version-script", type=Path)
    args = parser.parse_args()

    if Path(args.soname).name != args.soname or Path(args.real_soname).name != args.real_soname:
        raise SystemExit("SONAME values must be plain file names")
    original_soname = args.soname.encode("ascii") + b"\0"
    real_soname = args.real_soname.encode("ascii") + b"\0"
    if len(real_soname) > len(original_soname):
        raise SystemExit("replacement SONAME must not be longer than the original")

    source = args.original.read_bytes()
    if int.from_bytes(source[18:20], "little") != args.machine:
        raise SystemExit(f"input ELF machine is not {args.machine}")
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
        args.zig, "cc", "-target", args.target,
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
        f"Target: {args.target}\n"
    )
    (args.output / "BUILD-SHA256.txt").write_text(manifest)
    print(manifest, end="")


if __name__ == "__main__":
    main()
