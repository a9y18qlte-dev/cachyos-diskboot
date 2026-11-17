#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034 # shared state, read by the loader libraries and by bin/cachyos-diskboot
#
# Defaults and shared mutable state.
#
# These values live in their own module because the libraries are sourced
# dynamically, so static analysis cannot see the cross-file usage. Everything
# here is intentionally global: the config file and the command line override
# the defaults, and detection fills the rest.

# Options. The config file and then the command line override them.
COMMAND=""
LOADER_ARG=""
CONFIG_FILE=/etc/cachyos-diskboot.conf
CONFIG_EXPLICIT=0

ISO_SOURCE=""
DOWNLOAD=0
EDITION=desktop
MIRROR=https://mirror.cachyos.org/ISO
STORE=""
ESP=""
BOOT=/boot
TAG=""
TIMEOUT=5
COW_SIZE=10G
COPYTORAM=1
WITH_UCODE=0
LEGACY=0
EXTRA_KERNEL_PARAMS=""
INSTALL_LOADER=0
GRUB_REGENERATE=1
GRUB_CFG=""
DELETE_ISO=0
FORCE=0
FIRMWARE=auto
DISK=""
LOADER_ID=Arch

# Filled by detection.
UEFI=0
ESP_SRC=""
ESP_UUID=""
ESP_DISK=""
ESP_PARTNUM=""
ESP_AVAIL=""
STORE_SRC=""
STORE_UUID=""
STORE_DISK=""
STORE_PARTNUM=""
STORE_AVAIL=0
STORE_FSTYPE=""
AVAILABLE_LOADERS=()

# Filled by ISO inspection.
ISO_FILE=""
ISO_URL=""
ISO_INSPECT_FILE=""
ISO_PLAN_ONLY=0
ISO_BASENAME=""
ISO_REL=""
ISO_BASEDIR=""
ISO_ARCH=""
ISO_KERNELS=()
declare -A ISO_KERNEL_MEMBER=()
declare -A ISO_INITRAMFS=()
declare -A ISO_FALLBACK=()
ISO_UCODES=()
ISO_LISTING=""

# Filled while building entries.
CMDLINE=""
CMDLINE_LEGACY=""
STAGE_ESP=""
STAGE_STORE=""
LOADERS=()
