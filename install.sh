#!/usr/bin/env bash
#
# Install cachyos-diskboot with make.
#
# Usage: sudo ./install.sh [--prefix DIR] [--destdir DIR]
#
set -Eeuo pipefail

ROOT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)
PREFIX=/usr/local
DESTDIR=""

usage() {
  cat <<'EOF'
Install cachyos-diskboot.

Usage:
  sudo ./install.sh [options]

Options:
  --prefix DIR    Installation prefix (default: /usr/local)
  --destdir DIR   Staging directory, useful for packages (default: none)
  -h, --help      Show this help

Installed files:
  <prefix>/bin/cachyos-diskboot
  <prefix>/lib/cachyos-diskboot/*.sh
  <prefix>/share/bash-completion/completions/cachyos-diskboot
  <prefix>/share/zsh/site-functions/_cachyos-diskboot
  <prefix>/share/fish/vendor_completions.d/cachyos-diskboot.fish
  <prefix>/share/doc/cachyos-diskboot/
  /etc/cachyos-diskboot.conf.example

To use a custom prefix in /etc:
  echo 'PREFIX=/opt/cachyos-diskboot' | sudo tee /etc/cachyos-diskboot.conf
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

while (($#)); do
  case $1 in
    --prefix)
      PREFIX=${2:?--prefix requires a value}
      shift 2
      ;;
    --prefix=*)
      PREFIX=${1#*=}
      shift
      ;;
    --destdir)
      DESTDIR=${2:?--destdir requires a value}
      shift 2
      ;;
    --destdir=*)
      DESTDIR=${1#*=}
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try: ./install.sh --help)"
      ;;
  esac
done

[[ -f $ROOT_DIR/Makefile ]] || die "run this script from the repository checkout"
[[ $PREFIX == /* ]] || die "the prefix must be an absolute path: $PREFIX"
command -v make >/dev/null 2>&1 || die "make is required (pacman -S make)"

if [[ -z $DESTDIR ]] && ((EUID != 0)); then
  die "installing to $PREFIX needs root (re-run with sudo, or use --destdir)"
fi

printf '==> Installing cachyos-diskboot to %s\n' "${DESTDIR:-}$PREFIX"
make -C "$ROOT_DIR" install PREFIX="$PREFIX" DESTDIR="$DESTDIR"

if [[ -z $DESTDIR ]]; then
  cat <<'EOF'

Next steps:
  1. Show what the tool detects:
       sudo cachyos-diskboot detect
  2. Optional configuration file:
       sudo cp /etc/cachyos-diskboot.conf.example /etc/cachyos-diskboot.conf
  3. Add the live ISO to a mounted FAT32 partition:
       sudo cachyos-diskboot add --download --store /mnt/cachyiso
EOF
fi
