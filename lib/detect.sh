#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# System detection: firmware, ESP, the FAT partition that stores the ISO,
# free space and the boot loaders that are already installed.

detect_firmware() {
  UEFI=0
  if [[ -d /sys/firmware/efi ]]; then
    UEFI=1
  fi
}

detect_boot() {
  BOOT=${BOOT:-/boot}
  [[ -d $BOOT ]] || die "boot directory does not exist: $BOOT"
  BOOT=$(realpath -m "$BOOT")
}

mount_source() {
  findmnt -no SOURCE --target "$1" 2>/dev/null || true
}

mount_uuid() {
  findmnt -no UUID --target "$1" 2>/dev/null || true
}

mount_fstype() {
  findmnt -no FSTYPE --target "$1" 2>/dev/null || true
}

mount_avail() {
  df -B1 --output=avail "$1" 2>/dev/null | tail -n1 | tr -d '[:space:]'
}

partnum_of() {
  lsblk -no PARTN "$1" 2>/dev/null | head -n1 | tr -d '[:space:]'
}

parent_disk() {
  local dev=$1
  [[ -n $dev ]] || return 1
  lsblk -s -p -n -o PATH,TYPE "$dev" 2>/dev/null | awk '$2 == "disk" {print $1; exit}'
}

detect_esp() {
  local candidate
  if [[ -n ${ESP:-} ]]; then
    ESP=$(realpath -m "$ESP")
    [[ -d $ESP ]] || die "ESP path does not exist: $ESP"
    path_is_mountpoint "$ESP" || die "ESP is not a mountpoint: $ESP (mount it first)"
    is_vfat "$ESP" || die "ESP at $ESP is not FAT32/vfat"
    return 0
  fi

  ESP=""
  for candidate in /boot /boot/efi /efi; do
    if path_is_mountpoint "$candidate" && is_vfat "$candidate"; then
      ESP=$candidate
      return 0
    fi
  done
}

detect_esp_layout() {
  ESP_SRC=""
  ESP_UUID=""
  ESP_DISK=""
  ESP_PARTNUM=""
  ESP_AVAIL=""
  if [[ -n ${ESP:-} ]]; then
    ESP_SRC=$(mount_source "$ESP")
    ESP_UUID=$(mount_uuid "$ESP")
    [[ -n $ESP_UUID ]] || ESP_UUID=$(blkid -s UUID -o value "$ESP_SRC" 2>/dev/null || true)
    ESP_DISK=$(parent_disk "$ESP_SRC" || true)
    ESP_PARTNUM=$(partnum_of "$ESP_SRC")
    ESP_AVAIL=$(mount_avail "$ESP")
  fi
}

# The ISO store must be a mounted FAT32 filesystem. When --store is omitted the
# ESP is used, which is convenient for ESPs large enough to hold the ISO.
detect_store() {
  if [[ -z ${STORE:-} ]]; then
    [[ -n ${ESP:-} ]] || die "no ESP found and no --store given; mount a FAT32 partition and use --store PATH"
    STORE=$ESP
    info "no --store given; using the ESP at $STORE"
  fi

  STORE=$(realpath -m "$STORE")
  [[ -d $STORE ]] || die "store path does not exist: $STORE"
  path_is_mountpoint "$STORE" || die "store is not a mountpoint: $STORE (mount the FAT32 partition first)"

  STORE_FSTYPE=$(mount_fstype "$STORE")
  [[ $STORE_FSTYPE == vfat ]] ||
    die "store at $STORE is '${STORE_FSTYPE:-unknown}', not FAT32/vfat (UEFI loaders and Limine need FAT)"

  STORE_SRC=$(mount_source "$STORE")
  STORE_UUID=$(mount_uuid "$STORE")
  [[ -n $STORE_UUID ]] || STORE_UUID=$(blkid -s UUID -o value "$STORE_SRC" 2>/dev/null || true)
  [[ -n $STORE_UUID ]] || die "cannot determine the UUID of the store filesystem"
  STORE_DISK=$(parent_disk "$STORE_SRC" || true)
  STORE_PARTNUM=$(partnum_of "$STORE_SRC")
  STORE_AVAIL=$(mount_avail "$STORE")
  [[ -n $STORE_AVAIL ]] || STORE_AVAIL=0
}

