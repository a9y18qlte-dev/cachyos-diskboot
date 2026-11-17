# Contributing

Thanks for taking the time to improve `cachyos-diskboot`.

## Before you start

- For anything larger than a typo, open an issue first so we can agree on the
  approach.
- Never test on a disk you cannot afford to lose. Use a virtual machine or a
  spare disk when you touch boot loaders.
- The tool always writes as root. Read `--dry-run` output before executing.

## Requirements

- bash 5.1 or newer
- `shellcheck` (`pacman -S shellcheck`)
- `libarchive` (`pacman -S libarchive`) for the ISO code paths
- Optional, for manual testing: `qemu`, a CachyOS ISO, `efibootmgr`

## Development

```bash
git clone https://github.com/steaks-base/cachyos-diskboot.git
cd cachyos-diskboot
make check          # ShellCheck + the hermetic test suite
bash tests/run.sh   # tests only
make lint           # ShellCheck only
```

The test suite is hermetic: it builds a fake ISO (a tar with the archiso
layout), fakes `bootctl`, `grub-install`, `grub-mkconfig`, `limine`,
`refind-install` and `efibootmgr`, and writes to a temporary directory. It does
not download the ISO, does not need root and does not touch your boot
configuration. Every new option or loader behavior should come with a test.

To test against a real ISO and a real FAT32 partition, use the read-only
integration script (everything runs with `--dry-run`):

```bash
sudo CACHYOS_DISKBOOT_ISO=/path/to/cachyos.iso \
     CACHYOS_DISKBOOT_STORE=/mnt/cachyiso \
     tests/integration.sh

# or, with the same environment variables:
make integration
```

`CACHYOS_DISKBOOT_ESP` and `CACHYOS_DISKBOOT_LOADERS` restrict the run to one
ESP and a subset of loaders.

## Style

- bash only, no external runtime dependencies beyond the ones documented in the
  README.
- `set -Eeuo pipefail` in executables; libraries are sourced.
- Quote every expansion. Prefer `[[ ]]` over `[ ]`.
- Keep functions small and named after what they do (`detect_*`, `iso_*`,
  `loader_<key>_*`).
- User-facing messages go through `info`, `warn`, `error`, `success` or `die`.
  Do not print raw output from destructive commands.
- Every change must pass `shellcheck -x` at the default severity, with no new
  ignores. A justified ignore needs a comment on the same line.
- Do not add dependencies on `sudo`, `pacman` or Arch-specific paths in library
  code; only in `loader install`, and only behind `need_cmd`.

## Adding a boot loader backend

1. Create `lib/loaders/<name>.sh` with three functions:

   ```bash
   loader_<key>_add()      # write entries (called by `add`)
   loader_<key>_remove()   # remove entries (called by `remove`)
   loader_<key>_install()  # install the loader (called by `loader install`)
   ```

   `<key>` is the loader name with dashes replaced by underscores
   (`systemd_boot`).

2. Use the shared helpers: `stage_kernels_on_esp`, `stage_kernels_on_store`,
   `stage_combined_initramfs`, `write_block`, `remove_block`,
   `efi_create_entry`. Do not duplicate staging logic.

3. Add the loader to `all_loaders()` and `loader_key()` in
   `bin/cachyos-diskboot`, to `detect.sh` (`loader_available`,
   `detect_loaders`), and to the help text.

4. Add tests to `tests/run.sh` covering the generated file and the removal.

5. Document the mechanism in `docs/BOOTLOADERS.md` and the firmware support in
   the README tables.

## Commits

Use short imperative subjects, optionally with a scope:

```text
feat(limine): create limine.conf when it does not exist
fix(grub): regenerate the configured grub.cfg
docs: explain the 4 GiB FAT32 limit
test: cover the EFI stub NVRAM labels
```

Keep unrelated changes out of the same commit. Mention behavior changes in
`CHANGELOG.md` under `Unreleased`.

## Pull requests

- Run `make check` and paste the result.
- Describe what you tested (distro, firmware, loader, ISO version) and what you
  could not test.
- Link the issue the pull request closes.
- Update the docs when a user-visible option, file path or behavior changes.

## License

Contributions are accepted under the MIT license (see `LICENSE`).
