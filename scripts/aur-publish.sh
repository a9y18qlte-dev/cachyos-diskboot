#!/usr/bin/env bash
#
# Publish packaging/aur/cachyos-diskboot-git to the AUR.
#
# The AUR hosts the recipe only (PKGBUILD + .SRCINFO), not binaries. The first
# push creates the package; later runs update it.
#
set -Eeuo pipefail

ROOT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null 2>&1 && pwd)
PKGDIR="$ROOT_DIR/packaging/aur/cachyos-diskboot-git"
AUR_HOST="aur.archlinux.org"
DRY_RUN=0
KEEP_TEMP=0
SKIP_URL_CHECK=0
MESSAGE=""
workdir=""

usage() {
  cat <<EOF
Publish the AUR package defined in packaging/aur.

Usage:
  scripts/aur-publish.sh [options]

Options:
  --dry-run          print the planned actions, change nothing
  --message TEXT     commit message (default: "upgpkg: <pkg> <version>")
  --skip-url-check   do not require the source URL to be reachable
  --keep-temp        keep the temporary AUR clone (for debugging)
  -h, --help         show this help

Environment:
  AUR_PACKAGE_DIR    package directory (default: $PKGDIR)
  AUR_REMOTE         AUR git remote (default: ssh://aur@aur.archlinux.org/<pkg>.git);
                     override only for testing with a local repository

Requirements: git, makepkg, curl, ssh, and an AUR account with a registered
SSH public key. See packaging/aur/README.md.
EOF
}

info() {
  printf '==> %s\n' "$*" >&2
}

warn() {
  printf 'warning: %s\n' "$*" >&2
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

cleanup() {
  if [[ -n $workdir && -d $workdir ]]; then
    if ((KEEP_TEMP)); then
      printf 'Temporary clone kept at: %s\n' "$workdir" >&2
    else
      rm -rf -- "$workdir"
    fi
  fi
}
trap cleanup EXIT

sync_local() {
  local changed=0
  if ! cmp -s "$workpkg/PKGBUILD" "$PKGDIR/PKGBUILD"; then
    cp -- "$workpkg/PKGBUILD" "$PKGDIR/PKGBUILD"
    info "Updated $PKGDIR/PKGBUILD (pkgver $pkgver)"
    changed=1
  fi
  if ! cmp -s "$srcinfo" "$PKGDIR/.SRCINFO"; then
    cp -- "$srcinfo" "$PKGDIR/.SRCINFO"
    info "Updated $PKGDIR/.SRCINFO"
    changed=1
  fi
  if ((changed)); then
    warn "commit the updated packaging files to the project repository"
  fi
}

while (($#)); do
  case $1 in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --message)
      MESSAGE=${2:?--message requires a value}
      shift 2
      ;;
    --message=*)
      MESSAGE=${1#*=}
      shift
      ;;
    --skip-url-check)
      SKIP_URL_CHECK=1
      shift
      ;;
    --keep-temp)
      KEEP_TEMP=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try: scripts/aur-publish.sh --help)"
      ;;
  esac
done

[[ -n ${AUR_PACKAGE_DIR:-} ]] && PKGDIR=$AUR_PACKAGE_DIR

for cmd in git makepkg curl ssh awk; do
  command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
done
((EUID != 0)) || die "run as your normal user; makepkg refuses to run as root"