detect_disk() {
  if [[ -z ${DISK:-} ]]; then
    DISK=$(parent_disk "$(mount_source "$BOOT")" || true)
    if [[ -z $DISK ]]; then
      DISK=$(parent_disk "$(mount_source /)" || true)
    fi
  fi
}

loader_available() {
  case $1 in
    systemd-boot)
      if ((${UEFI:-0})) && [[ -n ${ESP:-} ]]; then
        [[ -f $ESP/EFI/systemd/systemd-bootx64.efi ]] && return 0
      fi
      ;;
    grub)
      [[ -f $BOOT/grub/grub.cfg ]] && return 0
      command -v grub-mkconfig >/dev/null 2>&1 && return 0
      ;;
    limine)
      [[ -f $ESP/EFI/limine/BOOTX64.EFI ]] && return 0
      [[ -f $ESP/limine.conf ]] && return 0
      [[ -f $BOOT/limine.conf ]] && return 0
      command -v limine >/dev/null 2>&1 && return 0
      ;;
    refind)
      [[ -d $ESP/EFI/refind ]] && return 0
      command -v refind-install >/dev/null 2>&1 && return 0
      ;;
    efistub)
      ((${UEFI:-0})) && command -v efibootmgr >/dev/null 2>&1 && return 0
      ;;
  esac
  return 1
}

# Fills AVAILABLE_LOADERS with the loaders that can be used right now.
# The EFI stub is deliberately excluded: it has no menu or config file, so it is
# only used when the user asks for it explicitly (`add efistub`). Otherwise a
# plain `add` would create unexpected NVRAM entries on every UEFI system.
detect_loaders() {
  AVAILABLE_LOADERS=()
  local loader
  for loader in systemd-boot grub limine refind; do
    if loader_available "$loader"; then
      AVAILABLE_LOADERS+=("$loader")
    fi
  done
}

detect_system() {
  detect_firmware
  detect_boot
  detect_esp
  detect_esp_layout
  detect_store
  detect_disk
  detect_loaders
}

print_detection() {
  local firmware="BIOS"
  ((${UEFI:-0})) && firmware="UEFI"

  printf 'Firmware       : %s\n' "$firmware"
  printf 'Boot directory : %s\n' "${BOOT:-unknown}"
  printf 'ESP            : %s\n' "${ESP:-not found}"
  if [[ -n ${ESP:-} ]]; then
    printf 'ESP details    : %s, UUID %s, %s free\n' \
      "${ESP_SRC:-?}" "${ESP_UUID:-?}" "$(human_size "${ESP_AVAIL:-0}")"
  fi
  printf 'ISO store      : %s\n' "${STORE:-not set}"
  if [[ -n ${STORE:-} ]]; then
    printf 'Store details  : %s, UUID %s, %s free\n' \
      "${STORE_SRC:-?}" "${STORE_UUID:-?}" "$(human_size "${STORE_AVAIL:-0}")"
  fi
  [[ -n ${DISK:-} ]] && printf 'Disk           : %s\n' "$DISK"
  printf 'Loaders        : %s\n' "${AVAILABLE_LOADERS[*]:-none detected}"
  printf 'Archive tool   : %s\n' "$(command -v bsdtar 2>/dev/null || echo missing)"

  printf '\nMounted FAT32 partitions (candidates for --store):\n'
  if command -v findmnt >/dev/null 2>&1; then
    findmnt -rno TARGET,SOURCE,FSTYPE,SIZE,AVAIL | awk '$3 == "vfat"' | sed 's/^/  /' || true
  fi
}

list_fat_partitions() {
  lsblk -rno NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT 2>/dev/null | awk '$3 == "vfat"' | sed 's/^/  /'
}
