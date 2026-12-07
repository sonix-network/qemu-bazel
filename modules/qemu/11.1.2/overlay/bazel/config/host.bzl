"""Host selection for the qemu_targets extension.

These functions take plain values instead of a module_ctx, so host_test.bzl
can check them for hosts that CI does not run on.
"""

# Linux host CPUs the build supports, by the JVM os.arch Bazel reports.
_LINUX_HOST_CPUS = {
    "aarch64": "aarch64",
    "amd64": "x86_64",
    "arm64": "aarch64",
    "x86_64": "x86_64",
}

def qemu_host_cpu(os_name, os_arch, requested):
    """The CPU the emulator runs on, or None for an unsupported request.

    Args:
      os_name: module_ctx.os.name of the machine running Bazel.
      os_arch: module_ctx.os.arch of that machine.
      requested: QEMU_HOST_CPU (configure's --cpu) for a cross build with a
        matching --platforms, or None.

    Returns:
      "aarch64" or "x86_64". Only a Linux host selects its own CPU. Other
      hosts keep the x86_64 configuration, whose targets they skip.
    """
    if requested:
        if requested not in ("aarch64", "x86_64") or (os_name.startswith("windows") and requested != "x86_64"):
            return None
        return requested
    if os_name == "linux":
        return _LINUX_HOST_CPUS.get(os_arch, "x86_64")
    return "x86_64"

def qemu_accelerators(windows, host_cpu):
    """The default accelerator and the accepted choices for a host.

    meson.build builds TCG on every supported host CPU, and offers KVM only
    to the targets of the host CPU (kvm_targets), so a Linux aarch64 host
    runs x86_64-softmmu with TCG alone. Windows pairs TCG with WHPX.
    """
    if windows:
        return "whpx", ["whpx", "tcg"]
    if host_cpu == "x86_64":
        return "kvm", ["kvm", "tcg"]
    return "tcg", ["tcg"]

def qemu_kvm_targets(config_host, accelerators):
    """CONFIG_KVM_TARGETS: the host's KVM targets only when KVM is enabled.

    meson.build writes "" unless get_option('kvm') is allowed on Linux.
    """
    return config_host["CONFIG_KVM_TARGETS"] if "kvm" in accelerators else '""'