[[ -f $PKGDIR/PKGBUILD ]] || die "PKGBUILD not found in $PKGDIR"
PKGDIR=$(cd -P "$PKGDIR" && pwd)
pkgname=$(basename "$PKGDIR")
aur_url=${AUR_REMOTE:-ssh://aur@$AUR_HOST/$pkgname.git}

info "Package directory: $PKGDIR"
info "AUR repository   : $aur_url"

workdir=$(mktemp -d "${TMPDIR:-/tmp}/cachyos-diskboot-aur.XXXXXX")
workpkg="$workdir/pkg"
mkdir -p "$workpkg"
cp -- "$PKGDIR/PKGBUILD" "$workpkg/PKGBUILD"
srcinfo="$workdir/.SRCINFO"

info "Resolving the VCS version with makepkg --nobuild"
if ! (cd "$workpkg" && SRCDEST="$workdir/srcdest" makepkg --nobuild --nodeps --noconfirm) \
  >"$workdir/nobuild.log" 2>&1; then
  cat "$workdir/nobuild.log" >&2
  die "makepkg --nobuild failed (is the source URL reachable?)"
fi

info "Generating .SRCINFO with makepkg --printsrcinfo"
if ! (cd "$workpkg" && SRCDEST="$workdir/srcdest" makepkg --printsrcinfo) \
  >"$srcinfo" 2>"$workdir/makepkg.log"; then
  cat "$workdir/makepkg.log" >&2
  die "makepkg --printsrcinfo failed"
fi

pkgver=$(awk '$1 == "pkgver" { print $3; exit }' "$srcinfo")
pkgrel=$(awk '$1 == "pkgrel" { print $3; exit }' "$srcinfo")
[[ -n $pkgver && -n $pkgrel ]] || die "cannot read pkgver/pkgrel from .SRCINFO"
proj_url=$(awk '$1 == "url" { print $3; exit }' "$srcinfo")
source_url=$(awk '$1 == "source" { print $3; exit }' "$srcinfo")
source_url=${source_url#*::}
source_url=${source_url#git+}

info "Version: $pkgname $pkgver-$pkgrel"

if ((!SKIP_URL_CHECK)) && [[ $source_url == http* ]]; then
  info "Checking source URL: $source_url"
  code=$(curl -sS -o /dev/null -L --max-time 30 -w '%{http_code}' "$source_url" || true)
  if [[ ! $code =~ ^2[0-9][0-9]$ ]]; then
    die "source URL returned HTTP ${code:-000}; the package cannot be built by users.
  Make the repository public, then retry (or pass --skip-url-check)."
  fi
  info "Source URL is reachable (HTTP $code)"
fi

if [[ $DRY_RUN -eq 1 ]]; then
  if cmp -s "$workpkg/PKGBUILD" "$PKGDIR/PKGBUILD"; then
    info "Local PKGBUILD is up to date"
  else
    info "would update $PKGDIR/PKGBUILD (pkgver $pkgver)"
  fi
  if cmp -s "$srcinfo" "$PKGDIR/.SRCINFO" 2>/dev/null; then
    info "Local .SRCINFO is up to date"
  else
    info "would update $PKGDIR/.SRCINFO"
  fi
  if [[ $aur_url == ssh://* ]]; then
    info "would verify SSH access to $AUR_HOST"
  fi
  info "would clone $aur_url (or initialize it on first publish)"
  info "would commit PKGBUILD and .SRCINFO as: ${MESSAGE:-upgpkg: $pkgname $pkgver-$pkgrel}"
  info "would push to master"
  info "Dry run: nothing was changed"
  exit 0
fi

if [[ $aur_url == ssh://* ]]; then
  info "Checking SSH access to $AUR_HOST"
  ssh_out=$(ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
    -o ConnectTimeout=15 -T "aur@$AUR_HOST" 2>&1 || true)
  case $ssh_out in
    *"Permission denied"* | *"publickey"* | *"Could not resolve hostname"* | *"Connection refused"* | *"timed out"*)
      printf '%s\n' "$ssh_out" >&2
      die "cannot authenticate to the AUR over SSH.
  Create an AUR account, add ~/.ssh/id_ed25519.pub at
  https://aur.archlinux.org/account/ and retry. See packaging/aur/README.md."
      ;;
  esac
else
  info "Skipping SSH check: $aur_url is not an ssh:// remote"
fi

clone="$workdir/$pkgname"
clone_out=""
if clone_out=$(git clone --quiet "$aur_url" "$clone" 2>&1); then
  if git -C "$clone" rev-parse --verify --quiet HEAD >/dev/null; then
    info "Cloned the existing AUR repository"
    new_package=0
  else
    info "AUR repository is empty; this push will publish the package"
    new_package=1
  fi
else
  case $clone_out in
    *"not found"* | *"does not exist"* | *"empty repository"*)
      info "Package not on the AUR yet; the first push will create it"
      git init --quiet --initial-branch=master "$clone"
      git -C "$clone" remote add origin "$aur_url"
      new_package=1
      ;;
    *)
      printf '%s\n' "$clone_out" >&2
      die "cannot clone $aur_url"
      ;;
  esac
fi

install -m 644 "$workpkg/PKGBUILD" "$clone/PKGBUILD"
install -m 644 "$srcinfo" "$clone/.SRCINFO"

# The AUR clone lives outside this repository, so it does not inherit the
# project-local git identity. Reuse it, then fall back to the PKGBUILD
# maintainer line.
git_name=$(git -C "$ROOT_DIR" config user.name 2>/dev/null || true)
git_email=$(git -C "$ROOT_DIR" config user.email 2>/dev/null || true)
if [[ -z $git_name || -z $git_email ]]; then
  maintainer=$(sed -n 's/^# Maintainer: //p' "$PKGDIR/PKGBUILD" | head -n 1)
  git_name=${maintainer% <*}
  git_email=${maintainer##*<}
  git_email=${git_email%>}
fi
[[ -n $git_name && -n $git_email ]] ||
  die "no git identity; set user.name and user.email (git config --global ...)"
git -C "$clone" config user.name "$git_name"
git -C "$clone" config user.email "$git_email"
info "Commit identity: $git_name <$git_email>"

git -C "$clone" add --all
if git -C "$clone" diff --cached --quiet; then
  info "The AUR repository already has this version; nothing to push"
  sync_local
  exit 0
fi

if [[ -z $MESSAGE ]]; then
  if ((new_package)); then
    MESSAGE="Initial import: $pkgname $pkgver-$pkgrel"
  else
    MESSAGE="upgpkg: $pkgname $pkgver-$pkgrel"
  fi
fi

git -C "$clone" commit --quiet -m "$MESSAGE"
info "Pushing to $aur_url"
git -C "$clone" push --quiet origin HEAD:master
sync_local

info "Published: https://aur.archlinux.org/packages/$pkgname"
[[ -n ${proj_url:-} ]] && info "Project: $proj_url"
