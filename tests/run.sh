#!/usr/bin/env bash
# shellcheck disable=SC2034 # fixtures set globals read by the sourced libraries
#
# Hermetic test suite. It builds a fake archiso/CachyOS ISO (a tar with the same
# internal layout), fakes the boot loader tools and writes to temporary
# directories. No root, Arch install or real ISO required.
#
set -Eeuo pipefail

ROOT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null 2>&1 && pwd)
NO_COLOR=1
export NO_COLOR

# shellcheck source=lib/common.sh
source "$ROOT_DIR/lib/common.sh"
# shellcheck source=lib/detect.sh
source "$ROOT_DIR/lib/detect.sh"
# shellcheck source=lib/iso.sh
source "$ROOT_DIR/lib/iso.sh"
# shellcheck source=lib/cmdline.sh
source "$ROOT_DIR/lib/cmdline.sh"
# shellcheck source=lib/entries.sh
source "$ROOT_DIR/lib/entries.sh"
# shellcheck source=lib/state.sh
source "$ROOT_DIR/lib/state.sh"
# shellcheck source=lib/loaders/systemd-boot.sh
source "$ROOT_DIR/lib/loaders/systemd-boot.sh"
# shellcheck source=lib/loaders/grub.sh
source "$ROOT_DIR/lib/loaders/grub.sh"
# shellcheck source=lib/loaders/limine.sh
source "$ROOT_DIR/lib/loaders/limine.sh"
# shellcheck source=lib/loaders/refind.sh
source "$ROOT_DIR/lib/loaders/refind.sh"
# shellcheck source=lib/loaders/efistub.sh
source "$ROOT_DIR/lib/loaders/efistub.sh"

TMP=$(mktemp -d)
trap 'rm -rf "${TMP:?}"' EXIT

FAKEBIN="$TMP/bin"
mkdir -p "$FAKEBIN"
for cmd in bootctl grub-install grub-mkconfig refind-install limine; do
  printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKEBIN/$cmd"
  chmod +x "$FAKEBIN/$cmd"
done

EFI_LOG="$TMP/efibootmgr.log"
export EFI_LOG
cat >"$FAKEBIN/efibootmgr" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${EFI_LOG:?}"
exit 0
EOF
chmod +x "$FAKEBIN/efibootmgr"
PATH="$FAKEBIN:$PATH"
export PATH

PASS=0
FAIL=0

ok() {
  PASS=$((PASS + 1))
  printf 'ok   - %s\n' "$1"
}

not_ok() {
  FAIL=$((FAIL + 1))
  printf 'FAIL - %s\n' "$1"
}

assert_eq() {
  local name=$1 expected=$2 actual=$3
  if [[ $actual == "$expected" ]]; then
    ok "$name"
  else
    not_ok "$name (expected '$expected', got '$actual')"
  fi
}

assert_contains() {
  local name=$1 needle=$2 file=$3
  if grep -qF -- "$needle" "$file"; then
    ok "$name"
  else
    not_ok "$name (missing '$needle' in $file)"
  fi
}

assert_not_contains() {
  local name=$1 needle=$2 file=$3
  if grep -qF -- "$needle" "$file" 2>/dev/null; then
    not_ok "$name (unexpected '$needle' in $file)"
  else
    ok "$name"
  fi
}

assert_string_contains() {
  local name=$1 needle=$2 haystack=$3
  if [[ $haystack == *"$needle"* ]]; then
    ok "$name"
  else
    not_ok "$name (missing '$needle' in '$haystack')"
  fi
}

assert_file() {
  local name=$1 file=$2
  if [[ -f $file ]]; then
    ok "$name"
  else
    not_ok "$name (missing $file)"
  fi
}

assert_no_file() {
  local name=$1 file=$2
  if [[ ! -e $file ]]; then
    ok "$name"
  else
    not_ok "$name (unexpected $file)"
  fi
}

# --- fake ISO ---------------------------------------------------------------

ISO_SRC="$TMP/isoroot"
mkdir -p "$ISO_SRC/arch/boot/x86_64"
printf 'KERNEL-CACHYOS' >"$ISO_SRC/arch/boot/x86_64/vmlinuz-linux-cachyos"
printf 'INITRD-CACHYOS' >"$ISO_SRC/arch/boot/x86_64/initramfs-linux-cachyos.img"
printf 'FALLBACK-CACHYOS' >"$ISO_SRC/arch/boot/x86_64/initramfs-linux-cachyos-fallback.img"
printf 'KERNEL-LTS' >"$ISO_SRC/arch/boot/x86_64/vmlinuz-linux-cachyos-lts"
printf 'INITRD-LTS' >"$ISO_SRC/arch/boot/x86_64/initramfs-linux-cachyos-lts.img"
printf 'AMD-UCODE' >"$ISO_SRC/arch/boot/amd-ucode.img"
( cd "$ISO_SRC" && bsdtar -cf "$TMP/fake.iso" arch )

