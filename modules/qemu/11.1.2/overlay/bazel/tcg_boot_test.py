"""Run guest code under TCG: a boot sector writes to COM1 and exits QEMU.

Unlike the registration smoke tests, this executes translated code, and it
needs no hypervisor.
"""

import os
from pathlib import Path
import subprocess
import sys
import tempfile

from python.runfiles import runfiles

MARKER = b"QEMU TCG boot OK"


def boot_sector():
    # In real mode, write the marker to COM1 and exit with (0x2a << 1) | 1.
    code = bytearray(bytes.fromhex(
        "ba fb 03 b0 03 ee "  # COM1 line control: 8 data bits, DLAB off
        "ba f8 03"           # COM1 transmit register
    ))
    for byte in MARKER:
        code.extend((0xB0, byte, 0xEE))  # mov al, byte; out dx, al
    code.extend(bytes.fromhex("ba f4 00 b0 2a ee fa f4 eb fd"))
    return code.ljust(510, b"\0") + bytes.fromhex("55 aa")


def main():
    locations = runfiles.Create()
    emulator = locations.Rlocation(sys.argv[1])
    bios = Path(locations.Rlocation(sys.argv[2] + "/bios-256k.bin")).parent
    with tempfile.TemporaryDirectory(dir=os.environ.get("TEST_TMPDIR")) as directory:
        disk = Path(directory, "boot.img")
        serial = Path(directory, "serial.log")
        disk.write_bytes(boot_sector().ljust(1024 * 1024, b"\0"))
        qemu = subprocess.run(
            [
                emulator, "-L", str(bios), "-machine", "q35", "-accel", "tcg",
                "-display", "none", "-monitor", "none", "-serial", f"file:{serial}",
                "-nic", "none", "-device", "isa-debug-exit,iobase=0xf4,iosize=0x4",
                "-drive", f"file={disk},format=raw", "-boot", "c",
            ],
            # The Windows crypto provider needs SystemRoot during startup.
            env={"LC_ALL": "C"} | ({"SystemRoot": os.environ["SystemRoot"]} if os.name == "nt" else {}),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            timeout=120,
            text=True,
        )
        if qemu.returncode != 85:
            raise AssertionError(f"QEMU exit status {qemu.returncode}: {qemu.stderr}")
        output = serial.read_bytes()
        if MARKER not in output:
            raise AssertionError(f"COM1 output: {output!r}")
    print(f"tcg COM1: {MARKER.decode()}\nQEMU exit status: 85")


if __name__ == "__main__":
    main()
