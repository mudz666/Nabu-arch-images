#!/usr/bin/env bash
set -euo pipefail

pacman -Q linux-nabu linux-nabu-headers linux-firmware-xiaomi-nabu
kernel_image=$(readlink -e /boot/vmlinuz-linux-nabu)
kernel_version=${kernel_image##*/vmlinuz-}
test -s "$kernel_image"
test -s "/boot/dtb-$kernel_version"
test -s "/usr/lib/modules/$kernel_version/build/Makefile"

# Pacman hooks can report DKMS errors without failing the transaction.
dkms autoinstall -k "$kernel_version"
for module in "$@"; do
    module_vermagic=$(modinfo -k "$kernel_version" -F vermagic "$module") || module_vermagic=
    if [[ "${module_vermagic%% *}" != "$kernel_version" ]]; then
        echo "Missing or incompatible $module module for Linux $kernel_version." >&2
        dkms status -k "$kernel_version" >&2
        exit 1
    fi
    printf '%s is installed for Linux %s\n' "$module" "$kernel_version"
done
