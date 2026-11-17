# How it works

`cachyos-diskboot` reproduces what a CachyOS USB stick does, but the ISO stays
on an internal FAT32 partition. This page explains the moving parts so you can
debug your own setup.

## 1. The ISO is only a file

CachyOS is built with [archiso](https://gitlab.archlinux.org/archlinux/archiso).
A live medium contains:

```text
arch/
├── boot/
│   └── x86_64/
│       ├── vmlinuz-linux-cachyos            # kernel
│       ├── initramfs-linux-cachyos.img      # initramfs with the archiso hooks
│       └── initramfs-linux-cachyos-lts.img
├── x86_64/
│   └── airootfs.sfs                         # the actual root filesystem
└── ...
```

When the medium is a CD or a USB stick, the firmware/loader reads the ISO 9660
filesystem and passes `archisobasedir=arch`. The initramfs mounts the medium,
finds `arch/x86_64/airootfs.sfs` and boots the live system.

When the medium is a **file inside another filesystem**, archiso needs a second
step: the `archiso_loop_mnt` hook mounts that file as a loop device. It uses
three parameters:

| Parameter | Meaning |
| --- | --- |
| `archisobasedir` | directory inside the ISO that contains `x86_64/` |
| `img_dev` | block device (or `UUID=...`) that contains the ISO file |
| `img_loop` | path of the ISO file, absolute from the root of that filesystem |

CachyOS publishes the exact same syntax in its own `loopback.cfg`, which is what
GRUB uses to boot the ISO from a USB stick:

```text
img_dev=UUID=<uuid> img_loop=/path/to/cachyos.iso archisobasedir=arch
```

`cachyos-diskboot` generates that command line and makes each loader able to
start the kernel with it:

```text
archisobasedir=arch img_dev=UUID=7C24-A32D \
  img_loop=/cachyos/cachyos-desktop-linux-260809.iso \
  cow_spacesize=10G copytoram=auto \
  module_blacklist=pcspkr i915.modeset=1 amdgpu.modeset=1 nvme_load=yes
```

- `cow_spacesize=10G` sizes the writable overlay of the live system. A live
  session writes into RAM or into the overlay, never into the ISO.
- `copytoram=auto` copies the ISO into RAM when there is enough memory, which
  makes the live system faster and lets you unmount the store. Remove it with
  `--no-copytoram` on low-memory machines (a ~3 GiB ISO needs roughly 3 GiB of
  free RAM).
- The remaining parameters are the ones from the official CachyOS menu. Change
  them with `--kernel-params` or by overriding `DEFAULT_KERNEL_PARAMS` in the
  config file.

## 2. Not every loader can read inside an ISO

ISO 9660 is not something every boot loader can parse. So the tool adapts:

| Loader | Can read an ISO file? | What the tool does |
| --- | --- | --- |
| GRUB | Yes, with the `loopback` module | Points `linux`/`initrd` at `(loop)/arch/boot/...` |
| systemd-boot | No | Extracts kernel + initramfs to the ESP |
| rEFInd | No (it loads Linux kernels, not ISO images) | Extracts kernel + initramfs to the ESP |
| EFI stub | No | Copies the kernel as `.efi` to the ESP |
| Limine | No | Extracts kernel + initramfs to the FAT store |

In every case the **kernel command line is identical**: the kernel is started
from FAT (or from inside the ISO in GRUB's case), and then archiso's initramfs
opens the ISO through `img_dev`/`img_loop`.

That is why the FAT32 store must be visible to the boot loader and why the store
UUID matters: it is how the initramfs finds the file again after the firmware
has handed control to Linux.

## 3. What the tool writes

For a tag `cachyos-desktop-linux-260809` and a store mounted at
`/mnt/cachyiso` (UUID `7C24-A32D`):

```text
/mnt/cachyiso/
├── cachyos/
│   ├── cachyos-desktop-linux-260809.iso        # the ISO itself
│   └── cachyos-desktop-linux-260809/           # Limine only
│       ├── vmlinuz-linux-cachyos
│       └── initramfs-linux-cachyos.img
```

and, depending on the loaders:

```text
/boot/efi/cachyos/<tag>/                        # systemd-boot, rEFInd, EFI stub
/boot/efi/loader/entries/cachyos-<tag>-*.conf   # systemd-boot
/boot/efi/EFI/refind/refind.conf                # appended marked block
/boot/efi/limine.conf or /boot/limine.conf      # appended marked block
/boot/efi/EFI/cachyos/<tag>/                    # EFI stub
/etc/grub.d/40_cachyos_iso                      # GRUB fragment
```

### Marked blocks

Text configurations (GRUB fragment, `limine.conf`, `refind.conf`) are edited
with blocks delimited by comments:

```text
# BEGIN cachyos-diskboot: cachyos-desktop-linux-260809
...
# END cachyos-diskboot: cachyos-desktop-linux-260809
```

Adding the same tag twice replaces the block instead of duplicating it, and
`remove` deletes exactly that block. Existing content is never rewritten
outside the block.

### Staged kernels are copied, not moved

`stage_member` skips a file that already exists and is non-empty, so re-running
`add` is cheap. `remove` deletes the whole `cachyos/<tag>/` directory.

## 4. Detection and safety checks

Before writing anything, `add`:

1. Detects firmware (UEFI/BIOS) from `/sys/firmware/efi`.
2. Finds the ESP among `/boot`, `/boot/efi`, `/efi` (must be a vfat mountpoint).
3. Validates that `--store` is a mounted vfat filesystem and reads its UUID.
4. Verifies the mirror's SHA256 checksum after downloading.
5. Refuses ISOs of 4 GiB or more (FAT32 limit) and ISOs without a
   kernel/initramfs pair.
6. Estimates the staged kernel size and compares it with the free space of the
   ESP when the ESP is not the store.
7. Estimates the ISO size against the free space of the store before copying.

`--dry-run` performs all the read-only checks and prints the commands and the
file contents instead of applying them.

## 5. Idempotence and removal

- `add` can be re-run safely; entries are rewritten in place.
- `remove --tag <tag>` deletes the marked blocks, the staged kernels and the
  NVRAM entries created by the EFI stub backend.
- `remove --delete-iso` also unlinks the ISO file.
- `remove` keeps the FAT32 partition and does not touch `/etc/fstab`.

## 6. BIOS and UEFI

- GRUB on BIOS needs a BIOS boot partition and `grub-install --target=i386-pc`.
- Limine on BIOS writes its boot sector with `limine bios-install` and needs
  `limine-bios.sys` on the FAT partition.
- systemd-boot, rEFInd and the EFI stub are UEFI-only by nature.

The `loader install` command selects the right target; the ISO entries
themselves work on both firmwares for GRUB and Limine.

## 7. Networking and privacy

The only network access is `curl` against the CachyOS mirror (`--mirror`), used
to list ISO versions, download the ISO and fetch the `.sha256` file. Nothing is
uploaded, and no telemetry or external service is contacted.
