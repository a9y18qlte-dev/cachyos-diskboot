# AUR packaging

This directory holds the Arch User Repository (AUR) package for
`cachyos-diskboot`. It is an **unofficial** package: it is not affiliated with
CachyOS, Arch Linux or the AUR.

| File | Purpose |
| --- | --- |
| `cachyos-diskboot-git/PKGBUILD` | Package definition (builds from the git repository) |
| `cachyos-diskboot-git/.SRCINFO` | Metadata consumed by the AUR web interface and helpers |

The package is called `cachyos-diskboot-git` because it builds from the latest
commit. `pkgver()` produces `r<commit-count>.<short-sha>`, so every new commit
in the repository becomes a new package version.

## Build and install locally

`makepkg` refuses to run as root. Run it as your normal user:

```bash
cd packaging/aur/cachyos-diskboot-git
makepkg -f            # build only
makepkg -si           # build, then install with pacman
```

Inspect the result before installing:

```bash
namcap PKGBUILD
namcap cachyos-diskboot-git-*.pkg.tar.zst
```

`namcap` comes from the `namcap` package (optional, but recommended).

## Publish to the AUR

### 1. Create an AUR account and register an SSH key

The AUR has no web upload: packages are pushed over SSH.

1. Create an account at <https://aur.archlinux.org/register/> and confirm the
   email.
2. Generate an SSH key if you do not have one:

   ```bash
   ssh-keygen -t ed25519 -C "aur@$(hostname)"
   ```

3. Copy the **public** key (`~/.ssh/id_ed25519.pub`) into
   <https://aur.archlinux.org/account/> → *SSH Public Key*.
4. Check that authentication works:

   ```bash
   ssh -T aur@aur.archlinux.org
   ```

   A welcome message means the key is accepted (the AUR closes the shell, so a
   non-zero exit code is normal).

### 2. Publish

From the repository root:

```bash
scripts/aur-publish.sh --dry-run   # show what would happen
scripts/aur-publish.sh
```

The script:

1. regenerates `.SRCINFO` with `makepkg --printsrcinfo`;
2. checks that the source URL in the PKGBUILD is publicly reachable;
3. verifies SSH access to the AUR;
4. clones `ssh://aur@aur.archlinux.org/cachyos-diskboot-git.git` into a
   temporary directory (or initializes it when the package does not exist yet);
5. commits the updated `PKGBUILD` and `.SRCINFO`;
6. pushes to `master`.

The first push creates the package on the AUR. Afterwards the package appears
at <https://aur.archlinux.org/packages/cachyos-diskboot-git>.

Useful options:

```text
--dry-run              print the planned actions, change nothing
--message TEXT         custom commit message
--skip-url-check       do not require the source URL to be reachable
--keep-temp            keep the temporary clone (useful for debugging)
```

### 3. Update the package

After a new commit in this repository, run the same script again. `pkgver()`
picks up the new commit automatically:

```bash
scripts/aur-publish.sh
```

Users update with their AUR helper:

```bash
paru -S cachyos-diskboot-git
# or
yay -S cachyos-diskboot-git
```

## Notes

- The AUR only hosts the recipe (`PKGBUILD` and `.SRCINFO`), never binaries.
  Users build the package on their own machine.
- The `source=` URL must stay publicly reachable. If the repository is private
  or returns 404 anonymously, every user's build fails.
- Keep `pkgrel` at `1` for `-git` packages: the commit count in `pkgver` already
  changes on every commit.
- Shell completions, documentation and the `/etc` example config are installed
  by `make install`, which the PKGBUILD calls.
- Boot loaders are **optional** dependencies: the tool only needs the ones the
  user actually has.
