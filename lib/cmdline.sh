#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # globals shared with the other sourced modules
#
# Kernel command line for booting an archiso/CachyOS ISO from an internal disk.
#
# archiso's archiso_loop_mnt hook mounts the ISO from img_dev and reads it from
# img_loop. CachyOS publishes exactly this syntax in its own loopback.cfg.

# Parameters used by the official CachyOS menu for a normal boot.
DEFAULT_KERNEL_PARAMS=${DEFAULT_KERNEL_PARAMS:-\
"module_blacklist=pcspkr i915.modeset=1 amdgpu.modeset=1 nvme_load=yes"}

# Parameters used by the official "Legacy Hardware (GPU nomodeset)" menu entry.
LEGACY_KERNEL_PARAMS=${LEGACY_KERNEL_PARAMS:-\
"module_blacklist=nvidia,nvidia_modeset,nvidia_uvm,nvidia_drm nomodeset nvme_load=yes"}

_cmdline_join() {
  local IFS=' '
  printf '%s' "$*"
}

build_iso_cmdline() {
  local -a common=(
    "archisobasedir=${ISO_BASEDIR}"
    "img_dev=UUID=${STORE_UUID}"
    "img_loop=/${ISO_REL}"
    "cow_spacesize=${COW_SIZE}"
  )
  local -a words=()
  local -a extra=()

  if ((COPYTORAM)); then
    common+=("copytoram=auto")
  fi
  if [[ -n ${EXTRA_KERNEL_PARAMS:-} ]]; then
    read -r -a extra <<<"$EXTRA_KERNEL_PARAMS"
  fi

  local -a normal=("${common[@]}")
  read -r -a words <<<"$DEFAULT_KERNEL_PARAMS"
  normal+=("${words[@]}")
  normal+=("${extra[@]}")
  CMDLINE=$(_cmdline_join "${normal[@]}")

  local -a legacy=("${common[@]}")
  read -r -a words <<<"$LEGACY_KERNEL_PARAMS"
  legacy+=("${words[@]}" "${extra[@]}")
  CMDLINE_LEGACY=$(_cmdline_join "${legacy[@]}")
}
