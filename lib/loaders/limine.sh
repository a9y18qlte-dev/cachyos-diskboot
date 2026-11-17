#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# Limine backend (UEFI and BIOS).
#
# Limine can read FAT but not ISO9660 images on disk, so the kernel and
# initramfs are extracted to the same FAT partition that stores the ISO. The
# volume is selected with uuid(<filesystem-uuid>), which Limine supports.

# FAT partition that holds the Limine configuration and its BIOS files.
# Limine reads its config from the partition it boots from; prefer the ESP when
# the system has one, otherwise use the ISO store.
limine_fat_partition() {
  if [[ -n ${ESP:-} ]]; then
    printf '%s' "$ESP"
  else
    printf '%s' "$STORE"
  fi
}

limine_conf_file() {
  local -a candidates=()
  local file

  if [[ -n ${ESP:-} ]]; then
    candidates+=("$ESP/limine.conf" "$ESP/EFI/limine/limine.conf")
  fi
  if [[ -n ${BOOT:-} ]]; then
    candidates+=("$BOOT/limine.conf" "$BOOT/limine/limine.conf")
  fi
  if [[ -n ${STORE:-} ]]; then
    candidates+=("$STORE/limine.conf")
  fi

  for file in "${candidates[@]}"; do
    if [[ -f $file ]]; then
      printf '%s' "$file"
      return 0
    fi
  done

  printf '%s/limine.conf' "$(limine_fat_partition)"
}

_limine_entry() {
  local kernel=$1 options=$2
  local base="uuid(${STORE_UUID}):/cachyos/$TAG"
  local member

  printf '/CachyOS Live ISO (%s, %s)\n' "$TAG" "$kernel"
  printf '    protocol: linux\n'
  printf '    path: %s/vmlinuz-%s\n' "$base" "$kernel"
  printf '    cmdline: %s\n' "$options"
  if ((WITH_UCODE)); then
    for member in "${ISO_UCODES[@]}"; do
      printf '    module_path: %s/%s\n' "$base" "${member##*/}"
    done
  fi
  printf '    module_path: %s/initramfs-%s.img\n' "$base" "$kernel"
}

loader_limine_add() {
  stage_kernels_on_store

  local conf content="" kernel
  conf=$(limine_conf_file)

  if [[ ! -f $conf ]]; then
    printf 'timeout: %s\ndefault_entry: 1\n' "$TIMEOUT" | write_file "$conf"
  fi

  for kernel in "${ISO_KERNELS[@]}"; do
    content+=$(_limine_entry "$kernel" "$CMDLINE")$'\n'
  done
  if ((LEGACY)); then
    content+=$(_limine_entry "${ISO_KERNELS[0]}" "$CMDLINE_LEGACY")$'\n'
  fi

  write_block "$conf" "$TAG" "$content"
}

loader_limine_remove() {
  local conf
  conf=$(limine_conf_file)
  remove_block "$conf" "$TAG"
}

loader_limine_install() {
  local share=${LIMINE_SHARE_DIR:-/usr/share/limine}
  local fat
  fat=$(limine_fat_partition)

  if ((${UEFI:-0})); then
    [[ -n ${ESP:-} ]] || die "UEFI Limine needs a mounted ESP (use --esp)"
    [[ -f $share/BOOTX64.EFI ]] ||
      die "missing $share/BOOTX64.EFI; reinstall the limine package"
    run install -d "$ESP/EFI/limine"
    run install -Dm644 "$share/BOOTX64.EFI" "$ESP/EFI/limine/BOOTX64.EFI"
    efi_create_entry "${LOADER_ID:-Arch} Limine" "$ESP_DISK" "$ESP_PARTNUM" \
      '\EFI\limine\BOOTX64.EFI'
  else
    [[ -f $share/limine-bios.sys ]] ||
      die "missing $share/limine-bios.sys; reinstall the limine package"
    [[ -n ${DISK:-} ]] || die "cannot determine the disk for 'limine bios-install' (use --disk)"
    run install -Dm644 "$share/limine-bios.sys" "$fat/limine-bios.sys"
    run limine bios-install "$DISK"
  fi
}