# --- pure helpers -----------------------------------------------------------

assert_eq "sanitize_name builds a safe tag" \
  "cachyos-desktop-linux-260809" \
  "$(sanitize_name 'CachyOS Desktop Linux 260809')"

if (validate_iso_name "cachyos-desktop-linux-260809.iso") 2>/dev/null; then
  ok "validate_iso_name accepts a normal release name"
else
  not_ok "validate_iso_name accepts a normal release name"
fi

if (validate_iso_name "bad name.iso") 2>/dev/null; then
  not_ok "validate_iso_name rejects spaces"
else
  ok "validate_iso_name rejects spaces"
fi

# --- ISO inspection ---------------------------------------------------------

iso_inspect "$TMP/fake.iso"
assert_eq "iso_inspect finds the archiso base directory" "arch" "$ISO_BASEDIR"
assert_eq "iso_inspect finds the architecture" "x86_64" "$ISO_ARCH"
assert_eq "iso_inspect finds both kernels" \
  "linux-cachyos linux-cachyos-lts" "${ISO_KERNELS[*]}"
assert_eq "iso_inspect maps the initramfs" \
  "arch/boot/x86_64/initramfs-linux-cachyos.img" \
  "${ISO_INITRAMFS[linux-cachyos]}"
assert_eq "iso_inspect finds the fallback initramfs" \
  "arch/boot/x86_64/initramfs-linux-cachyos-fallback.img" \
  "${ISO_FALLBACK[linux-cachyos]}"
assert_eq "iso_inspect finds the microcode image" \
  "arch/boot/amd-ucode.img" "${ISO_UCODES[*]}"
assert_eq "iso_path_to builds a GRUB path" \
  "/arch/boot/x86_64/vmlinuz-linux-cachyos" \
  "$(iso_path_to vmlinuz-linux-cachyos)"

# --- command line -----------------------------------------------------------

ISO_BASEDIR=arch
STORE_UUID="AAAA-BBBB"
ISO_REL="cachyos/test.iso"
COW_SIZE=10G
COPYTORAM=1
EXTRA_KERNEL_PARAMS=""
DEFAULT_KERNEL_PARAMS="module_blacklist=pcspkr i915.modeset=1 amdgpu.modeset=1 nvme_load=yes"
LEGACY_KERNEL_PARAMS="module_blacklist=nvidia,nvidia_modeset,nvidia_uvm,nvidia_drm nomodeset nvme_load=yes"
build_iso_cmdline
assert_string_contains "cmdline sets the archiso base directory" \
  "archisobasedir=arch" "$CMDLINE"
assert_string_contains "cmdline points img_dev at the store UUID" \
  "img_dev=UUID=AAAA-BBBB" "$CMDLINE"
assert_string_contains "cmdline points img_loop at the ISO" \
  "img_loop=/cachyos/test.iso" "$CMDLINE"
assert_string_contains "cmdline sets the overlay size" "cow_spacesize=10G" "$CMDLINE"
assert_string_contains "cmdline copies to RAM" "copytoram=auto" "$CMDLINE"
assert_string_contains "cmdline keeps the official CachyOS parameters" \
  "module_blacklist=pcspkr i915.modeset=1 amdgpu.modeset=1 nvme_load=yes" "$CMDLINE"
assert_string_contains "legacy cmdline adds nomodeset" "nomodeset" "$CMDLINE_LEGACY"
assert_string_contains "legacy cmdline blacklists the NVIDIA modules" \
  "module_blacklist=nvidia,nvidia_modeset,nvidia_uvm,nvidia_drm" "$CMDLINE_LEGACY"
assert_string_contains "legacy cmdline keeps the ISO parameters" \
  "img_dev=UUID=AAAA-BBBB" "$CMDLINE_LEGACY"

COPYTORAM=0
build_iso_cmdline
if [[ $CMDLINE == *copytoram* ]]; then
  not_ok "--no-copytoram removes copytoram"
else
  ok "--no-copytoram removes copytoram"
fi
COPYTORAM=1

# --- shared state for the loader tests --------------------------------------

