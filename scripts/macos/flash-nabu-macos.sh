#!/usr/bin/env bash

# macOS fastboot installer for Xiaomi Pad 5 (nabu).
# Run this script from the extracted installer directory.

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
if [[ -d "$SCRIPT_DIR/images" ]]; then
  ROOT_DIR="$SCRIPT_DIR"
else
  ROOT_DIR="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
fi
IMAGES_DIR="$ROOT_DIR/images"

ROOTFS="$IMAGES_DIR/rootfs.img"
ESP="$IMAGES_DIR/esp.img"
UEFI="$ROOT_DIR/DBKP/uefi.img"

RED=$'\033[31m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
BLUE=$'\033[34m'
RESET=$'\033[0m'

step() {
  printf '\n%b[%s%%] %s%b\n' "$BLUE" "$1" "$2" "$RESET"
}

fail() {
  printf '\n%b错误：%s%b\n' "$RED" "$1" "$RESET" >&2
  exit 1
}

require_file() {
  [[ -f "$1" ]] || fail "找不到文件：$1。请在解压后的完整安装包目录中运行脚本。"
}

require_file "$ROOTFS"
require_file "$ESP"
require_file "$UEFI"

command -v fastboot >/dev/null 2>&1 || fail "未找到 fastboot。请安装 Android Platform Tools，并确保 fastboot 已加入 PATH。"

printf '%b\n' "=============================================="
printf '%b小米平板 5（nabu）macOS 一键刷入工具%b\n' "$GREEN" "$RESET"
printf '%b本脚本用于已有 linux + esp 分区的双系统/三系统设备。%b\n' "$YELLOW" "$RESET"
printf '刷入过程会覆盖 linux、esp 和 boot 分区中的现有内容。\n'
printf '建议先在 Android / Windows 中完成重要数据备份。\n'

step 5 "检查设备连接与型号"
DEVICE_INFO="$(fastboot getvar product 2>&1 || true)"
printf '%s\n' "$DEVICE_INFO"
[[ "$DEVICE_INFO" == *nabu* ]] || fail "未能确认设备型号为 nabu。请确认平板处于 Fastboot 模式且 USB 连接正常。"

step 12 "备份当前分区信息"
BACKUP_DIR="$ROOT_DIR/partition-backup-$(date '+%Y%m%d-%H%M%S')"
mkdir -p "$BACKUP_DIR"
fastboot getvar all >"$BACKUP_DIR/fastboot-getvar-all.txt" 2>&1 || true
fastboot getvar partition-size:linux >"$BACKUP_DIR/linux-size.txt" 2>&1 || true
fastboot getvar partition-size:esp >"$BACKUP_DIR/esp-size.txt" 2>&1 || true
fastboot getvar partition-size:userdata >"$BACKUP_DIR/userdata-size.txt" 2>&1 || true
fastboot getvar partition-size:cust >"$BACKUP_DIR/cust-size.txt" 2>&1 || true
grep -i 'partition' "$BACKUP_DIR/fastboot-getvar-all.txt" >"$BACKUP_DIR/partition-list.txt" || true
cat >"$BACKUP_DIR/README.txt" <<EOF
小米平板 5（nabu）刷机前分区信息备份
生成时间：$(date '+%Y-%m-%d %H:%M:%S %z')

文件说明：
- fastboot-getvar-all.txt：设备 bootloader 返回的变量及分区信息
- partition-list.txt：从设备返回信息中提取的分区条目
- *-size.txt：刷机前主要分区大小

此备份用于记录原分区布局，便于检查和手动恢复分区配置。
它不是完整 GPT 镜像，也不能单独恢复分区内的数据。
刷机前请将整个备份目录复制到平板以外的位置。
EOF
printf '分区信息已保存至：%s\n' "$BACKUP_DIR"
printf '关键分区信息如下：\n'
cat "$BACKUP_DIR/linux-size.txt" "$BACKUP_DIR/esp-size.txt" "$BACKUP_DIR/userdata-size.txt" "$BACKUP_DIR/cust-size.txt"

step 20 "检查分区布局"
LINUX_INFO="$(fastboot getvar partition-size:linux 2>&1 || true)"
ESP_INFO="$(fastboot getvar partition-size:esp 2>&1 || true)"
if [[ "$LINUX_INFO" != *partition-size:linux:* || "$ESP_INFO" != *partition-size:esp:* ]]; then
  fail "设备上没有检测到 linux + esp 分区。请先启动支持分区的 TWRP，在“高级 > 终端”运行 partition 创建分区，然后重启回 Fastboot 再运行本脚本。"
fi

hex_to_bytes() {
  local value
  value="$(printf '%s\n' "$1" | sed -nE 's/.*partition-size:[^:]+:[[:space:]]*(0x[[:xdigit:]]+).*/\1/p' | head -n 1)"
  [[ -n "$value" ]] || return 1
  printf '%d' "$value"
}

LINUX_BYTES="$(hex_to_bytes "$LINUX_INFO")" || fail "无法读取 linux 分区大小。备份信息已保存在 $BACKUP_DIR。"
ESP_BYTES="$(hex_to_bytes "$ESP_INFO")" || fail "无法读取 esp 分区大小。备份信息已保存在 $BACKUP_DIR。"
ROOTFS_BYTES="$(stat -f '%z' "$ROOTFS")"
ESP_IMAGE_BYTES="$(stat -f '%z' "$ESP")"

