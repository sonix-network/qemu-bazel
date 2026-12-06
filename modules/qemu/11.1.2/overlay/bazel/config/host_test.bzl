"""Unit tests for the host selection in host.bzl."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load(":config_host.bzl", "CONFIG_HOST", "CONFIG_HOST_LINUX_AARCH64", "CONFIG_HOST_WINDOWS")
load(":host.bzl", "qemu_accelerators", "qemu_host_cpu", "qemu_kvm_targets", "qemu_target")

def _host_cpu_test_impl(ctx):
    env = unittest.begin(ctx)

    # Linux hosts build for their own CPU.
    asserts.equals(env, "x86_64", qemu_host_cpu("linux", "amd64", None))
    asserts.equals(env, "aarch64", qemu_host_cpu("linux", "aarch64", None))

    # Other hosts keep the x86_64 configuration, Apple Silicon included.
    asserts.equals(env, "x86_64", qemu_host_cpu("mac os x", "aarch64", None))
    asserts.equals(env, "x86_64", qemu_host_cpu("mac os x", "x86_64", None))
    asserts.equals(env, "x86_64", qemu_host_cpu("windows 11", "amd64", None))
    asserts.equals(env, "x86_64", qemu_host_cpu("linux", "riscv64", None))

    # QEMU_HOST_CPU selects the CPU of a cross build explicitly.
    asserts.equals(env, "aarch64", qemu_host_cpu("linux", "amd64", "aarch64"))
    asserts.equals(env, "x86_64", qemu_host_cpu("linux", "aarch64", "x86_64"))
    asserts.equals(env, None, qemu_host_cpu("linux", "amd64", "riscv64"))
    asserts.equals(env, None, qemu_host_cpu("windows 11", "amd64", "aarch64"))
    return unittest.end(env)

host_cpu_test = unittest.make(_host_cpu_test_impl)

def _accelerators_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, ("kvm", ["kvm", "tcg"]), qemu_accelerators(False, "x86_64"))
    asserts.equals(env, ("kvm", ["kvm", "tcg"]), qemu_accelerators(False, "aarch64"))
    asserts.equals(env, ("whpx", ["whpx", "tcg"]), qemu_accelerators(True, "x86_64"))

    # An Apple Silicon host evaluates the x86_64 configuration, so a root
    # module's accelerators = ["kvm"] stays valid there.
    default, choices = qemu_accelerators(False, qemu_host_cpu("mac os x", "aarch64", None))
    asserts.equals(env, "kvm", default)
    asserts.true(env, "kvm" in choices)
    return unittest.end(env)

accelerators_test = unittest.make(_accelerators_test_impl)

def _linux_aarch64_default_test_impl(ctx):
    env = unittest.begin(ctx)

    # A Linux aarch64 host with no configure tag builds what the extension
    # builds from the default: KVM and aarch64-softmmu, like x86_64's KVM.
    for os_arch in ("aarch64", "arm64"):
        host_cpu = qemu_host_cpu("linux", os_arch, None)
        default, _ = qemu_accelerators(False, host_cpu)
        asserts.equals(env, "kvm", default)
        asserts.equals(env, "aarch64-softmmu", qemu_target(host_cpu, [default]))

    # The same for a cross build that requests the aarch64 host CPU.
    host_cpu = qemu_host_cpu("linux", "amd64", "aarch64")
    default, _ = qemu_accelerators(False, host_cpu)
    asserts.equals(env, "aarch64-softmmu", qemu_target(host_cpu, [default]))

    # TCG stays available as an explicit choice for the x86_64 guest.
    _, choices = qemu_accelerators(False, "aarch64")
    asserts.true(env, "tcg" in choices)
    asserts.equals(env, "x86_64-softmmu", qemu_target("aarch64", ["tcg"]))
    return unittest.end(env)

linux_aarch64_default_test = unittest.make(_linux_aarch64_default_test_impl)

def _target_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, "x86_64-softmmu", qemu_target("x86_64", ["kvm"]))
    asserts.equals(env, "x86_64-softmmu", qemu_target("x86_64", ["kvm", "tcg"]))
    asserts.equals(env, "x86_64-softmmu", qemu_target("x86_64", ["tcg"]))
    asserts.equals(env, "x86_64-softmmu", qemu_target("x86_64", ["whpx"]))

    # meson.build: KVM on aarch64 is for aarch64-softmmu; TCG runs x86_64.
    asserts.equals(env, "aarch64-softmmu", qemu_target("aarch64", ["kvm"]))
    asserts.equals(env, "x86_64-softmmu", qemu_target("aarch64", ["tcg"]))

    # TCG would apply to aarch64-softmmu too, and there is no ARM frontend.
    asserts.equals(env, None, qemu_target("aarch64", ["kvm", "tcg"]))
    asserts.equals(env, None, qemu_target("aarch64", ["tcg", "kvm"]))
    return unittest.end(env)

target_test = unittest.make(_target_test_impl)

def _kvm_targets_test_impl(ctx):
    env = unittest.begin(ctx)

    # meson.build: the host's kvm_targets only when KVM is enabled.
    asserts.equals(env, '"i386-softmmu" ,"x86_64-softmmu"', qemu_kvm_targets(CONFIG_HOST, ["kvm"]))
    asserts.equals(env, '"i386-softmmu" ,"x86_64-softmmu"', qemu_kvm_targets(CONFIG_HOST, ["kvm", "tcg"]))
    asserts.equals(env, '""', qemu_kvm_targets(CONFIG_HOST, ["tcg"]))
    asserts.equals(env, '""', qemu_kvm_targets(CONFIG_HOST_LINUX_AARCH64, ["tcg"]))
    asserts.equals(env, '"aarch64-softmmu"', qemu_kvm_targets(CONFIG_HOST_LINUX_AARCH64, ["kvm"]))
    asserts.equals(env, '""', qemu_kvm_targets(CONFIG_HOST_WINDOWS, ["whpx"]))
    return unittest.end(env)

kvm_targets_test = unittest.make(_kvm_targets_test_impl)

def host_test_suite(name):
    unittest.suite(name, host_cpu_test, accelerators_test, linux_aarch64_default_test, target_test, kvm_targets_test)
