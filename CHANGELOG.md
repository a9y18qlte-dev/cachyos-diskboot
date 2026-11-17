# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- AUR packaging for the unofficial `cachyos-diskboot-git` package
  (`packaging/aur/`), with `.SRCINFO` and build/publish instructions.
- `scripts/aur-publish.sh`: regenerates `.SRCINFO`, checks the source URL and
  SSH access, then pushes the recipe to the AUR (`--dry-run` supported).
- `make lint` now also checks the AUR publish script.

## [0.1.0] - 2026-11-17

First public release.

### Added

- `add` command: download or copy a CachyOS ISO to a mounted FAT32 partition,
  verify the published SHA256, extract the kernel and initramfs, and write boot
  entries.
- Boot loader backends:
  - systemd-boot (UEFI): staged kernels on the ESP and entries in
    `loader/entries/`.
  - GRUB (UEFI and BIOS): `loopback` entries in an executable
    `/etc/grub.d/40_cachyos_iso` fragment.
  - Limine (UEFI and BIOS): staged kernels on the FAT store with
    `uuid(<fs-uuid>):/...` paths.
  - rEFInd (UEFI): `menuentry` blocks in `refind.conf`.
  - EFI stub (UEFI): kernel copied as `.efi` plus `efibootmgr` NVRAM entries.
- `remove` command with optional ISO deletion.
- `list`, `detect` and `download` commands.
- `loader install NAME` for systemd-boot, GRUB, Limine, rEFInd and the EFI stub.
- Automatic archiso layout detection (base directory, architecture, kernels,
  initramfs and optional microcode).
- Kernel command line built from the official CachyOS loopback parameters,
  with `cow_spacesize`, `copytoram=auto`, extra parameters, a `--legacy`
  `nomodeset` entry and optional separate microcode.
- Safety checks: root, FAT32 mountpoint, free space on the store and the ESP,
  FAT32 4 GiB file limit, checksum verification and kernel/initramfs presence.
- `--dry-run` mode that prints every command and file without changing
  anything.
- Marked blocks make every operation idempotent and removable.
- Configuration file in `/etc/cachyos-diskboot.conf` with every option
  overridable on the command line.
- bash, zsh and fish completions.
- Hermetic test suite with a fake archiso ISO and fake boot loader tools.
- CI workflow running ShellCheck and the test suite.
