# Troubleshooting

Start with the read-only views; they answer most questions without changing
anything:

```bash
sudo cachyos-diskboot detect
sudo cachyos-diskboot list
sudo cachyos-diskboot add --dry-run --download --store /mnt/cachyiso
```

`detect` shows the firmware, the ESP, every mounted FAT32 partition with its
free space and the loaders that were found. `--dry-run` prints the commands and
file contents that `add` would use.

## The tool stops before writing anything

### `no ESP found and no --store given`

The tool could not find a mounted vfat partition on `/boot`, `/boot/efi` or
`/efi`, and `--store` was empty. Mount your FAT32 partition and pass it:

```bash
sudo mount /dev/nvme0n1pN /mnt/cachyiso
sudo cachyos-diskboot add --download --store /mnt/cachyiso
```

### `store is not a mountpoint`

`--store` must be the mountpoint itself, not a directory inside it. `findmnt`
shows the right value:

```bash
findmnt -no TARGET /dev/nvme0n1pN
```

### `store at ... is 'ext4', not FAT32/vfat`

The ISO must live on FAT32: the firmware, systemd-boot, Limine and rEFInd all
read FAT. Create a dedicated FAT32 partition (see the README) or reformat an
existing spare one. Do not use exFAT or NTFS.

### `not enough space on the ESP`

systemd-boot, rEFInd and the EFI stub stage the kernel and initramfs on the ESP
(roughly 300-500 MiB for both CachyOS kernels). Either:

- use only GRUB or Limine, which do not need the ESP for the kernel, or
- move the ESP to a larger partition, or
- remove older entries with `remove`.

`--dry-run` reports the estimate before touching the ESP.

### `the ISO is 4 GiB or larger and cannot be stored on FAT32`

FAT32 has a 4 GiB per-file limit. This affects some other distributions, not
the current CachyOS ISO (~3 GiB). Use a newer ISO or a different filesystem,
but then systemd-boot and Limine cannot read it.

### `missing command 'bsdtar'`

Install libarchive:

```bash
sudo pacman -S libarchive
```

### `checksum mismatch`

The download was corrupted or the mirror served a different file. Delete it and
retry, or use another mirror:

```bash
sudo rm /mnt/cachyiso/cachyos/*.iso
sudo cachyos-diskboot add --download --store /mnt/cachyiso --mirror https://mirror.cachyos.org/ISO
```

CachyOS also publishes `.sha1` and `.sig` files; this tool only checks SHA256.

### `cannot find a CachyOS 'desktop' ISO on ...`

The mirror layout changed. Download the ISO manually and pass `--iso`:

```bash
sudo cachyos-diskboot add --iso ~/Downloads/cachyos-desktop-linux-260809.iso --store /mnt/cachyiso
```

## The entry appears, but the live system does not start

### Kernel panic or `archiso: ... not found`

The live kernel is running but cannot open the ISO. Check, in this order:

1. **The store UUID changed.** Recreating the filesystem changes it. Compare:

   ```bash
   blkid -s UUID -o value /dev/nvme0n1pN
   grep -o 'img_dev=[^ ]*' /boot/efi/loader/entries/cachyos-*.conf   # or the loader config
   ```

   If they differ, re-run `add` (it rewrites the entries).

2. **The ISO was moved or renamed.** `img_loop` is absolute from the store
   root: `/cachyos/<file>.iso`. FAT32 is case-insensitive but the path must
   match. `list` shows the ISO files the tool expects.

3. **The ISO is not readable by the firmware.** FAT32 is required. exFAT/NTFS
   may work in GRUB but not in the initramfs.

4. **The kernel was started with the wrong base directory.** `archisobasedir`
   must be `arch` for CachyOS. Inspect the ISO:

   ```bash
   sudo mount -o loop,ro /mnt/cachyiso/cachyos/cachyos-desktop-linux-260809.iso /mnt
   ls /mnt/arch/boot/x86_64
   sudo umount /mnt
   ```

### It boots but drops to an emergency shell

Usually the initramfs could not mount the loop file. The same checks as above
apply. If you see `img_dev=...` in the error, the device name or UUID is wrong.
If the system complains that the ISO is not found, verify `img_loop` with:

```bash
ls -l /mnt/cachyiso/cachyos/
```

### The screen goes black or freezes after loading the kernel

Add the nomodeset fallback and try the second entry:

```bash
sudo cachyos-diskboot add --legacy --download --store /mnt/cachyiso
```

If nomodeset works, the problem is a GPU driver; the live system still works
with software rendering, and the installer can finish.

### The machine runs out of memory

The default `copytoram=auto` copies the ISO to RAM when there is enough free
memory. On small machines force the overlay-from-disk mode:

```bash
sudo cachyos-diskboot add --no-copytoram --download --store /mnt/cachyiso
```