prepare_state() {
  rm -rf "${TMP:?}/esp" "${TMP:?}/store" "${TMP:?}/boot"
  mkdir -p "$TMP/esp" "$TMP/store" "$TMP/boot"
  ESP="$TMP/esp"
  STORE="$TMP/store"
  BOOT="$TMP/boot"
  STORE_UUID="AAAA-BBBB"
  TAG="test-iso"
  ISO_BASEDIR=arch
  ISO_ARCH=x86_64
  ISO_KERNELS=(linux-cachyos linux-cachyos-lts)
  declare -gA ISO_KERNEL_MEMBER=(
    ["linux-cachyos"]="arch/boot/x86_64/vmlinuz-linux-cachyos"
    ["linux-cachyos-lts"]="arch/boot/x86_64/vmlinuz-linux-cachyos-lts"
  )
  declare -gA ISO_INITRAMFS=(
    ["linux-cachyos"]="arch/boot/x86_64/initramfs-linux-cachyos.img"
    ["linux-cachyos-lts"]="arch/boot/x86_64/initramfs-linux-cachyos-lts.img"
  )
  declare -gA ISO_FALLBACK=(
    ["linux-cachyos"]="arch/boot/x86_64/initramfs-linux-cachyos-fallback.img"
    ["linux-cachyos-lts"]="arch/boot/x86_64/initramfs-linux-cachyos-lts-fallback.img"
  )
  ISO_UCODES=(arch/boot/amd-ucode.img)
  ISO_REL="cachyos/test.iso"
  CMDLINE="archisobasedir=arch img_dev=UUID=AAAA-BBBB img_loop=/cachyos/test.iso cow_spacesize=10G copytoram=auto"
  CMDLINE_LEGACY="$CMDLINE nomodeset"
  TIMEOUT=5
  WITH_UCODE=0
  LEGACY=0
  GRUB_REGENERATE=0
  UEFI=1
  ESP_DISK=/dev/fake
  ESP_PARTNUM=1
  DRY_RUN=0
  STAGE_ESP=""
  STAGE_STORE=""
  ISO_FILE="$TMP/fake.iso"
}

# --- systemd-boot -----------------------------------------------------------

prepare_state
loader_systemd_boot_add

assert_file "systemd-boot creates a main entry" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
assert_file "systemd-boot creates an entry per kernel" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos-lts.conf"
assert_contains "systemd-boot entry uses the ESP path" \
  "linux   /cachyos/test-iso/vmlinuz-linux-cachyos" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
assert_contains "systemd-boot entry loads the initramfs" \
  "initrd  /cachyos/test-iso/initramfs-linux-cachyos.img" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
assert_contains "systemd-boot entry passes the ISO cmdline" \
  "options $CMDLINE" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
assert_file "systemd-boot stages the kernel on the ESP" \
  "$ESP/cachyos/test-iso/vmlinuz-linux-cachyos"
assert_eq "staged kernel content matches the ISO" \
  "KERNEL-CACHYOS" "$(cat "$ESP/cachyos/test-iso/vmlinuz-linux-cachyos")"

loader_systemd_boot_add
assert_eq "systemd-boot entries are idempotent" "2" \
  "$(find "$ESP/loader/entries" -name 'cachyos-test-iso-*' | wc -l)"

LEGACY=1
loader_systemd_boot_add
assert_file "systemd-boot creates a legacy entry" \
  "$ESP/loader/entries/cachyos-test-iso-legacy.conf"
assert_contains "legacy entry adds nomodeset" "nomodeset" \
  "$ESP/loader/entries/cachyos-test-iso-legacy.conf"
LEGACY=0

WITH_UCODE=1
loader_systemd_boot_add
assert_contains "systemd-boot can load separate microcode" \
  "initrd  /cachyos/test-iso/amd-ucode.img" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
WITH_UCODE=0

loader_systemd_boot_remove
assert_no_file "systemd-boot removes its entries" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"

# --- GRUB -------------------------------------------------------------------

prepare_state
GRUB_CUSTOM_FILE="$TMP/grub.d/40_cachyos_iso"
loader_grub_add

assert_file "GRUB creates the grub.d fragment" "$GRUB_CUSTOM_FILE"
# shellcheck disable=SC2016 # asserting literal GRUB syntax
assert_contains "GRUB fragment keeps the exec header" 'exec tail -n +3 "$0"' "$GRUB_CUSTOM_FILE"
assert_contains "GRUB roots on the ISO partition" \
  "search --no-floppy --set=root --fs-uuid AAAA-BBBB" "$GRUB_CUSTOM_FILE"
