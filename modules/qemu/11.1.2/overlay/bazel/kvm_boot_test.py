"""Boot an AArch64 ELF on the virt machine with KVM.

The guest enables the PL011 UART, writes a marker to it and powers off with
PSCI SYSTEM_OFF over HVC, the conduit virt uses with KVM. It needs a usable
/dev/kvm on a Linux aarch64 host and reports a skip without one.
"""

import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest

from python.runfiles import runfiles

MARKER = b"QEMU KVM boot OK"
LOAD = 0x40200000  # virt RAM starts at 0x40000000, where QEMU puts the DTB
UART = 0x09000000  # virt's PL011


def movz_w(rd, imm):
    return 0x52800000 | imm << 5 | rd


def guest():
    code = [
        0xD2800000 | 1 << 21 | (UART >> 16) << 5 | 1,  # movz x1, #0x0900, lsl #16
        movz_w(0, 0x301),                              # UARTEN | TXE | RXE
        0xB9003020,                                    # str w0, [x1, #0x30] (UARTCR)
    ]
    for byte in MARKER:
        code += [movz_w(0, byte), 0x39000020]          # strb w0, [x1] (UARTDR)
    code += [
        0xD2800100,  # movz x0, #0x0008
        0xF2B08000,  # movk x0, #0x8400, lsl #16: PSCI SYSTEM_OFF 0x84000008
        0xD4000002,  # hvc #0
        0x14000000,  # b .
    ]
    return struct.pack(f"<{len(code)}I", *code)


def elf(text):
    """An ELF64 executable with one PT_LOAD segment at LOAD."""
    header = struct.pack(
        "<4sBBBB8xHHIQQQIHHHHHH",
        b"\x7fELF", 2, 1, 1, 0,       # ELF64, little-endian, version 1
        2, 183, 1,                    # ET_EXEC, EM_AARCH64, EV_CURRENT
        LOAD, 64, 0, 0,               # entry, phoff, shoff, flags
        64, 56, 1, 0, 0, 0,           # ehsize, phentsize, phnum, sh*
    )
    offset = 64 + 56
    segment = struct.pack(
        "<IIQQQQQQ",
        1, 5,                          # PT_LOAD, PF_R | PF_X
        offset, LOAD, LOAD,            # offset, vaddr, paddr
        len(text), len(text), 8,       # filesz, memsz, align (offset = vaddr mod 8)
    )
    return header + segment + text


def kvm_usable():
    try:
        import fcntl
        with open("/dev/kvm", "rb+", buffering=0) as kvm:
            return fcntl.ioctl(kvm, 0xAE00, 0) == 12  # KVM_GET_API_VERSION
    except OSError:
        return False


class KvmBootTest(unittest.TestCase):
    def test_uart_and_psci_off(self):
        if not kvm_usable():
            self.skipTest("KVM is unavailable on this host")
        emulator = runfiles.Create().Rlocation(sys.argv[1])
        with tempfile.TemporaryDirectory(dir=os.environ.get("TEST_TMPDIR")) as directory:
            kernel = Path(directory, "guest.elf")
            serial = Path(directory, "serial.log")
            kernel.write_bytes(elf(guest()))
            qemu = subprocess.run(
                [
                    emulator, "-machine", "virt", "-accel", "kvm", "-cpu", "host",
                    "-m", "64M", "-nodefaults", "-display", "none", "-monitor", "none",
                    "-serial", f"file:{serial}", "-kernel", str(kernel),
                ],
                env={"LC_ALL": "C"},
                capture_output=True,
                timeout=60,
                text=True,
            )
            self.assertEqual(qemu.returncode, 0, qemu.stderr)
            self.assertIn(MARKER, serial.read_bytes())
        print(f"kvm PL011: {MARKER.decode()}\nQEMU exit status: 0")


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]], verbosity=2)
