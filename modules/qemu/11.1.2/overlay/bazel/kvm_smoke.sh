#!/bin/sh
# Registration smoke test. No commands open /dev/kvm or look up tools on PATH.
# $4 is the configured accelerators, comma-separated; $5 the target's base
# architecture (i386 or arm).
set -eu
export LC_ALL=C
qemu=./$1
firmware=./$3
arch=$5

if [ "$arch" = i386 ]; then
    for rom in bios-256k.bin pvh.bin kvmvapic.bin linuxboot_dma.bin multiboot_dma.bin; do
        if [ ! -s "$firmware/$rom" ]; then
            printf 'Missing boot firmware: %s\n' "$rom" >&2
            exit 1
        fi
    done
fi

version=$("$qemu" --version)
case "$version" in
    'QEMU emulator version 11.1.2
'*) ;;
    *) printf 'Unexpected version: %s\n' "$version" >&2; exit 1 ;;
esac
accelerators=$("$qemu" -accel help)
# QEMU lists the accelerators in hash-table order: compare them as a set.
listed=0
header=
while read -r name; do
    if [ -z "$header" ]; then
        header=$name
        continue
    fi
    case ",$4," in
        *",$name,"*) listed=$((listed + 1)) ;;
        *) listed=-1; break ;;
    esac
done <<EOF
$accelerators
EOF
configured=0
old_ifs=$IFS
IFS=,
for name in $4; do
    configured=$((configured + 1))
done
IFS=$old_ifs
if [ "$header" != 'Accelerators supported in QEMU binary:' ] || [ "$listed" != "$configured" ]; then
    printf 'Expected accelerators %s; got:\n%s\n' "$4" "$accelerators" >&2
    exit 1
fi

check_help() {
    output=$("$qemu" "$1" help)
    case "$output" in
        *"$2"*) ;;
        *) printf 'Missing entry from %s help: %s\n' "$1" "$2" >&2; exit 1 ;;
    esac
}

check_machines() {
    machines=$("$qemu" -machine help)
    q35=absent
    i440fx=absent
    while read -r name rest; do
        case "$name" in
            q35) q35=present ;;
            pc|pc-i440fx-*) i440fx=present ;;
        esac
    done <<EOF
$machines
EOF
    if [ "$q35" != present ] || [ "$i440fx" != "$1" ]; then
        printf 'Expected q35 present and i440FX %s; got:\n%s\n' "$1" "$machines" >&2
        exit 1
    fi
}

check_virt() {
    machines=$("$qemu" -machine help)
    while read -r name rest; do
        if [ "$name" = virt ]; then
            return
        fi
    done <<EOF
$machines
EOF
    printf 'Expected the virt machine; got:\n%s\n' "$machines" >&2
    exit 1
}

case "$arch:$2" in
    i386:q35-only)
        check_machines absent
        test ! -e "$firmware/vgabios-stdvga.bin"
        ;;
    i386:qemu-default)
        check_machines present
        test -s "$firmware/vgabios-stdvga.bin"
        ;;
    arm:virt-only|arm:qemu-default) check_virt ;;
    *:custom) ;;
    *) printf 'Unexpected device set: %s for %s\n' "$2" "$arch" >&2; exit 1 ;;
esac
case "$arch" in
    i386) check_help -device 'name "isa-serial"' ;;
    # KVM's host CPU model.
    arm) check_help -cpu '  host' ;;
    *) printf 'Unexpected architecture: %s\n' "$arch" >&2; exit 1 ;;
esac
check_help -trace handle_hmp_command