### `Security Violation` / Secure Boot

The live kernel and the staged kernels are unsigned. Disable Secure Boot in the
firmware, or sign the chain yourself. This is not something the tool can do for
you.

## A specific loader does not show the entry

### systemd-boot

- Entries live in `<ESP>/loader/entries/*.conf`. Confirm the ESP used by
  systemd-boot is the same one the tool detected:

  ```bash
  bootctl --esp-path=/boot/efi list
  grep -r 'CachyOS Live ISO' /boot/efi/loader/entries/
  ```

- If the ESP is mounted at `/efi` instead of `/boot/efi`, pass
  `--esp /efi`.
- `bootctl list` shows both the firmware entries and the loader entries; the
  live entry appears under "Boot Loader Entries".
- If the firmware boots Windows or another system first, change the boot order
  with `efibootmgr` or the firmware setup; systemd-boot entries only appear
  once systemd-boot itself runs.
- An empty `/boot/efi/loader/loader.conf` or `timeout 0` makes the menu
  invisible. Add `timeout 5` there.

### GRUB

- The entries are in a `grub.d` fragment, so they only appear after
  `grub-mkconfig`:

  ```bash
  sudo grep -n 'CachyOS Live ISO' /boot/grub/grub.cfg
  ```

  If they are missing, run:

  ```bash
  sudo grub-mkconfig -o /boot/grub/grub.cfg
  ```

- Fedora/openSUSE use `/boot/grub2/grub.cfg`. Set
  `GRUB_CFG=/boot/grub2/grub.cfg` in `/etc/cachyos-diskboot.conf`, or use
  `--no-grub-update` and regenerate with the distribution's command.
- The fragment must be executable:

  ```bash
  sudo chmod +x /etc/grub.d/40_cachyos_iso
  ```

- GRUB must have the `loopback` module. It ships with every standard GRUB
  build.
- On BIOS systems, make sure the disk GRUB boots from is the one that was
  updated (`grub-install --target=i386-pc`).

### Limine

- Limine reads `limine.conf` from the boot partition (normally the ESP). Check:

  ```bash
  ls -l /boot/efi/limine.conf /boot/efi/EFI/limine/limine.conf 2>/dev/null
  ```

- The staged kernel must be on the same FAT partition that `uuid()` names.
  `blkid` prints the UUID; it must match the `uuid(...)` values.
- Entry titles start with `/` in Limine 8+. The block already does this.
- If the Limine binary itself is old, `protocol: linux` and `cmdline:` may be
  unsupported; update the `limine` package.
- On BIOS, `limine bios-install` must have been run against the boot disk after
  the last partition change.

### rEFInd

- The entry is appended to `<ESP>/EFI/refind/refind.conf`. If rEFInd reads a
  different configuration file, add `include /EFI/refind/refind.conf` or point
  `refind.conf` at it.
- rEFInd only scans volumes it is configured to scan; make sure the ESP is
  listed.
- The rEFInd binary must already be installed; `add` refuses to write an entry
  without `EFI/refind/`.

### EFI stub

- Check the NVRAM entry and its loader path:

  ```bash
  efibootmgr -v | grep -i cachyos
  ```

- The kernel file must end in `.efi` and the `initrd=` path must use
  backslashes (`\EFI\cachyos\...`). `--unicode` passes the command line to the
  kernel; `efibootmgr -v` shows it.
- Firmware with a small NVRAM or unusual implementations may ignore long
  command lines. Use GRUB or systemd-boot in that case.
- Secure Boot blocks unsigned kernels. Disable it or use a signed UKI.

## I want to remove everything by hand

`remove` normally does it. If the tool is unavailable, delete:

```text
<ESP>/loader/entries/cachyos-<tag>-*.conf
<ESP>/cachyos/<tag>/
<ESP>/EFI/cachyos/<tag>/
<ESP>/limine.conf (only the marked block)
<ESP>/EFI/refind/refind.conf (only the marked block)
/etc/grub.d/40_cachyos_iso (run grub-mkconfig afterwards)
<STORE>/cachyos/<tag>/
<STORE>/cachyos/<tag>.iso
```

and remove the NVRAM entries with `efibootmgr --delete-bootnum --bootnum <NNNN>`
(find them with `efibootmgr | grep 'CachyOS Live ISO'`).

## Collecting information for a bug report

```bash
cachyos-diskboot version
sudo cachyos-diskboot detect
sudo cachyos-diskboot list
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS
blkid
findmnt -rno TARGET,SOURCE,FSTYPE
sudo cachyos-diskboot add --dry-run --download --store /mnt/cachyiso
```

Attach the output to the bug report. Redact UUIDs only if you care; they are not
secret, but they are unique to your machine.
