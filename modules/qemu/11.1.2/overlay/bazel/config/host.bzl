"""Host-dependent configuration for the qemu_targets extension.

These functions take plain values instead of a module_ctx, so host_test.bzl
can check them for configurations that CI does not build.
"""

def qemu_kvm_targets(config_host, accelerators):
    """CONFIG_KVM_TARGETS: the host's KVM targets only when KVM is enabled.

    meson.build writes "" unless get_option('kvm') is allowed on Linux.
    """
    return config_host["CONFIG_KVM_TARGETS"] if "kvm" in accelerators else '""'
