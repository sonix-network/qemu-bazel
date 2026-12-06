"""Unit tests for host.bzl."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load(":config_host.bzl", "CONFIG_HOST", "CONFIG_HOST_WINDOWS")
load(":host.bzl", "qemu_kvm_targets")

def _kvm_targets_test_impl(ctx):
    env = unittest.begin(ctx)

    # meson.build: the host's kvm_targets only when KVM is enabled.
    asserts.equals(env, '"i386-softmmu" ,"x86_64-softmmu"', qemu_kvm_targets(CONFIG_HOST, ["kvm"]))
    asserts.equals(env, '"i386-softmmu" ,"x86_64-softmmu"', qemu_kvm_targets(CONFIG_HOST, ["kvm", "tcg"]))
    asserts.equals(env, '""', qemu_kvm_targets(CONFIG_HOST, ["tcg"]))
    asserts.equals(env, '""', qemu_kvm_targets(CONFIG_HOST_WINDOWS, ["whpx"]))
    return unittest.end(env)

kvm_targets_test = unittest.make(_kvm_targets_test_impl)

def host_test_suite(name):
    unittest.suite(name, kvm_targets_test)
