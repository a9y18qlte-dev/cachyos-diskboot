#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# EFI stub backend (UEFI only).
#
# The kernel is copied to the ESP as an .efi file and registered with
# efibootmgr. Only one initrd path can be passed, so microcode and initramfs are
# concatenated when --with-ucode is used.

_efistub_entry() {
  local kernel=$1 options=$2 label=$3
  local dir="\\EFI\\cachyos\\$TAG"
  local initrd="initramfs-$kernel.img"
  ((WITH_UCODE)) && initrd="initramfs-$kernel-combined.img"

  efi_create_entry "$label" "$ESP_DISK" "$ESP_PARTNUM" \
    "$dir\\vmlinuz-$kernel.efi" \
    "$options initrd=$dir\\$initrd"
}

loader_efistub_add() {
  ((${UEFI:-0})) || die "the EFI stub backend only works on UEFI systems"
  [[ -n ${ESP:-} ]] || die "the EFI stub backend needs a mounted ESP (use --esp)"
  [[ -n ${ESP_DISK:-} && -n ${ESP_PARTNUM:-} ]] ||
    die "cannot determine the ESP disk/partition number"

  local dir="$ESP/EFI/cachyos/$TAG" kernel
  run install -d "$dir"

  for kernel in "${ISO_KERNELS[@]}"; do
    iso_extract "${ISO_KERNEL_MEMBER[$kernel]}" "$dir/vmlinuz-$kernel.efi"
    if ((WITH_UCODE)); then
      stage_combined_initramfs "$dir" "$kernel"
    else
      iso_extract "${ISO_INITRAMFS[$kernel]}" "$dir/initramfs-$kernel.img"
    fi
    _efistub_entry "$kernel" "$CMDLINE" "CachyOS Live ISO ($TAG, $kernel)"
  done

  if ((LEGACY)); then
    _efistub_entry "${ISO_KERNELS[0]}" "$CMDLINE_LEGACY" \
      "CachyOS Live ISO ($TAG, legacy, nomodeset)"
  fi
}

loader_efistub_remove() {
  efi_delete_label_prefix "CachyOS Live ISO ($TAG"
  run rm -rf "$ESP/EFI/cachyos/$TAG"
}

loader_efistub_install() {
  need_cmd efibootmgr efibootmgr
}