# shellcheck disable=SC2016 # asserting literal GRUB syntax
assert_contains "GRUB loop-mounts the ISO" 'loopback loop $isofile' "$GRUB_CUSTOM_FILE"
assert_contains "GRUB sets the ISO path" 'set isofile="/cachyos/test.iso"' "$GRUB_CUSTOM_FILE"
assert_contains "GRUB reads the kernel inside the ISO" \
  "linux (loop)/arch/boot/x86_64/vmlinuz-linux-cachyos" "$GRUB_CUSTOM_FILE"
assert_contains "GRUB reads the initramfs inside the ISO" \
  "initrd (loop)/arch/boot/x86_64/initramfs-linux-cachyos.img" "$GRUB_CUSTOM_FILE"

loader_grub_add
assert_eq "GRUB block is idempotent" "1" \
  "$(grep -c 'BEGIN cachyos-diskboot: test-iso' "$GRUB_CUSTOM_FILE")"

loader_grub_remove
assert_not_contains "GRUB removes its block" \
  "BEGIN cachyos-diskboot: test-iso" "$GRUB_CUSTOM_FILE"

# --- Limine -----------------------------------------------------------------

prepare_state
loader_limine_add

assert_file "Limine writes limine.conf on the FAT partition" "$ESP/limine.conf"
assert_contains "Limine uses the uuid() volume" \
  "path: uuid(AAAA-BBBB):/cachyos/test-iso/vmlinuz-linux-cachyos" "$ESP/limine.conf"
assert_contains "Limine loads the initramfs as a module" \
  "module_path: uuid(AAAA-BBBB):/cachyos/test-iso/initramfs-linux-cachyos.img" "$ESP/limine.conf"
assert_contains "Limine passes the ISO cmdline" \
  "cmdline: $CMDLINE" "$ESP/limine.conf"
assert_file "Limine stages the kernel on the FAT store" \
  "$STORE/cachyos/test-iso/vmlinuz-linux-cachyos"

loader_limine_add
assert_eq "Limine block is idempotent" "1" \
  "$(grep -c 'BEGIN cachyos-diskboot: test-iso' "$ESP/limine.conf")"

loader_limine_remove
assert_not_contains "Limine removes its block" \
  "BEGIN cachyos-diskboot: test-iso" "$ESP/limine.conf"

# Without an ESP, Limine writes its config to the FAT store (BIOS setups).
prepare_state
ESP=""
loader_limine_add
assert_file "Limine falls back to the store when there is no ESP" \
  "$STORE/limine.conf"
assert_contains "the store config still uses uuid()" \
  "path: uuid(AAAA-BBBB):/cachyos/test-iso/vmlinuz-linux-cachyos" "$STORE/limine.conf"
loader_limine_remove
assert_not_contains "Limine removes the store block" \
  "BEGIN cachyos-diskboot: test-iso" "$STORE/limine.conf"

# --- rEFInd -----------------------------------------------------------------

prepare_state
mkdir -p "$ESP/EFI/refind"
loader_refind_add

assert_file "rEFInd updates refind.conf" "$ESP/EFI/refind/refind.conf"
assert_contains "rEFInd sets the loader" \
  "loader /cachyos/test-iso/vmlinuz-linux-cachyos" "$ESP/EFI/refind/refind.conf"
assert_contains "rEFInd sets the initrd" \
  "initrd /cachyos/test-iso/initramfs-linux-cachyos.img" "$ESP/EFI/refind/refind.conf"
assert_contains "rEFInd quotes the ISO cmdline" \
  "options \"$CMDLINE\"" "$ESP/EFI/refind/refind.conf"

loader_refind_remove
assert_not_contains "rEFInd removes its block" \
  "BEGIN cachyos-diskboot: test-iso" "$ESP/EFI/refind/refind.conf"

# --- EFI stub ---------------------------------------------------------------

prepare_state
: >"$EFI_LOG"
loader_efistub_add

assert_file "EFI stub copies the kernel as .efi" \
  "$ESP/EFI/cachyos/test-iso/vmlinuz-linux-cachyos.efi"
assert_file "EFI stub stores the initramfs" \
  "$ESP/EFI/cachyos/test-iso/initramfs-linux-cachyos.img"
assert_contains "EFI stub registers a NVRAM entry" \
  "--label CachyOS Live ISO (test-iso, linux-cachyos)" "$EFI_LOG"
assert_contains "EFI stub passes the initrd path" \
  "initrd=\\EFI\\cachyos\\test-iso\\initramfs-linux-cachyos.img" "$EFI_LOG"

loader_efistub_remove
assert_no_file "EFI stub removes its directory" "$ESP/EFI/cachyos/test-iso"

