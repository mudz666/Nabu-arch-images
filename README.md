<h1 align="center">Arch Linux ARM Installer for Xiaomi Pad 5 (nabu)</h1>

<p align="center">
  <img src="nabu_alarm.png" alt="Arch Linux ARM on the Xiaomi Pad 5 (nabu)" width="600">
</p>

<p align="center">Plasma · GNOME · Hyprland Touch Edition</p>

## Requirements

- Xiaomi Pad 5 (nabu)
- Unlocked bootloader
- [Hybrid TWRP](https://github.com/Kumar-Jy/twrp_device_xiaomi_nabu/releases/tag/mod-hybrid)
- Installer zip from [Releases](https://github.com/Kumar-Jy/Nabu-arch-images/releases/tag/arch-nabu):
  - `arch-nabu-installer-hyprland.zip`
  - `arch-nabu-installer-plasma.zip`
  - `arch-nabu-installer-gnome.zip`
- Optional: kernel packages from [nabu-pkgs](https://github.com/Kumar-Jy/nabu-pkgs/releases/tag/repo)

## Hardware Status

| Feature | Status | Notes |
| :--- | :---: | :--- |
| Display | ✅ | 2.5K 120Hz |
| Touch | ✅ | 10-point |
| GPU | ✅ | Turnip |
| Video decode | ✅ | Iris |
| Audio | ✅ | Quad speakers |
| Mics | ✅ | Built-in |
| Rear camera | ✅ | OV13B10 |
| Front camera | ✅ | OV8856 |
| Torch | ✅ | Dual LED |
| Wi-Fi | ✅ | WCN3990 |
| Bluetooth | ✅ | WCN3990 |
| Sensors | ✅ | Accel/gyro |
| Rotation | ✅ | Auto |
| Auto-brightness | ✅ | ALS |
| Stylus | ✅ | Pressure/tilt |
| Pen charging | ✅ | Magnetic |
| Keyboard | ✅ | Pogo cover |
| Battery | ✅ | Fast charge |
| USB OTG | ✅ | Drives/hubs |
| DisplayLink | ✅ | Dock output |
| DP Alt-Mode | ❌ | No DP routing |
| Widevine L1 | ❌ | L3 only |

## Installation

### Single boot (fastboot)

1. Unzip the installer.
2. Boot fastboot: Power + Volume Down.
3. Run `flash-linux.sh` or `flash-linux.bat`.

Manual:

```bash
fastboot flash boot_ab DBKP/uefi.img
fastboot flash cust images/esp.img
fastboot flash userdata images/rootfs.img
fastboot reboot
```

Single boot uses `userdata` for rootfs and `cust` for ESP.

### Dual / triple boot (TWRP)

For dual boot with Android, or triple boot with Windows + Android + Linux.

1. Boot [hybrid TWRP](https://github.com/Kumar-Jy/twrp_device_xiaomi_nabu/releases/tag/mod-hybrid):

   ```bash
   fastboot boot hybrid-twrp.img
   ```

2. Partitioning:
   - In TWRP: Advanced > Terminal, run `partition`.
   - Create `linux` and `esp`, then Reboot > Recovery.
   - Skip this if Windows is already installed.

3. Triple boot only: install Windows first, then return to TWRP.
   See the [Windows guide](https://github.com/Kumar-Jy/Windows-in-NABU-Without-PC/blob/main/guide/Installation.md).

4. Flash `arch-nabu-installer-*.zip` in TWRP: Install, select the zip, swipe.

5. Reboot > System. rEFInd shows Linux and Android; Windows appears if installed.

Installer actions:

- Format `linux` as ext4 and extract rootfs.
- Patch `boot` with DBKP + UEFI payload.
- Set up ESP with rEFInd and the UKI.
- Secure Boot: flash `uefi.img` once for WinPE.
- Keep stock boot as failure fallback, then flash patched boot.

Dual/triple boot uses `linux` for rootfs and `esp` for ESP.

### macOS one-click fastboot script

For an existing dual/triple-boot layout with `linux` and `esp` partitions, unzip
the installer, connect the tablet in Fastboot mode, then run:

```bash
chmod +x flash-nabu-macos.sh
./flash-nabu-macos.sh
```

The Chinese-language script saves the current Fastboot partition information
under `partition-backup-<timestamp>/`, asks for the Linux partition allocation
in GiB, checks that it matches the already-created partition and can hold the
image, and shows each flashing stage. It does not create a disk swap partition.
The installed image may use zram swap. If
`linux` and `esp` do not exist yet or need resizing, first boot a
partition-capable TWRP and run `partition` in its Advanced > Terminal, then
reboot to Fastboot and run the macOS script. Keep the backup directory outside
the tablet.

## Login

- User: `user`
- Password / sudo: `123456`
- Auto-login is enabled.

## Kernel updates

### Install the kernel from the Nabu package snapshot

New images include the `[nabu]` package index shipped with this repository.
Pacman checks Nabu packages against the SHA-256 hashes in that index. The
regular system update refreshes the Arch Linux ARM repositories. It uses the
same Nabu index until a reviewed snapshot is installed.

```bash
sudo pacman -Syu linux-nabu linux-nabu-headers
```
- after successfully booted into new kernel run this to cleanup older kernel

```bash
sudo nabu-kclean
```

### Custom / offline package

Use a package from [nabu-pkgs releases](https://github.com/Kumar-Jy/nabu-pkgs/releases/tag/repo)
or your own build. Verify the package against a trusted signature or SHA-256
before installing it with `pacman -U`.

```bash
sudo pacman -U linux-nabu-<version>-aarch64.pkg.tar.xz
sudo nabu-boot-repair
```

Preview cleanup with `sudo nabu-kclean --dry-run`.

If the tablet will not boot after an update, see [Troubleshooting](TROUBLESHOOTING.md).

### Build inputs

The installer workflow verifies the [official Arch Linux ARM rootfs signature](https://archlinuxarm.org/about/downloads)
before extracting the image. The workflow records the Nabu package index in
`.github/nabu.db` and explicit kernel versions in
`.github/scripts/nabu-kernels.sha256`. When refreshing these files, review the
upstream package changes and verify the index and package hashes against the
[Nabu release](https://github.com/Kumar-Jy/nabu-pkgs/releases/tag/repo). A
nightly build requires the expected SHA-256 of the ZIP as a workflow input.

## Credits

[Kumar-Jy](https://github.com/Kumar-Jy), [rodriguezst](https://github.com/rodriguezst),
[remtrik](https://github.com/remtrik), [map220v](https://github.com/map220v),
[Project Aloha](https://github.com/Project-Aloha),
[TwinbornPlate75](https://github.com/TwinbornPlate75), [timoxa0](https://github.com/timoxa0).
