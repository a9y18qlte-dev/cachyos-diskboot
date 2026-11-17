#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# Shared entry helpers: marked blocks for text configs, kernel staging and
# UEFI NVRAM management.

block_begin() {
  printf '# BEGIN cachyos-diskboot: %s' "$1"
}

block_end() {
  printf '# END cachyos-diskboot: %s' "$1"
}

# remove_block FILE TAG - drops a previously written marked block.
remove_block() {
  local file=$1 tag=$2
  [[ -f $file ]] || return 0

  if ((DRY_RUN)); then
    info "would remove block '$tag' from $file"
    return 0
  fi

  local tmp
  tmp=$(mktemp)
  awk -v b="$(block_begin "$tag")" -v e="$(block_end "$tag")" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    !skip { print }
  ' "$file" >"$tmp"
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

# write_block FILE TAG CONTENT - replaces the block for TAG and appends it.
write_block() {
  local file=$1 tag=$2 content=$3

  if ((DRY_RUN)); then
    info "would update $file (block '$tag'):"
    printf '%s\n' "$content" | sed 's/^/    /' >&2
    return 0
  fi

  install -d "$(dirname "$file")"
  remove_block "$file" "$tag"

  {
    if [[ -s $file ]]; then
      printf '\n'
    fi
    printf '%s\n' "$(block_begin "$tag")"
    printf '%s\n' "$content"
    printf '%s\n' "$(block_end "$tag")"
  } >>"$file"
}

# stage_kernels_to DIR - extracts the kernel and initramfs from the ISO.
stage_kernels_to() {
  local dir=$1 kernel member
  run install -d "$dir"
  for kernel in "${ISO_KERNELS[@]}"; do
    stage_member "${ISO_KERNEL_MEMBER[$kernel]}" "$dir/vmlinuz-$kernel"
    stage_member "${ISO_INITRAMFS[$kernel]}" "$dir/initramfs-$kernel.img"
  done
  if ((WITH_UCODE)); then
    for member in "${ISO_UCODES[@]}"; do
      stage_member "$member" "$dir/${member##*/}"
    done
  fi
}

stage_member() {
  local member=$1 dest=$2
  if [[ -s $dest ]]; then
    debug "already staged: $dest"
    return 0
  fi
  iso_extract "$member" "$dest"
}

stage_kernels_on_esp() {
  STAGE_ESP="$ESP/cachyos/$TAG"
  stage_kernels_to "$STAGE_ESP"
}

stage_kernels_on_store() {
  STAGE_STORE="$STORE/cachyos/$TAG"
  stage_kernels_to "$STAGE_STORE"
}

# iso_path_to SUFFIX - path of an ISO member, with a leading slash, for GRUB.
iso_path_to() {
  if [[ -n ${ISO_ARCH:-} ]]; then
    printf '/%s/boot/%s/%s' "$ISO_BASEDIR" "$ISO_ARCH" "$1"
  else
    printf '/%s/boot/%s' "$ISO_BASEDIR" "$1"
  fi
}

# stage_combined_initramfs DIR KERNEL - microcode followed by the initramfs.
# Used by loaders that only accept one initrd path (rEFInd, EFI stub).
stage_combined_initramfs() {
  local dir=$1 kernel=$2
  local out="$dir/initramfs-$kernel-combined.img"
  [[ -s $out ]] && return 0

  if ((DRY_RUN)); then
    info "would combine microcode and initramfs into $out"
    return 0
  fi

  local tmp
  tmp=$(mktemp -d)
  local member
  local -a files=()
  for member in "${ISO_UCODES[@]}"; do
    iso_extract "$member" "$tmp/${member##*/}"
    files+=("$tmp/${member##*/}")
  done
  iso_extract "${ISO_INITRAMFS[$kernel]}" "$tmp/initramfs"
  files+=("$tmp/initramfs")
  cat "${files[@]}" >"$out"
  rm -rf "$tmp"
}

# efi_entries_with_prefix PREFIX - prints "bootnum<TAB>label" for matching labels.
efi_entries_with_prefix() {
  local prefix=$1
  command -v efibootmgr >/dev/null 2>&1 || return 0
  efibootmgr 2>/dev/null | awk -v p="$prefix" '
    /^Boot[0-9A-Fa-f]+/ {
      num = substr($1, 5)
      sub(/\*$/, "", num)
      line = $0
      sub(/^Boot[0-9A-Fa-f]+\*?[ \t]+/, "", line)
      if (index(line, p) == 1) print num "\t" line
    }'
}

efi_delete_label_prefix() {
  local prefix=$1
  [[ -n $prefix ]] || return 0

  local num label
  while IFS=$'\t' read -r num label; do
    [[ -n $num ]] || continue
    debug "deleting UEFI entry $num ($label)"
    run efibootmgr --quiet --delete-bootnum --bootnum "$num"
  done < <(efi_entries_with_prefix "$prefix")
}

# efi_create_entry LABEL DISK PART LOADER [OPTIONS]
efi_create_entry() {
  local label=$1 disk=$2 part=$3 loader=$4 options=${5:-}

  [[ -n $disk ]] || die "cannot determine the disk that holds the ESP"
  [[ -n $part ]] || die "cannot determine the ESP partition number"
  need_cmd efibootmgr efibootmgr

  efi_delete_label_prefix "$label"

  if [[ -n $options ]]; then
    run efibootmgr --create --disk "$disk" --part "$part" \
      --label "$label" --loader "$loader" --unicode "$options"
  else
    run efibootmgr --create --disk "$disk" --part "$part" \
      --label "$label" --loader "$loader" --unicode
  fi
}
