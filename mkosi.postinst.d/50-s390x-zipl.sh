#!/usr/bin/env bash
set -euo pipefail

ROOT="${BUILDROOT:-${1:-}}"

# Only run if s390-tools is installed in the target image
if [ ! -d "${ROOT}/lib/s390-tools" ] && [ ! -f "${ROOT}/sbin/zipl" ]; then
    exit 0
fi

echo "==> [s390x] Preparing zipl configuration..."

# Ensure /boot/vmlinuz and /boot/initrd.img symlinks exist
latest_kernel=$(ls -1t "${ROOT}/boot"/vmlinu[xz]-* 2>/dev/null | head -n 1 || true)
if [ -n "$latest_kernel" ]; then
    ln -sf "$(basename "$latest_kernel")" "${ROOT}/boot/vmlinux"
    ln -sf "$(basename "$latest_kernel")" "${ROOT}/boot/vmlinuz"
fi

latest_initrd=$(ls -1t "${ROOT}/boot"/initrd.img-* 2>/dev/null | head -n 1 || true)
if [ -n "$latest_initrd" ]; then
    ln -sf "$(basename "$latest_initrd")" "${ROOT}/boot/initrd.img"
    # Export initrd to ARTIFACTDIR so mkosi copies it out as image.initrd artifact
    if [ -n "${ARTIFACTDIR:-}" ]; then
        mkdir -p "${ARTIFACTDIR}/io.mkosi.initrd"
        cp "$latest_initrd" "${ARTIFACTDIR}/io.mkosi.initrd/initrd"
    fi
fi

# Write /etc/zipl.conf
cat << 'EOF' > "${ROOT}/etc/zipl.conf"
[defaultboot]
default=debian

[debian]
target=/boot
image=/boot/vmlinuz
ramdisk=/boot/initrd.img
parameters="root=/dev/vda2 rootflags=compress=zstd:1,noatime rw console=ttysclp0 systemd.default_device_timeout_sec=240"
EOF

echo "==> [s390x] Configured /etc/zipl.conf"
