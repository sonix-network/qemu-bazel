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

    meson.build builds TCG on every supported host CPU; Windows pairs TCG
    with WHPX. Linux defaults to KVM on both host CPUs, so a Linux aarch64
    host builds aarch64-softmmu by default; see qemu_target(). TCG, which
    runs the x86_64-softmmu target there, is an explicit choice.
    """
    if windows:
        return "whpx", ["whpx", "tcg"]
    return "kvm", ["kvm", "tcg"]

def qemu_target(host_cpu, accelerators):
    """The softmmu target for a host and its accelerators, or None.

    meson.build offers KVM only to the targets of the host CPU (kvm_targets),
    which on aarch64 is aarch64-softmmu. TCG applies to every target, and
    this build has no ARM TCG frontend, so aarch64-softmmu is KVM-only and
    an aarch64 host cannot combine KVM with TCG.
    """
    if host_cpu == "aarch64" and "kvm" in accelerators:
        return None if "tcg" in accelerators else "aarch64-softmmu"
    return "x86_64-softmmu"

# The built-in device set of the minimal profile for each target.
MINIMAL_DEVICES = {
    "aarch64-softmmu": "minimal",  # CONFIG_ARM_VIRT=y
    "ppc-softmmu": "bamboo",
    "x86_64-softmmu": "q35",
}

def qemu_kvm_targets(config_host, accelerators):
    """CONFIG_KVM_TARGETS: the host's KVM targets only when KVM is enabled.

    meson.build writes "" unless get_option('kvm') is allowed on Linux.
    """
    return config_host["CONFIG_KVM_TARGETS"] if "kvm" in accelerators else '""'
