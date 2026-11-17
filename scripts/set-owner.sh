#!/usr/bin/env bash
#
# Configure the local git identity for this repository.
#
# This never touches your global git configuration: it writes
# .git/config, so other repositories keep their own identity.
#
set -Eeuo pipefail

ROOT_DIR=$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null 2>&1 && pwd)
OWNER=${GITHUB_OWNER:-steaks-base}
NAME=${GIT_AUTHOR_NAME:-$OWNER}
EMAIL=${GIT_AUTHOR_EMAIL:-luisalfonsofonseca14@hotmail.com}
REMOTE=""

usage() {
  cat <<EOF
Configure the git identity of this checkout.

Usage:
  scripts/set-owner.sh [options]

Options:
  --name NAME     Git author name  (default: $NAME)
  --email EMAIL   Git author email (default: $EMAIL)
  --remote URL    Add or update the 'origin' remote
                  (for example git@github.com:$OWNER/cachyos-diskboot.git)
  -h, --help      Show this help

Environment variables GIT_AUTHOR_NAME and GIT_AUTHOR_EMAIL override the
defaults. The global git configuration is never modified.
EOF
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

while (($#)); do
  case $1 in
    --name)
      NAME=${2:?--name requires a value}
      shift 2
      ;;
    --name=*)
      NAME=${1#*=}
      shift
      ;;
    --email)
      EMAIL=${2:?--email requires a value}
      shift 2
      ;;
    --email=*)
      EMAIL=${1#*=}
      shift
      ;;
    --remote)
      REMOTE=${2:?--remote requires a value}
      shift 2
      ;;
    --remote=*)
      REMOTE=${1#*=}
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try: scripts/set-owner.sh --help)"
      ;;
  esac
done

git -C "$ROOT_DIR" rev-parse --git-dir >/dev/null 2>&1 ||
  die "$ROOT_DIR is not a git repository (run: git init -b main)"

git -C "$ROOT_DIR" config --local user.name "$NAME"
git -C "$ROOT_DIR" config --local user.email "$EMAIL"

if [[ -n $REMOTE ]]; then
  if git -C "$ROOT_DIR" remote get-url origin >/dev/null 2>&1; then
    git -C "$ROOT_DIR" remote set-url origin "$REMOTE"
  else
    git -C "$ROOT_DIR" remote add origin "$REMOTE"
  fi
  printf 'origin -> %s\n' "$REMOTE"
fi

printf 'Repository : %s\n' "$ROOT_DIR"
printf 'Author     : %s <%s>\n' "$NAME" "$EMAIL"
printf '\nCommit with:\n  git -C %s add -A\n  git -C %s commit -m "feat: boot the CachyOS live ISO from an internal disk"\n' \
  "$ROOT_DIR" "$ROOT_DIR"