# --- combined initramfs -----------------------------------------------------

prepare_state
stage_combined_initramfs "$TMP" linux-cachyos
assert_eq "combined initramfs prepends microcode" \
  "AMD-UCODEINITRD-CACHYOS" "$(cat "$TMP/initramfs-linux-cachyos-combined.img")"

# --- ISO resolution --------------------------------------------------------

ISO_STORE="$TMP/store-iso"
mkdir -p "$ISO_STORE"

ISO_PLAN_ONLY=0
ISO_INSPECT_FILE=""
DRY_RUN=1
DOWNLOAD=0
STORE="$ISO_STORE"
ISO_SOURCE="$TMP/fake.iso"
TAG=""
FORCE=0
STORE_AVAIL=10000000000

if resolve_iso >/dev/null 2>&1; then
  ok "dry-run resolves an ISO given with --iso"
else
  not_ok "dry-run resolves an ISO given with --iso"
fi
assert_eq "dry-run inspects the --iso source without copying it" \
  "$TMP/fake.iso" "$ISO_INSPECT_FILE"
assert_no_file "dry-run does not copy the ISO into the store" \
  "$ISO_STORE/cachyos/fake.iso"
assert_eq "the tag is derived from the ISO name" "fake" "$TAG"
assert_eq "the kernels are read from the source ISO" \
  "linux-cachyos linux-cachyos-lts" "${ISO_KERNELS[*]}"

# `--download --dry-run` with no ISO on disk must not fail: it reports a plan.
ISO_PLAN_ONLY=0
DOWNLOAD=1
ISO_SOURCE=""
TAG=""
STORE_UUID="AAAA-BBBB"
mirror_latest_iso() { printf '%s\n' "https://example.invalid/desktop/1/cachyos-test.iso"; }
remote_size() { printf '1000'; }

if resolve_iso >/dev/null 2>&1; then
  ok "dry-run --download works without a local ISO"
else
  not_ok "dry-run --download works without a local ISO"
fi
assert_eq "dry-run --download switches to plan-only" "1" "$ISO_PLAN_ONLY"
assert_eq "plan-only keeps a usable base directory" "arch" "$ISO_BASEDIR"
assert_eq "plan-only derives the tag from the URL" "cachyos-test" "$TAG"
assert_eq "plan-only does not claim kernels it did not read" "0" "${#ISO_KERNELS[@]}"

# A real (non-dry-run) run copies the ISO into the store and inspects it.
ISO_PLAN_ONLY=0
DRY_RUN=0
DOWNLOAD=0
ISO_SOURCE="$TMP/fake.iso"
TAG="copied"
FORCE=0
STORE="$ISO_STORE"

if resolve_iso >/dev/null 2>&1; then
  ok "a normal run copies the ISO into the store"
else
  not_ok "a normal run copies the ISO into the store"
fi
assert_file "the ISO is stored under <store>/cachyos" \
  "$ISO_STORE/cachyos/fake.iso"
assert_eq "the stored ISO is the one that gets inspected" \
  "$ISO_STORE/cachyos/fake.iso" "$ISO_FILE"
assert_eq "an explicit tag is kept" "copied" "$TAG"

# --- dry-run ----------------------------------------------------------------

prepare_state
DRY_RUN=1
loader_systemd_boot_add >/dev/null 2>&1
assert_no_file "dry-run does not write entries" \
  "$ESP/loader/entries/cachyos-test-iso-linux-cachyos.conf"
DRY_RUN=0

# --- CLI smoke tests --------------------------------------------------------

if "$ROOT_DIR/bin/cachyos-diskboot" --help >/dev/null 2>&1; then
  ok "CLI --help exits successfully"
else
  not_ok "CLI --help exits successfully"
fi

if "$ROOT_DIR/bin/cachyos-diskboot" version 2>/dev/null | grep -q '^cachyos-diskboot '; then
  ok "CLI version prints the tool name"
else
  not_ok "CLI version prints the tool name"
fi

if "$ROOT_DIR/bin/cachyos-diskboot" --definitely-not-an-option >/dev/null 2>&1; then
  not_ok "CLI rejects unknown options"
else
  ok "CLI rejects unknown options"
fi

if "$ROOT_DIR/bin/cachyos-diskboot" list --store "$TMP/does-not-exist" >/dev/null 2>&1; then
  ok "CLI list does not fail when the store is missing"
else
  not_ok "CLI list does not fail when the store is missing"
fi

# ---------------------------------------------------------------------------

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
if ((FAIL > 0)); then
  exit 1
fi
