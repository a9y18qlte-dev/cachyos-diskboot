#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# systemd-boot backend.
#
# systemd-boot only reads the ESP (and an optional XBOOTLDR partition), so the
# kernel and initramfs are extracted to $ESP/cachyos/<tag>/. The ISO itself may
# live on a different FAT32 partition: archiso mounts it through img_dev/img_loop.

_systemd_boot_entry() {
  local file=$1 kernel=$2 suffix=$3 options=$4
  local rel=${STAGE_ESP#"$ESP"}
  local ucode

  {
    printf 'title   CachyOS Live ISO (%s' "$TAG"
    [[ -n $suffix ]] && printf ', %s' "$suffix"
    printf ')\n'
    printf 'linux   %s/vmlinuz-%s\n' "$rel" "$kernel"
    if ((WITH_UCODE)); then
      for ucode in "${ISO_UCODES[@]}"; do
        printf 'initrd  %s/%s\n' "$rel" "${ucode##*/}"
      done
    fi
    printf 'initrd  %s/initramfs-%s.img\n' "$rel" "$kernel"
    printf 'options %s\n' "$options"
  } | write_file "$file"
}

loader_systemd_boot_add() {
  ((${UEFI:-0})) || die "systemd-boot only works on UEFI systems"
  [[ -n ${ESP:-} ]] || die "systemd-boot needs a mounted ESP (use --esp)"

  stage_kernels_on_esp
  run install -d "$ESP/loader/entries"

  local kernel entry
  for kernel in "${ISO_KERNELS[@]}"; do
    entry="$ESP/loader/entries/cachyos-$TAG-$kernel.conf"
    _systemd_boot_entry "$entry" "$kernel" "" "$CMDLINE"
  done

  if ((LEGACY)); then
    entry="$ESP/loader/entries/cachyos-$TAG-legacy.conf"
    _systemd_boot_entry "$entry" "${ISO_KERNELS[0]}" "legacy, nomodeset" "$CMDLINE_LEGACY"
  fi
}

loader_systemd_boot_remove() {
  run rm -f "$ESP"/loader/entries/cachyos-"$TAG"-*.conf
}

loader_systemd_boot_install() {
  need_cmd bootctl systemd
  ((${UEFI:-0})) || die "systemd-boot only works on UEFI systems"
  [[ -n ${ESP:-} ]] || die "systemd-boot needs a mounted ESP (use --esp)"
  run bootctl --esp-path="$ESP" install
}
