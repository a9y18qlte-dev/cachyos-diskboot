#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# rEFInd backend (UEFI only).
#
# rEFInd reads FAT through its own driver, but the kernel is still staged on the
# ESP so the entry keeps working even if the ISO partition is not readable by
# the firmware. The ISO itself is located by archiso through img_dev/img_loop.

_refind_entry() {
  local kernel=$1 options=$2
  local rel="/cachyos/$TAG"
  local initrd="initramfs-$kernel.img"
  ((WITH_UCODE)) && initrd="initramfs-$kernel-combined.img"

  printf 'menuentry "CachyOS Live ISO (%s, %s)" {\n' "$TAG" "$kernel"
  printf '    icon /EFI/refind/icons/os_arch.png\n'
  printf '    loader %s/vmlinuz-%s\n' "$rel" "$kernel"
  printf '    initrd %s/%s\n' "$rel" "$initrd"
  printf '    options "%s"\n' "$options"
  printf '    graphics on\n'
  printf '}\n'
}

loader_refind_add() {
  ((${UEFI:-0})) || die "rEFInd only works on UEFI systems"
  [[ -n ${ESP:-} ]] || die "rEFInd needs a mounted ESP (use --esp)"
  [[ -d $ESP/EFI/refind ]] ||
    die "rEFInd is not installed on $ESP; use --install-loader or install the refind package"

  stage_kernels_on_esp
  if ((WITH_UCODE)); then
    local kernel
    for kernel in "${ISO_KERNELS[@]}"; do
      stage_combined_initramfs "$STAGE_ESP" "$kernel"
    done
  fi

  local conf="$ESP/EFI/refind/refind.conf" content="" kernel
  for kernel in "${ISO_KERNELS[@]}"; do
    content+=$(_refind_entry "$kernel" "$CMDLINE")$'\n'
  done
  if ((LEGACY)); then
    content+=$(_refind_entry "${ISO_KERNELS[0]}" "$CMDLINE_LEGACY")$'\n'
  fi

  write_block "$conf" "$TAG" "$content"
}

loader_refind_remove() {
  remove_block "$ESP/EFI/refind/refind.conf" "$TAG"
}

loader_refind_install() {
  need_cmd refind-install refind
  ((${UEFI:-0})) || die "rEFInd only works on UEFI systems"
  [[ -n ${ESP:-} ]] || die "rEFInd needs a mounted ESP (use --esp)"
  run refind-install --yes
}