printf '当前 linux 分区：%.1f GiB\n' "$(awk -v bytes="$LINUX_BYTES" 'BEGIN { print bytes / 1073741824 }')"
printf '当前 esp 分区：%.1f GiB\n' "$(awk -v bytes="$ESP_BYTES" 'BEGIN { print bytes / 1073741824 }')"
printf 'rootfs 镜像文件：%.1f GiB（刷入需要的分区容量至少为此值）\n' "$(awk -v bytes="$ROOTFS_BYTES" 'BEGIN { print bytes / 1073741824 }')"

step 28 "输入你分配给 Linux 的分区大小"
while true; do
  read -r -p "请输入计划分配给 Linux 的大小（GiB，例如 24）：" LINUX_GIB
  if [[ "$LINUX_GIB" =~ ^[1-9][0-9]*$ ]]; then
    break
  fi
  printf '%b请输入正整数 GiB，例如 24。%b\n' "$YELLOW" "$RESET"
done
REQUESTED_BYTES=$((LINUX_GIB * 1073741824))
if (( REQUESTED_BYTES > LINUX_BYTES )); then
  fail "当前 linux 分区小于你输入的 ${LINUX_GIB} GiB。请先在 TWRP 中重新分配分区。备份目录：$BACKUP_DIR"
fi
if (( REQUESTED_BYTES < ROOTFS_BYTES )); then
  MINIMUM_GIB=$(( (ROOTFS_BYTES + 1073741823) / 1073741824 ))
  fail "你输入的 ${LINUX_GIB} GiB 小于 rootfs.img 文件容量。请至少分配 ${MINIMUM_GIB} GiB 给 Linux。备份目录：$BACKUP_DIR"
fi
SIZE_DIFFERENCE=$(( LINUX_BYTES - REQUESTED_BYTES ))
if (( SIZE_DIFFERENCE > 536870912 )); then
  fail "你输入的 ${LINUX_GIB} GiB 与设备当前 linux 分区容量不一致。此脚本不会调整分区，请先在 TWRP 中按目标容量重新分配，再重试。备份目录：$BACKUP_DIR"
fi
if (( LINUX_BYTES < ROOTFS_BYTES )); then
  fail "当前 linux 分区空间不足以容纳 rootfs.img。请在 TWRP 中将 linux 分区调大后重试。备份目录：$BACKUP_DIR"
fi
if (( ESP_BYTES < ESP_IMAGE_BYTES )); then
  fail "当前 esp 分区空间不足以容纳 esp.img。请先检查 TWRP 分区布局。备份目录：$BACKUP_DIR"
fi
printf '确认：linux 分区已存在，容量 %.1f GiB，与输入的 %s GiB 相符并满足镜像要求。\n' \
  "$(awk -v bytes="$LINUX_BYTES" 'BEGIN { print bytes / 1073741824 }')" "$LINUX_GIB"
printf '本流程不创建 swap 分区。\n'

step 35 "最终确认"
printf '%b即将刷入设备：%b\n' "$YELLOW" "$RESET"
printf '  boot_ab  ← %s\n' "$UEFI"
printf '  linux    ← %s\n' "$ROOTFS"
printf '  esp      ← %s\n' "$ESP"
printf '分区备份：%s\n' "$BACKUP_DIR"
read -r -p "确认继续并覆盖上述分区？输入大写 YES 继续：" CONFIRM
[[ "$CONFIRM" == "YES" ]] || fail "用户取消，设备未开始刷写。分区信息备份仍保留在 $BACKUP_DIR。"

run_fastboot() {
  local description="$1"
  shift
  printf '\n%b%s%b\n' "$BLUE" "$description" "$RESET"
  "$@" 2>&1 | while IFS= read -r line; do
    printf '  %s\n' "$line"
  done
}

step 42 "刷入 UEFI 启动镜像（boot_ab）"
run_fastboot "fastboot flash boot_ab" fastboot flash boot_ab "$UEFI" || fail "UEFI 镜像刷入失败。设备保持在 Fastboot 模式，请保留分区备份目录后排查。"

step 55 "清理目标分区"
run_fastboot "清理 linux 分区" fastboot erase linux || fail "清理 linux 分区失败。"
run_fastboot "清理 esp 分区" fastboot erase esp || fail "清理 esp 分区失败。"

step 68 "刷入 Linux 系统镜像"
run_fastboot "fastboot flash linux" fastboot flash linux "$ROOTFS" || fail "Linux 镜像刷入失败。"

step 88 "刷入 EFI 启动文件"
run_fastboot "fastboot flash esp" fastboot flash esp "$ESP" || fail "ESP 镜像刷入失败。"

step 96 "重启设备"
run_fastboot "fastboot reboot" fastboot reboot || fail "刷入完成，但设备重启命令失败。请手动重启。"

printf '\n%b刷入完成，设备正在重启。%b\n' "$GREEN" "$RESET"
printf '分区信息备份保存在：%s\n' "$BACKUP_DIR"
printf '整个过程未创建 swap 分区。\n'
