#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# CachyOS ISO handling: mirror discovery, download, checksum verification,
# inspection (kernel and initramfs paths) and extraction with libarchive.

require_archive_tool() {
  need_cmd bsdtar libarchive
}

iso_size() {
  stat -c %s -- "$1"
}

remote_size() {
  local url=$1 size
  size=$(curl -fsIL -- "$url" 2>/dev/null |
    awk 'BEGIN {IGNORECASE = 1} /^content-length:/ {gsub(/\r/, "", $2); value = $2} END {print value}')
  printf '%s' "${size:-0}"
}

# Prints the URL of the newest ISO for an edition (desktop, handheld, cli, kde).
mirror_latest_iso() {
  local edition=${1:-desktop}
  local base=${MIRROR%/}
  local index dir name

  index=$(curl -fsSL "${base}/${edition}/") || return 1

  dir=$(printf '%s\n' "$index" |
    grep -oE 'href="[0-9]{6}/"' |
    sed 's/href="//; s|/"||' |
    sort -n |
    tail -n1)

  if [[ -n $dir ]]; then
    index=$(curl -fsSL "${base}/${edition}/${dir}/") || return 1
    name=$(printf '%s\n' "$index" |
      grep -oE 'href="[^"]+\.iso"' |
      sed 's/href="//; s/"//' |
      sort |
      tail -n1)
    [[ -n $name ]] || return 1
    printf '%s/%s/%s/%s\n' "$base" "$edition" "$dir" "$name"
    return 0
  fi

  # Some editions publish the ISO directly in the edition directory.
  name=$(printf '%s\n' "$index" |
    grep -oE 'href="[^"]+\.iso"' |
    sed 's/href="//; s/"//' |
    sort |
    tail -n1)
  [[ -n $name ]] || return 1
  printf '%s/%s/%s\n' "$base" "$edition" "$name"
}

iso_download() {
  local url=$1 dest=$2
  local -a curl_args=(
    -fL --progress-bar --retry 3 --retry-delay 2
    -o "$dest" "$url"
  )

  run install -d "$(dirname "$dest")"
  info "downloading $url"

  if ((DRY_RUN)); then
    run curl "${curl_args[@]}"
    return 0
  fi

  # Download to a partial file so an interrupted transfer is never mistaken
  # for a complete ISO.
  local part="$dest.part"
  curl_args=(-fL --progress-bar --retry 3 --retry-delay 2 -o "$part" "$url")
  if ! curl "${curl_args[@]}"; then
    rm -f "$part"
    die "download failed: $url"
  fi
  mv -f "$part" "$dest"
}

iso_sha256() {
  sha256sum -- "$1" | awk '{print $1}'
}

# iso_verify FILE ISO_URL - compares against the published .sha256 file.
iso_verify() {
  local file=$1 url=$2 expected actual
  expected=$(curl -fsSL "${url}.sha256" | awk 'NR == 1 {print $1}')
  [[ -n $expected ]] || die "could not download the checksum for $url"
  actual=$(iso_sha256 "$file")
  if [[ $expected != "$actual" ]]; then
    rm -f -- "$file"
    die "checksum mismatch for $url (expected $expected, got $actual); the download was deleted, retry or use another --mirror"
  fi
  success "checksum verified: $actual"
}

iso_member_exists() {
  grep -qxF -- "$1" <<<"${ISO_LISTING:-}"
}

