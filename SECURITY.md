# Security policy

## What this tool does with your system

`cachyos-diskboot` runs as root and writes to:

- the ESP (`/boot`, `/boot/efi`, `/efi` or `--esp`): `loader/entries/`,
  `EFI/refind/refind.conf`, `limine.conf`, `EFI/cachyos/`, `cachyos/`
- `/etc/grub.d/40_cachyos_iso` and the generated `grub.cfg`
- the FAT32 store (`--store`): `cachyos/`
- UEFI NVRAM entries through `efibootmgr` (EFI stub, `loader install`)

It does not modify partitions, `/etc/fstab`, the CachyOS ISO, or your installed
system's kernel and initramfs.

## Supported versions

Only the latest release receives security fixes. The project is a shell script;
there are no backports.

## Reporting a vulnerability

Please do not open a public issue for security problems.

- Preferred: [GitHub Security Advisories](https://github.com/steaks-base/cachyos-diskboot/security/advisories/new)
- Include: affected version (`cachyos-diskboot version`), distribution,
  firmware, the command you ran and what happened.
- Do not include secrets. UUIDs are not secrets, but they identify your machine.

You can expect an initial response within a few days. Once a fix is available,
the advisory will be published together with the release.

## Scope

In scope:

- command injection or unintended file writes caused by crafted ISO file names,
  tags, paths or mirror responses
- writing outside the documented paths
- checksum verification being skipped or bypassable
- privilege issues (for example operating on user-controlled paths as root)

Out of scope:

- insecure defaults of the boot loaders or the firmware
- Secure Boot being disabled (documented, required for unsigned kernels)
- physical access attacks and attacks that already require root
- the CachyOS ISO itself; report those to the CachyOS project
- data loss caused by partitioning commands that the user runs manually

## Download integrity

The tool downloads the ISO over HTTPS from `--mirror` (default
`https://mirror.cachyos.org/ISO`) and verifies the publisher's SHA256 file
before writing any boot entry. If the checksum does not match, it stops before
touching the boot configuration; delete the downloaded file before retrying. It
does not verify the GPG signature; check it yourself if you need a stronger
trust chain:

```bash
gpg --verify cachyos-desktop-linux-260809.iso.sig
```
