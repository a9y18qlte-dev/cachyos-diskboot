# bash completion for cachyos-diskboot
# Install to /usr/share/bash-completion/completions/cachyos-diskboot

_cachyos_diskboot() {
  local cur prev words cword
  if declare -F _init_completion >/dev/null 2>&1; then
    _init_completion -n = || return
  else
    COMPREPLY=()
    cur=${COMP_WORDS[COMP_CWORD]}
    prev=${COMP_WORDS[COMP_CWORD - 1]}
  fi

  local commands="add remove list detect download loader help version"
  local loaders="systemd-boot grub limine refind efistub all"
  local iso_opts="--iso --download --edition --mirror --tag --force --with-ucode --legacy --no-copytoram --cow-size"
  local target_opts="--store --esp --boot --kernel-params --install-loader --no-grub-update --delete-iso"
  local general_opts="--firmware --disk --loader-id --dry-run --yes --verbose --quiet --config --no-color --help --version"

  case $prev in
    --iso | --store | --esp | --boot | --config)
      compopt -o filenames 2>/dev/null
      COMPREPLY=($(compgen -f -- "$cur"))
      return
      ;;
    --disk)
      COMPREPLY=($(compgen -W "$(lsblk -dpno NAME 2>/dev/null)" -- "$cur"))
      return
      ;;
    --edition)
      COMPREPLY=($(compgen -W "desktop handheld cli kde" -- "$cur"))
      return
      ;;
    --firmware)
      COMPREPLY=($(compgen -W "auto uefi bios" -- "$cur"))
      return
      ;;
    --mirror)
      COMPREPLY=($(compgen -W "$(printf '%s\n' 'https://mirror.cachyos.org/ISO')" -- "$cur"))
      return
      ;;
    --loader)
      COMPREPLY=($(compgen -W "$loaders" -- "$cur"))
      return
      ;;
    --cow-size)
      COMPREPLY=($(compgen -W "4G 8G 10G 16G" -- "$cur"))
      return
      ;;
  esac

  if ((cword == 1)); then
    COMPREPLY=($(compgen -W "$commands $loaders $iso_opts $target_opts $general_opts" -- "$cur"))
    return
  fi

  if [[ $cword -eq 2 && (${words[1]} == add || ${words[1]} == remove) ]]; then
    COMPREPLY=($(compgen -W "$loaders $iso_opts $target_opts $general_opts" -- "$cur"))
    return
  fi

  if [[ ${words[1]} == loader && $cword -eq 3 ]]; then
    COMPREPLY=($(compgen -W "$loaders" -- "$cur"))
    return
  fi

  COMPREPLY=($(compgen -W "$iso_opts $target_opts $general_opts" -- "$cur"))
}

complete -F _cachyos_diskboot cachyos-diskboot
