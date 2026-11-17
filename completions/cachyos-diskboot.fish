# fish completion for cachyos-diskboot
# Install to /usr/share/fish/vendor_completions.d/cachyos-diskboot.fish

set -l __cachyos_diskboot_commands add remove list detect download loader help version
set -l __cachyos_diskboot_loaders systemd-boot grub limine refind efistub all
set -l __cachyos_diskboot_editions desktop handheld cli kde

complete -c cachyos-diskboot -f

complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a add -d 'Copy or download the ISO and create boot entries'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a remove -d 'Remove the ISO entries and staged files'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a list -d 'List installed ISO entries'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a detect -d 'Show firmware, ESP, FAT partitions and loaders'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a download -d 'Download the latest CachyOS ISO'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a loader -d 'Install a boot loader'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a help -d 'Show help'
complete -c cachyos-diskboot -n "not __fish_seen_subcommand_from $__cachyos_diskboot_commands" \
    -a version -d 'Show the version'

# Boot loader arguments for add/remove and `loader install`.
complete -c cachyos-diskboot -n "__fish_seen_subcommand_from add remove loader install" \
    -a "$__cachyos_diskboot_loaders"

# Options.
complete -c cachyos-diskboot -l iso -r -F -d 'Use an existing ISO file'
complete -c cachyos-diskboot -l download -d 'Download the latest CachyOS ISO'
complete -c cachyos-diskboot -l edition -x -a "$__cachyos_diskboot_editions" -d 'ISO edition'
complete -c cachyos-diskboot -l mirror -x -d 'Mirror base URL'
complete -c cachyos-diskboot -l tag -x -d 'Entry tag'
complete -c cachyos-diskboot -l force -d 'Overwrite existing ISO and entries'
complete -c cachyos-diskboot -l with-ucode -d 'Use separate microcode images'
complete -c cachyos-diskboot -l legacy -d 'Add a nomodeset legacy entry'
complete -c cachyos-diskboot -l no-copytoram -d 'Do not pass copytoram=auto'
complete -c cachyos-diskboot -l cow-size -x -d 'Overlay size (for example 10G)'
complete -c cachyos-diskboot -l store -r -F -d 'FAT32 partition that holds the ISO'
complete -c cachyos-diskboot -l esp -r -F -d 'ESP mountpoint'
complete -c cachyos-diskboot -l boot -r -F -d 'Boot directory'
complete -c cachyos-diskboot -l kernel-params -x -d 'Extra kernel parameters'
complete -c cachyos-diskboot -l install-loader -d 'Install the selected loader'
complete -c cachyos-diskboot -l no-grub-update -d 'Do not run grub-mkconfig'
complete -c cachyos-diskboot -l delete-iso -d 'With remove: also delete the ISO'
complete -c cachyos-diskboot -l firmware -x -a 'auto uefi bios' -d 'Firmware mode'
complete -c cachyos-diskboot -l disk -r -d 'Disk for BIOS installs'
complete -c cachyos-diskboot -l loader-id -x -d 'Loader and NVRAM label'
complete -c cachyos-diskboot -l loader -x -a "$__cachyos_diskboot_loaders" -d 'Boot loader'
complete -c cachyos-diskboot -l dry-run -d 'Print commands and file contents'
complete -c cachyos-diskboot -s y -l yes -d 'Do not ask for confirmation'
complete -c cachyos-diskboot -s v -l verbose -d 'Verbose output'
complete -c cachyos-diskboot -s q -l quiet -d 'Less output'
complete -c cachyos-diskboot -l config -r -F -d 'Configuration file'
complete -c cachyos-diskboot -l no-color -d 'Disable colored output'
complete -c cachyos-diskboot -s h -l help -d 'Show help'
complete -c cachyos-diskboot -s V -l version -d 'Show the version'
