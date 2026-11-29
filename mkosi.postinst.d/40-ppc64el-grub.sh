#!/usr/bin/env bash
set -euo pipefail

ROOT="${BUILDROOT:-${1:-}}"

# Only run if powerpc-ieee1275 GRUB is installed in the target image
if [ ! -d "${ROOT}/usr/lib/grub/powerpc-ieee1275" ]; then
    exit 0
fi

echo "==> [ppc64el] Preparing GRUB IEEE1275 core.elf for PReP partition..."

mkdir -p "${ROOT}/boot/grub/powerpc-ieee1275"

# Find installed kernel (PowerPC uses vmlinux ELF or vmlinuz)
latest_kernel=$(ls -1t "${ROOT}/boot"/vmlinu[xz]-* 2>/dev/null | head -n 1 || true)
if [ -n "$latest_kernel" ]; then
    kernel_file="$(basename "$latest_kernel")"
    ln -sf "$kernel_file" "${ROOT}/boot/vmlinux"
    ln -sf "$kernel_file" "${ROOT}/boot/vmlinuz"
else
    kernel_file="vmlinux"
fi

# Find installed initrd
latest_initrd=$(ls -1t "${ROOT}/boot"/initrd.img-* 2>/dev/null | head -n 1 || true)
if [ -n "$latest_initrd" ]; then
    initrd_file="$(basename "$latest_initrd")"
    ln -sf "$initrd_file" "${ROOT}/boot/initrd.img"
else
    initrd_file="initrd.img"
fi

# Create embedded load.cfg for grub core image (searches default subvolume @ directly)
cat << 'EOF' > "${ROOT}/boot/grub/powerpc-ieee1275/load.cfg"
search.file /boot/grub/grub.cfg root
set prefix=($root)/boot/grub
configfile $prefix/grub.cfg
EOF

# Generate grub.cfg pointing to verified kernel and initrd
cat << EOF > "${ROOT}/boot/grub/grub.cfg"
set default="0"
set timeout=2

insmod btrfs
insmod part_gpt
insmod normal

menuentry "Debian GNU/Linux (ppc64el)" {
    search.file /boot/vmlinux root
    set root=\$root
    linux /boot/vmlinux root=LABEL=root-ppc64-le rootflags=compress=zstd:1,noatime rw console=hvc0 console=tty0
    initrd /boot/initrd.img
}
EOF

# Build GRUB IEEE1275 core.elf using chroot (executed via qemu-user-static)
chroot "${ROOT}" grub-mkimage \
    -O powerpc-ieee1275 \
    -o /boot/grub/powerpc-ieee1275/core.elf \
    -p 'boot/grub' \
    -c /boot/grub/powerpc-ieee1275/load.cfg \
    gzio boot bufio cat cmp configfile crypto datetime disk div echo \
    ext2 fat btrfs fshelp gcry_crc gettext hello help linux loadenv ls \
    minicmd normal part_gpt priority_queue read reboot search search_fs_file \
    search_fs_uuid sleep terminal test tr true gfxmenu

# Pad core.elf to 512-byte boundary (required by systemd-repart CopyBlocks)
if [ -f "${ROOT}/boot/grub/powerpc-ieee1275/core.elf" ]; then
    filesize=$(stat -c%s "${ROOT}/boot/grub/powerpc-ieee1275/core.elf")
    remainder=$(( filesize % 512 ))
    if [ $remainder -ne 0 ]; then
        pad=$(( 512 - remainder ))
        dd if=/dev/zero bs=1 count=$pad status=none >> "${ROOT}/boot/grub/powerpc-ieee1275/core.elf"
    fi
    echo "==> [ppc64el] Successfully generated and padded core.elf ($(stat -c%s "${ROOT}/boot/grub/powerpc-ieee1275/core.elf") bytes)"
fi
