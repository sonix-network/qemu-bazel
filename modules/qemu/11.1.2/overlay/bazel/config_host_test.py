"""Check config-host.h against the configure command the module records."""

import json
from pathlib import Path
import re
import sys

from python.runfiles import runfiles


def main():
    locations = runfiles.Create()
    header = Path(locations.Rlocation(sys.argv[1])).read_text(encoding="utf-8")
    configuration = json.loads(Path(locations.Rlocation(sys.argv[2])).read_text(encoding="utf-8"))
    args = configuration["configure_args"]
    kvm = "--enable-kvm" in args
    if kvm == ("--disable-kvm" in args) and configuration["config_host"]["CONFIG_LINUX"]:
        raise AssertionError(f"configure_args must enable or disable KVM: {args}")

    # meson.build: CONFIG_KVM_TARGETS lists the host's KVM targets only when
    # KVM is enabled on Linux, and is "" otherwise.
    match = re.search(r"^#define CONFIG_KVM_TARGETS (.*)$", header, re.MULTILINE)
    if not match:
        raise AssertionError("config-host.h does not define CONFIG_KVM_TARGETS")
    targets = re.findall(r'"([^"]*)"', match[1])
    if kvm:
        configured = next(arg.split("=", 1)[1] for arg in args if arg.startswith("--target-list="))
        if configured not in targets:
            raise AssertionError(f"KVM is enabled but CONFIG_KVM_TARGETS is {match[1]}")
    elif match[1] != '""':
        raise AssertionError(f"KVM is disabled but CONFIG_KVM_TARGETS is {match[1]}")

    # CONFIG_TCG follows --enable-tcg, as meson.build's have_tcg, and is 1
    # like the per-target header's, which would otherwise redefine it.
    defines = re.findall(r"^#define CONFIG_TCG\b(.*)$", header, re.MULTILINE)
    expected = [" 1"] if "--enable-tcg" in args else []
    if defines != expected:
        raise AssertionError(f"CONFIG_TCG is defined as {defines} for {args}")


if __name__ == "__main__":
    main()
