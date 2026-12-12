#!/usr/bin/env bash
set -euo pipefail

mountpoint=${1:?usage: install-nabu-kernel.sh <mountpoint>}
version=${KERNEL_VERSION:-}
nightly_url=${NIGHTLY_KERNEL_URL:-}
nightly_sha256=${NIGHTLY_KERNEL_SHA256:-}
# GitHub release assets are replaced whenever the [nabu] repository is rebuilt,
# so a pinned version can disappear at any time. Keep the build alive by
# falling back to the package index that ships with the repository.
allow_fallback=${KERNEL_ALLOW_FALLBACK:-1}

server=https://github.com/Kumar-Jy/nabu-pkgs/releases/download/repo
manifest="$(dirname "$0")/nabu-kernels.sha256"
staging=$(mktemp -d)
chroot_staging=
host_staging=

cleanup() {
    if [[ -n "$chroot_staging" && -n "$host_staging" ]]; then
        sudo rm -rf -- "$host_staging"
    fi
    rm -rf -- "$staging"
}
trap cleanup EXIT

install_from_index() {
    sudo arch-chroot "$mountpoint" pacman -S --noconfirm --needed nabu/linux-nabu nabu/linux-nabu-headers
}

fail() {
    echo "$*" >&2
    exit 1
}

download() {
    local url=$1 file=$2
    curl --fail --silent --show-error --location --retry 3 --retry-delay 5 \
        --connect-timeout 20 --proto '=https' --output "$file" -- "$url"
}

verify_checksum() {
    local expected=$1 file=$2 actual
    actual=$(sha256sum < "$file")
    if [[ "${actual%% *}" != "$expected" ]]; then
        fail "SHA-256 mismatch for $file."
    fi
}

verify_zip_checksum() {
    local expected=$1 file=$2 actual
    expected=$(printf '%s' "$expected" | tr 'A-F' 'a-f')
    actual=$(sha256sum < "$file")
    if [[ "${actual%% *}" != "$expected" ]]; then
        fail "SHA-256 mismatch for $file."
    fi
}

# Downloads the pinned kernel and headers. A missing asset (HTTP 404) or a
# version that is absent from the manifest returns non-zero so the caller can
# fall back; a checksum mismatch aborts the build.
download_pinned() {
    local package candidate filename checksum ext
    for package in linux-nabu linux-nabu-headers; do
        checksum=
        ext=
        for candidate in pkg.tar.xz pkg.tar.zst; do
            filename="$package-$version-aarch64.$candidate"
            checksum=$(awk -v filename="$filename" '$2 == filename { print $1 }' "$manifest")
            if [[ "$checksum" =~ ^[a-f0-9]{64}$ ]]; then
                ext=$candidate
                break
            fi
            checksum=
        done
        if [[ -z "$ext" ]]; then
            echo "No pinned SHA-256 for $package-$version in $manifest." >&2
            return 1
        fi

        if ! download "$server/$filename" "$staging/$filename"; then
            echo "Unable to download $server/$filename (asset no longer published)." >&2
            return 1
        fi
        verify_checksum "$checksum" "$staging/$filename"
    done
}

install_staged() {
    local kernels headers kernel header
    shopt -s nullglob
    kernels=("$staging"/linux-nabu-[0-9]*-aarch64.pkg.tar.{xz,zst})
    headers=("$staging"/linux-nabu-headers-[0-9]*-aarch64.pkg.tar.{xz,zst})
    if (( ${#kernels[@]} != 1 || ${#headers[@]} != 1 )); then
        fail "Expected one Nabu kernel package and one matching headers package."
    fi
    kernel=${kernels[0]##*/}
    header=${headers[0]##*/}
    if [[ "${kernel#linux-nabu-}" != "${header#linux-nabu-headers-}" ||
          ! -f "${kernels[0]}" || -L "${kernels[0]}" || ! -f "${headers[0]}" || -L "${headers[0]}" ]]; then
        fail "Expected matching Nabu kernel and headers archives."
    fi
    shopt -u nullglob

    # arch-chroot mounts a new /tmp, so stage packages in /root.
    host_staging=$(sudo mktemp -d "$mountpoint/root/nabu-kernel.XXXXXX")
    chroot_staging="/root/${host_staging##*/}"
    sudo install -m 644 "${kernels[0]}" "${headers[0]}" "$host_staging/"
    sudo arch-chroot "$mountpoint" pacman -U --noconfirm "$chroot_staging/$kernel" "$chroot_staging/$header"
}

if [[ -n "$nightly_url" ]]; then
    if [[ ! "$nightly_url" =~ ^https:// || ! "$nightly_sha256" =~ ^[[:xdigit:]]{64}$ ]]; then
        fail "Nightly kernels require an HTTPS URL and the expected SHA-256 of the ZIP."
    fi

    download "$nightly_url" "$staging/nightly.zip" \
        || fail "Unable to download the nightly kernel ZIP from $nightly_url."
    verify_zip_checksum "$nightly_sha256" "$staging/nightly.zip"
    unzip -q "$staging/nightly.zip" -d "$staging" || fail "Unable to extract $staging/nightly.zip."
    install_staged
    exit 0
fi

if [[ -z "$version" ]]; then
    install_from_index
    exit 0
fi

if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+)+-[0-9]+(\.[0-9]+)*$ ]]; then
    fail "Invalid Nabu kernel version: $version"
fi

if download_pinned; then
    install_staged
    exit 0
fi

if [[ "$allow_fallback" != 1 ]]; then
    fail "Pinned Nabu kernel $version is unavailable. Set KERNEL_ALLOW_FALLBACK=1 to use the pinned index, or set kernel_version to a published version."
fi

echo "Pinned Nabu kernel $version is unavailable; installing from the pinned [nabu] index instead." >&2
install_from_index