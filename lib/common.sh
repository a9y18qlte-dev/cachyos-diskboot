#!/usr/bin/env bash
# shellcheck shell=bash
#
# Shared helpers: logging, command execution, file handling and validation.
# This file is sourced by bin/cachyos-diskboot and by the test suite.

# shellcheck disable=SC2034 # consumed by the CLI help text
readonly PROJECT_NAME="cachyos-diskboot"
readonly PROJECT_VERSION="0.1.0"
readonly PROJECT_URL="https://github.com/steaks-base/cachyos-diskboot"

DRY_RUN=${DRY_RUN:-0}
ASSUME_YES=${ASSUME_YES:-0}
VERBOSE=${VERBOSE:-0}
NO_COLOR=${NO_COLOR:-}

setup_colors() {
  if [[ -t 2 && -z ${NO_COLOR:-} ]]; then
    C_RESET=$'\033[0m'
    C_RED=$'\033[1;31m'
    C_GREEN=$'\033[1;32m'
    C_YELLOW=$'\033[1;33m'
    C_BLUE=$'\033[1;34m'
    C_DIM=$'\033[2m'
  else
    C_RESET=""
    C_RED=""
    C_GREEN=""
    C_YELLOW=""
    C_BLUE=""
    C_DIM=""
  fi
}
setup_colors

info() {
  printf '%s==>%s %s\n' "$C_BLUE" "$C_RESET" "$*" >&2
}

success() {
  printf '%s==>%s %s\n' "$C_GREEN" "$C_RESET" "$*" >&2
}

warn() {
  printf '%s==>%s %s\n' "$C_YELLOW" "$C_RESET" "$*" >&2
}

error() {
  printf '%serror:%s %s\n' "$C_RED" "$C_RESET" "$*" >&2
}

die() {
  error "$@"
  exit 1
}

debug() {
  if ((VERBOSE)); then
    printf '%sdebug:%s %s\n' "$C_DIM" "$C_RESET" "$*" >&2
  fi
  return 0
}

# run CMD [ARGS...] - execute a command, or print it in dry-run mode.
run() {
  if ((DRY_RUN)); then
    printf '%s[dry-run]%s' "$C_DIM" "$C_RESET" >&2
    printf ' %q' "$@" >&2
    printf '\n' >&2
    return 0
  fi
  debug "run: $*"
  "$@"
}

# write_file PATH - read stdin and write it to PATH.
write_file() {
  local path=$1
  if ((DRY_RUN)); then
    info "would write $path:"
    sed 's/^/    /' >&2
    return 0
  fi
  install -d "$(dirname "$path")"
  cat >"$path"
}

require_root() {
  if ((EUID != 0)); then
    die "this command must be run as root (try: sudo $PROJECT_NAME ...)"
  fi
}

need_cmd() {
  local cmd=$1 package=${2:-$1}
  if ! command -v "$cmd" >/dev/null 2>&1; then
    die "missing command '$cmd'. Install it with: pacman -S $package"
  fi
}

confirm() {
  local prompt=${1:-Proceed?}
  if ((ASSUME_YES)); then
    return 0
  fi
  if [[ ! -t 0 ]]; then
    die "confirmation needed but stdin is not a terminal; re-run with --yes"
  fi
  local answer
  read -r -p "$prompt [y/N] " answer
  [[ $answer =~ ^([yY]|[yY][eE][sS])$ ]]
}

print_version() {
  printf '%s %s\n' "$PROJECT_NAME" "$PROJECT_VERSION"
}

human_size() {
  local bytes=${1:-0}
  numfmt --to=iec-i --suffix=B "$bytes" 2>/dev/null || printf '%s bytes' "$bytes"
}

sanitize_name() {
  printf '%s' "$1" |
    tr '[:upper:]' '[:lower:]' |
    sed -e 's/[^a-z0-9._-]/-/g' -e 's/--*/-/g' -e 's/^-//' -e 's/-$//'
}

validate_timeout() {
  [[ ${TIMEOUT:-} =~ ^[0-9]+$ ]] || die "timeout must be a non-negative integer"
}

validate_tag() {
  [[ ${TAG:-} =~ ^[A-Za-z0-9._-]+$ ]] ||
    die "tag may only contain letters, digits, dots, dashes and underscores"
}

validate_loader_name() {
  case ${1:-} in
    systemd-boot | grub | limine | refind | efistub) return 0 ;;
    *) die "unknown boot loader: ${1:-<empty>} (try: $PROJECT_NAME list)" ;;
  esac
}

validate_edition() {
  case ${EDITION:-desktop} in
    desktop | handheld | cli | kde) ;;
    *) die "edition must be one of: desktop, handheld, cli, kde" ;;
  esac
}

validate_cow_size() {
  [[ ${COW_SIZE:-} =~ ^[0-9]+[KMGTP]?$ ]] ||
    die "cow size must look like 10G, 512M or 2048"
}

validate_iso_name() {
  [[ ${1:-} =~ ^[A-Za-z0-9._+-]+\.iso$ ]] ||
    die "unsupported ISO file name: ${1:-<empty>} (use letters, digits, dots, dashes or underscores)"
}

path_is_mountpoint() {
  mountpoint -q -- "$1"
}

filesystem_type() {
  findmnt -no FSTYPE --target "$1" 2>/dev/null || true
}

is_vfat() {
  [[ $(filesystem_type "$1") == vfat ]]
}