# iso_inspect FILE - detects the archiso base directory, architecture,
# kernels, initramfs images and separate microcode images.
iso_inspect() {
  local file=$1
  ISO_FILE=$file
  ISO_LISTING=$(bsdtar -tf "$ISO_FILE" 2>/dev/null) ||
    die "cannot read $ISO_FILE with bsdtar (is it a valid ISO?)"

  ISO_BASEDIR=""
  ISO_ARCH=""
  local basedir arch kernel member
  local -a found=()

  # arch/boot/x86_64/vmlinuz-<kernel> (current archiso layout).
  while IFS=' ' read -r basedir arch kernel; do
    [[ -n $basedir && -n $kernel ]] || continue
    ISO_BASEDIR=$basedir
    ISO_ARCH=$arch
    found+=("$kernel")
  done < <(printf '%s\n' "$ISO_LISTING" |
    sed -nE 's|^([^/]+)/boot/([^/]+)/vmlinuz-(.+)$|\1 \2 \3|p')

  # arch/boot/vmlinuz-<kernel> (older archiso layout).
  if ((${#found[@]} == 0)); then
    while IFS=' ' read -r basedir kernel; do
      [[ -n $basedir && -n $kernel ]] || continue
      ISO_BASEDIR=$basedir
      ISO_ARCH=""
      found+=("$kernel")
    done < <(printf '%s\n' "$ISO_LISTING" |
      sed -nE 's|^([^/]+)/boot/vmlinuz-(.+)$|\1 \2|p')
  fi

  ((${#found[@]} > 0)) ||
    die "$ISO_FILE does not look like an archiso/CachyOS ISO (no vmlinuz under */boot/)"

  ISO_KERNELS=()
  declare -gA ISO_KERNEL_MEMBER=()
  declare -gA ISO_INITRAMFS=()
  declare -gA ISO_FALLBACK=()
  ISO_UCODES=()

  local -a sorted=()
  mapfile -t sorted < <(printf '%s\n' "${found[@]}" | LC_ALL=C sort -u)

  for kernel in "${sorted[@]}"; do
    if [[ -n $ISO_ARCH ]]; then
      member="$ISO_BASEDIR/boot/$ISO_ARCH/initramfs-$kernel.img"
    else
      member="$ISO_BASEDIR/boot/initramfs-$kernel.img"
    fi
    # A kernel without an initramfs is not bootable.
    iso_member_exists "$member" || continue

    if [[ -n $ISO_ARCH ]]; then
      ISO_KERNEL_MEMBER[$kernel]="$ISO_BASEDIR/boot/$ISO_ARCH/vmlinuz-$kernel"
      ISO_FALLBACK[$kernel]="$ISO_BASEDIR/boot/$ISO_ARCH/initramfs-$kernel-fallback.img"
    else
      ISO_KERNEL_MEMBER[$kernel]="$ISO_BASEDIR/boot/vmlinuz-$kernel"
      ISO_FALLBACK[$kernel]="$ISO_BASEDIR/boot/initramfs-$kernel-fallback.img"
    fi
    ISO_KERNELS+=("$kernel")
    ISO_INITRAMFS[$kernel]=$member
  done

  ((${#ISO_KERNELS[@]} > 0)) ||
    die "no bootable kernel/initramfs pair found in $ISO_FILE"

  # Microcode is normally embedded in the CachyOS initramfs. These files are
  # only used when --with-ucode is passed.
  local uc
  for uc in amd-ucode.img intel-ucode.img; do
    for member in "$ISO_BASEDIR/boot/$uc" "$ISO_BASEDIR/boot/$ISO_ARCH/$uc"; do
      [[ -n $ISO_ARCH || $member != *"//"* ]] || continue
      if iso_member_exists "$member"; then
        ISO_UCODES+=("$member")
        break
      fi
    done
  done

  debug "ISO base directory: $ISO_BASEDIR (arch: ${ISO_ARCH:-unknown})"
  debug "ISO kernels: ${ISO_KERNELS[*]}"
}

# iso_extract MEMBER DEST - stream one file out of the ISO.
iso_extract() {
  local member=$1 dest=$2 tmp
  if ((DRY_RUN)); then
    info "would extract $member to $dest"
    return 0
  fi
  install -d "$(dirname "$dest")"
  tmp=$(mktemp "$(dirname "$dest")/.extract.XXXXXX")
  if ! bsdtar -xOf "$ISO_FILE" "$member" >"$tmp"; then
    rm -f "$tmp"
    die "failed to extract $member from $ISO_FILE"
  fi
  mv -f "$tmp" "$dest"
}

check_store_space() {
  local bytes=$1
  local margin=$((64 * 1024 * 1024))
  if [[ ${STORE_AVAIL:-0} -gt 0 ]] && ((bytes + margin > STORE_AVAIL)); then
    die "not enough space on $STORE: need $(human_size $((bytes + margin))), available $(human_size "$STORE_AVAIL")"
  fi
}

resolve_iso() {
  local size url name source inspect_file

  if ((DOWNLOAD)); then
    # shellcheck disable=SC2153 # EDITION is a global from lib/state.sh
    url=$(mirror_latest_iso "$EDITION") ||
      die "cannot find a CachyOS '$EDITION' ISO on $MIRROR"
    ISO_URL=$url
    name=${url##*/}
    validate_iso_name "$name"
    ISO_BASENAME=$name
    ISO_REL="cachyos/$ISO_BASENAME"
    ISO_FILE="$STORE/$ISO_REL"

    if [[ -f $ISO_FILE ]] && ((!FORCE)); then
      info "using the ISO already present at $ISO_FILE"
      if ((!DRY_RUN)); then
        iso_verify "$ISO_FILE" "$url"
      fi
    else
      size=$(remote_size "$url")
      [[ ${size:-0} -gt 0 ]] && check_store_space "$size"
      iso_download "$url" "$ISO_FILE"
      if ((!DRY_RUN)); then
        iso_verify "$ISO_FILE" "$url"
      fi
    fi
  else
    [[ -n $ISO_SOURCE ]] || die "provide an ISO with --iso PATH, or use --download"
    source=$(realpath -m "$ISO_SOURCE")
    [[ -f $source ]] || die "ISO not found: $ISO_SOURCE"
    ISO_BASENAME=${source##*/}
    validate_iso_name "$ISO_BASENAME"
    ISO_REL="cachyos/$ISO_BASENAME"
    ISO_FILE="$STORE/$ISO_REL"

    if [[ $source != "$ISO_FILE" ]]; then
      size=$(iso_size "$source")
      check_store_space "$size"
      if [[ -e $ISO_FILE ]] && ((!FORCE)); then
        die "destination already exists: $ISO_FILE (use --force to overwrite)"
      fi
      run install -d "$(dirname "$ISO_FILE")"
      info "copying $(human_size "$size") from $source to $ISO_FILE"
      run cp -f -- "$source" "$ISO_FILE"
    fi
  fi

  if [[ -z ${TAG:-} ]]; then
    TAG=$(sanitize_name "${ISO_BASENAME%.iso}")
  fi
  validate_tag

  inspect_file=""
  if [[ ! -f $ISO_FILE ]] && ((DRY_RUN)); then
    if ((DOWNLOAD)); then
      # Nothing is downloaded in dry-run mode. Show the plan without inventing
      # kernels; the real entries are generated once the ISO exists.
      ISO_PLAN_ONLY=1
      ISO_BASEDIR=arch
      ISO_ARCH=x86_64
      ISO_KERNELS=()
      ISO_UCODES=()
      ISO_LISTING=""
      warn "dry-run: the ISO is not downloaded yet; showing the plan only"
      return 0
    fi
    if [[ -n $source && -f $source ]]; then
      inspect_file=$source
      info "dry-run: inspecting $source (it would be copied to $ISO_FILE)"
    fi
  fi

  [[ -n $inspect_file ]] || inspect_file=$ISO_FILE
  [[ -f $inspect_file ]] ||
    die "ISO not available: $ISO_FILE (download it first with: $PROJECT_NAME download --store $STORE)"
  ISO_INSPECT_FILE=$inspect_file

  size=$(iso_size "$inspect_file")
  if ((size >= 4294967296)); then
    die "the ISO is 4 GiB or larger and cannot be stored on FAT32"
  fi

  iso_inspect "$inspect_file"
}
