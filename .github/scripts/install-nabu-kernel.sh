#!/usr/bin/env bash
set -euo pipefail

mountpoint=$1
version=${KERNEL_VERSION:-}
nightly_url=${NIGHTLY_KERNEL_URL:-}
nightly_sha256=${NIGHTLY_KERNEL_SHA256:-}

if [[ -z "$nightly_url" && -z "$version" ]]; then
    sudo arch-chroot "$mountpoint" pacman -S --noconfirm nabu/linux-nabu nabu/linux-nabu-headers
    exit
fi

staging=$(mktemp -d)
chroot_staging=
cleanup() {
    if [[ -n "$chroot_staging" ]]; then
        sudo rm -rf -- "$mountpoint$chroot_staging"
    fi
    rm -rf -- "$staging"
}
trap cleanup EXIT

verify_checksum() {
    local expected=$1 file=$2 actual
    actual=$(sha256sum < "$file")
    if [[ "${actual%% *}" != "$expected" ]]; then
        echo "SHA-256 mismatch for $file." >&2
        exit 1
    fi
}

if [[ -n "$nightly_url" ]]; then
    if [[ ! "$nightly_url" =~ ^https:// || ! "$nightly_sha256" =~ ^[[:xdigit:]]{64}$ ]]; then
        echo "Nightly kernels require an HTTPS URL and the expected SHA-256 of the ZIP." >&2
        exit 1
    fi

    curl --fail --location --retry 3 --proto '=https' --output "$staging/nightly.zip" -- "$nightly_url"
    nightly_sha256=$(printf '%s' "$nightly_sha256" | tr 'A-F' 'a-f')
    verify_checksum "$nightly_sha256" "$staging/nightly.zip"
    unzip -q "$staging/nightly.zip" -d "$staging"
else
    if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+)+-[0-9]+(\.[0-9]+)*$ ]]; then
        echo "Invalid Nabu kernel version: $version" >&2
        exit 1
    fi

    manifest="$(dirname "$0")/nabu-kernels.sha256"
    server=https://github.com/Kumar-Jy/nabu-pkgs/releases/download/repo
    for package in linux-nabu linux-nabu-headers; do
        filename="$package-$version-aarch64.pkg.tar.xz"
        checksum=$(awk -v filename="$filename" '$2 == filename { print $1 }' "$manifest")
        if [[ ! "$checksum" =~ ^[a-f0-9]{64}$ ]]; then
            echo "No pinned SHA-256 for $filename. Update $manifest before building." >&2
            exit 1
        fi

        curl --fail --location --retry 3 --proto '=https' --output "$staging/$filename" "$server/$filename"
        verify_checksum "$checksum" "$staging/$filename"
    done
fi

shopt -s nullglob
kernels=("$staging"/linux-nabu-[0-9]*-aarch64.pkg.tar.{xz,zst})
headers=("$staging"/linux-nabu-headers-[0-9]*-aarch64.pkg.tar.{xz,zst})
if (( ${#kernels[@]} != 1 || ${#headers[@]} != 1 )); then
    echo "Expected one Nabu kernel package and one matching headers package." >&2
    exit 1
fi
kernel=${kernels[0]##*/}
header=${headers[0]##*/}
if [[ "${kernel#linux-nabu-}" != "${header#linux-nabu-headers-}" ||
      ! -f "${kernels[0]}" || -L "${kernels[0]}" || ! -f "${headers[0]}" || -L "${headers[0]}" ]]; then
    echo "Expected matching Nabu kernel and headers archives." >&2
    exit 1
fi

# arch-chroot mounts a new /tmp, so stage packages in /root.
host_staging=$(sudo mktemp -d "$mountpoint/root/nabu-kernel.XXXXXX")
chroot_staging="/root/${host_staging##*/}"
sudo install -m 644 "${kernels[0]}" "${headers[0]}" "$host_staging/"
sudo arch-chroot "$mountpoint" pacman -U --noconfirm "$chroot_staging/$kernel" "$chroot_staging/$header"
