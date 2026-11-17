# cachyos-diskboot

[![CI](https://github.com/steaks-base/cachyos-diskboot/actions/workflows/ci.yml/badge.svg)](https://github.com/steaks-base/cachyos-diskboot/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Boot the **CachyOS live ISO from an internal disk**, without a USB stick, from
**any** boot loader: systemd-boot, GRUB, Limine, rEFInd or the EFI stub.

Read this in: [Español](README.es.md)

---

## What it does

1. Downloads (or copies) a CachyOS ISO to a FAT32 partition on your internal disk.
2. Verifies the published SHA256 checksum.
3. Extracts the kernel and initramfs that the ISO needs to start.
4. Writes boot entries for the boot loaders you already use.
5. On the next reboot you pick **CachyOS Live ISO** and the live system starts
   exactly as if you had used a USB stick — installer, desktop and all.

The ISO stays on disk, so the live system uses it through archiso's
`img_dev`/`img_loop` mechanism. Nothing is written to the ISO itself, and your
existing system keeps booting normally.

Typical use case: you already run Linux, you want to install CachyOS, and you
do not have a spare USB stick (or writing one is too slow).

> [!WARNING]
> This tool does **not** create or resize partitions. You need a mounted FAT32
> partition with enough free space (4 GiB is plenty). Back up your data before
> touching partitions, and let the CachyOS installer do the real installation.

## Requirements

- Linux with bash 5+, `util-linux`, `coreutils`, `findmnt`, `blkid`, `lsblk`
- `curl` and `sha256sum` for downloads and checksum verification
- `libarchive` (`bsdtar`) to read the ISO and extract the kernel
- One of: `systemd` (bootctl), `grub`, `limine`, `refind`
- UEFI for systemd-boot, rEFInd and the EFI stub; GRUB and Limine work on both
  UEFI and BIOS
- A **mounted FAT32 partition** with at least ~4 GiB free to store the ISO
  (the ESP works too, but it is usually too small)
- Secure Boot disabled, or a signed boot chain (the live ISO and the staged
  kernels are not signed)

On CachyOS/Arch:

```bash
sudo pacman -S --needed libarchive curl
```

## Quick start

### 1. Prepare a FAT32 partition

If you already have a mounted FAT32 partition with 4 GiB free, skip this step
and use its mountpoint as `--store`.

The safe way is to create a **new** partition in free space. Do not shrink a
mounted root filesystem while it is in use. Example for a GPT disk with free
space at the end (`/dev/nvme0n1` — replace it with your disk):

```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
sudo sgdisk --new=0:0:+4G --typecode=0:0700 --change-name=0:CACHYISO /dev/nvme0n1
sudo partprobe /dev/nvme0n1
sudo mkfs.vfat -F 32 -n CACHYISO /dev/nvme0n1pN   # N is the new partition
sudo mkdir -p /mnt/cachyiso
sudo mount /dev/nvme0n1pN /mnt/cachyiso
```

`0700` is the Microsoft basic data type, which works fine for a plain FAT32
store. If you want the store to be your ESP instead, pass `--store /boot/efi`
and make sure it has enough space.

### 2. Add the live ISO to the boot menu

```bash
git clone https://github.com/steaks-base/cachyos-diskboot.git
cd cachyos-diskboot
sudo ./install.sh              # or: sudo make install

sudo cachyos-diskboot detect   # check ESP, store and loaders
sudo cachyos-diskboot add --download --store /mnt/cachyiso
```

`add` without a loader name configures **every boot loader detected** on the
system. The EFI stub is never auto-detected because it has no menu: it is only
configured when you name it explicitly. To target one loader explicitly:

```bash
sudo cachyos-diskboot add systemd-boot --iso ~/Downloads/cachyos-desktop-linux-260809.iso --store /mnt/cachyiso
sudo cachyos-diskboot add grub         --download --store /mnt/cachyiso
sudo cachyos-diskboot add limine       --download --store /mnt/cachyiso
sudo cachyos-diskboot add refind       --download --store /mnt/cachyiso
sudo cachyos-diskboot add efistub      --download --store /mnt/cachyiso
```

### 3. Boot it

Reboot and choose **CachyOS Live ISO (<tag>)** in your boot menu. The entry
starts the normal CachyOS live environment; run the installer from there.

### 4. Clean up after installing CachyOS

```bash
sudo cachyos-diskboot remove --tag cachyos-desktop-linux-260809 --delete-iso
```

The ISO's boot entries and staged kernels are removed. Your new CachyOS
installation is untouched. The FAT32 partition itself is not removed; delete or
reuse it once you no longer need it.

## Install from the AUR (unofficial)

`cachyos-diskboot-git` is packaged for the AUR. It is an **unofficial**
package: it is not affiliated with CachyOS.

```bash
paru -S cachyos-diskboot-git
# or
yay -S cachyos-diskboot-git
```

The package installs the same files as `sudo make install` (`PREFIX=/usr`) and
builds from the latest commit, so `pkgver` changes with every commit. Boot
loaders are optional dependencies: install only the ones you actually use.

Building or publishing the package yourself:
[packaging/aur/README.md](packaging/aur/README.md).

## How the ISO is booted

The live kernel is started with the parameters archiso expects when the medium
is not a CD/USB:

| Parameter | Value |
| --- | --- |
| `archisobasedir` | `arch` (detected from the ISO) |
| `img_dev` | `UUID=<UUID of the FAT32 store>` |
| `img_loop` | `/cachyos/<iso-name>.iso` (absolute from the store root) |
| `cow_spacesize` | `10G` by default |
| `copytoram` | `auto` by default |

Each loader gets the ISO in the way it understands best:

| Boot loader | Firmware | Mechanism |
| --- | --- | --- |
| systemd-boot | UEFI | Kernel + initramfs staged in `ESP/cachyos/<tag>/`, entries in `ESP/loader/entries/` |
| GRUB | UEFI, BIOS | `loopback loop` into the ISO from a `/etc/grub.d/40_cachyos_iso` fragment |
| Limine | UEFI, BIOS | Kernel + initramfs staged on the FAT store, `uuid(<fs-uuid>):/...` paths in `limine.conf` (ESP or store) |
| rEFInd | UEFI | Kernel + initramfs staged in `ESP/cachyos/<tag>/`, `menuentry` in `refind.conf` |
| EFI stub | UEFI | Kernel copied as `.efi`, NVRAM entry created with `efibootmgr` (opt-in) |

Details and generated examples: [docs/BOOTLOADERS.md](docs/BOOTLOADERS.md).
Internals: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Commands

| Command | What it does |
| --- | --- |
| `add [loader]` | Copy/download the ISO and create entries (default: all detected) |
| `remove [loader]` | Remove entries and staged files |
| `list` | Show ISO files and installed live entries |
| `detect` | Show firmware, ESP, FAT partitions and detected loaders |
| `download` | Download the latest CachyOS ISO into the store |
| `loader install NAME` | Install a boot loader (`systemd-boot`, `grub`, `limine`, `refind`, `efistub`) |
| `help`, `version` | Help and version |

Run `cachyos-diskboot --help` for every option. The most useful ones:

```text
--iso PATH            use an existing ISO instead of downloading
--download            download the latest CachyOS ISO
--edition NAME        desktop (default), handheld, cli or kde
--store PATH          mounted FAT32 partition that holds the ISO
--esp PATH            ESP mountpoint (auto-detected by default)
--tag NAME            entry tag (default: the ISO file name)
--with-ucode          use the ISO's separate microcode images
--legacy              add a nomodeset entry as a fallback
--no-copytoram        do not pass copytoram=auto
--cow-size SIZE       writable overlay size (default: 10G)
--kernel-params STR   extra kernel parameters
--install-loader      install the selected loader if it is missing
--dry-run             print commands and file contents, change nothing
--yes                 no confirmation prompt
```

### Installing a boot loader

The tool can also set up the boot loader for you:

```bash
sudo cachyos-diskboot loader install systemd-boot
sudo cachyos-diskboot loader install grub --firmware uefi
sudo cachyos-diskboot loader install grub --firmware bios --disk /dev/sda
sudo cachyos-diskboot loader install limine
sudo cachyos-diskboot loader install refind
sudo cachyos-diskboot loader install efistub
```

Boot manager installation overwrites or registers EFI boot entries. Review the
output of `detect` first, and keep a live USB or your existing entries intact
until the new setup boots.

## Configuration file

Optional settings can live in `/etc/cachyos-diskboot.conf`:

```bash
STORE=/mnt/cachyiso
COW_SIZE=16G
LEGACY=1
```

See [config/cachyos-diskboot.conf.example](config/cachyos-diskboot.conf.example).
Command line options always win over the file.

## Why FAT32 and not a normal Linux filesystem?

The firmware, systemd-boot, Limine and rEFInd all need to read the kernel from
FAT. Using one FAT32 partition for the ISO also makes the store visible from
every loader and from the live environment. FAT32 cannot store a single file
larger than 4 GiB, so the tool refuses ISOs of 4 GiB or more (the current
CachyOS desktop ISO is ~3 GiB).

## Troubleshooting

See [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). Common causes:

- The ISO is on a partition that is not mounted (or not FAT32).
- The live kernel cannot find the ISO: the store UUID or `img_loop` path changed.
- GRUB entries do not appear: `grub-mkconfig` was not run for the active
  `grub.cfg`.
- Secure Boot is enabled and the boot chain is unsigned.

## Development

```bash
make test     # hermetic tests: fake ISO, fake loaders, no root needed
make lint     # ShellCheck
make check    # both
```

The test suite builds a fake archiso ISO (a tar with the same internal layout),
fakes `bootctl`, `grub-install`, `limine` and `efibootmgr`, and exercises every
backend. No ISO download and no root required.

- [CONTRIBUTING.md](CONTRIBUTING.md)
- [CHANGELOG.md](CHANGELOG.md)
- [SECURITY.md](SECURITY.md)
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

## Project layout

```text
bin/cachyos-diskboot        CLI entry point
lib/common.sh               logging, run/write helpers, validations
lib/state.sh                defaults and shared state
lib/detect.sh               firmware, ESP, store, loader detection
lib/iso.sh                  mirror discovery, download, verify, inspect, extract
lib/cmdline.sh              archiso loopback kernel command line
lib/entries.sh              marked blocks, staging, efibootmgr helpers
lib/loaders/*.sh            one backend per boot loader
tests/run.sh                hermetic test suite
packaging/aur/              unofficial AUR package and publish helper
docs/                       internals, per-loader notes, troubleshooting
completions/                bash, zsh and fish completions
```

## License

MIT. CachyOS, Arch Linux, GRUB, Limine, rEFInd, systemd-boot are projects of
their respective owners; this tool only writes configuration for them.
