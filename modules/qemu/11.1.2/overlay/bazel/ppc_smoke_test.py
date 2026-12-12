"""Check Bamboo registration, reset and PPC disassembly without running a guest."""

import json
from pathlib import Path
import re
import subprocess
import sys

from python.runfiles import runfiles


def run_qemu(binary, *args, input_text=None):
    return subprocess.run(
        [binary, *args],
        input=input_text,
        capture_output=True,
        check=True,
        env={"LC_ALL": "C", "PATH": "/nonexistent"},
        text=True,
        timeout=30,
    ).stdout


def main():
    locations = runfiles.Create()
    binary = locations.Rlocation(sys.argv[1])
    dtb = Path(locations.Rlocation(sys.argv[2] + "/bamboo.dtb"))
    if not dtb.is_file():
        raise AssertionError("Bamboo DTB is missing from firmware")
    machines = run_qemu(binary, "-M", "help")
    if not re.search(r"^bamboo\s", machines, re.MULTILINE):
        raise AssertionError(machines)

    requests = [
        {"execute": "qmp_capabilities", "id": "capabilities"},
        {"execute": "query-status", "id": "status"},
        {"execute": "human-monitor-command", "arguments": {"command-line": "xp /1i 0"}, "id": "disas"},
        {"execute": "quit", "id": "quit"},
    ]
    output = run_qemu(
        binary, "-machine", "bamboo", "-accel", "tcg", "-S", "-nodefaults", "-m", "64M",
        "-L", str(dtb.parent), "-display", "none", "-serial", "none", "-monitor", "none",
        "-nic", "none", "-qmp", "stdio",
        # The loader writes the first four bytes of its big-endian uint64.
        # Put a PowerPC nop there for disassembly while the CPU stays stopped.
        "-device", "loader,addr=0,data=0x6000000000000000,data-len=4,data-be=on",
        input_text="".join(json.dumps(request) + "\n" for request in requests),
    )
    messages = [json.loads(line) for line in output.splitlines()]
    replies = {message["id"]: message for message in messages if "id" in message}
    if not any("QMP" in message for message in messages):
        raise AssertionError(output)
    if set(replies) != {request["id"] for request in requests} or any("return" not in reply for reply in replies.values()):
        raise AssertionError(output)
    if replies["status"]["return"]["running"] or not re.search(r"\bnop\b", replies["disas"]["return"]):
        raise AssertionError(output)
    print("Bamboo registered, PowerPC nop decoded, and QMP quit with the CPU stopped")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.stderr) from error
