# cachyos-diskboot

[![CI](https://github.com/steaks-base/cachyos-diskboot/actions/workflows/ci.yml/badge.svg)](https://github.com/steaks-base/cachyos-diskboot/actions/workflows/ci.yml)
[![Licencia: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Arranca la **ISO live de CachyOS desde un disco interno**, sin USB, con
**cualquier** gestor de arranque: systemd-boot, GRUB, Limine, rEFInd o EFI stub.

Read this in: [English](README.md)

---

## Qué hace

1. Descarga (o copia) una ISO de CachyOS a una partición FAT32 del disco interno.
2. Verifica el SHA256 publicado.
3. Extrae el kernel y el initramfs que la ISO necesita para arrancar.
4. Escribe las entradas de arranque para los gestores que ya usas.
5. Al reiniciar eliges **CachyOS Live ISO** y arranca el sistema live tal como
   si hubieras usado un USB: instalador, escritorio y todo.

La ISO se queda en el disco y el sistema live la usa mediante el mecanismo
`img_dev`/`img_loop` de archiso. No se modifica la ISO y tu sistema actual sigue
arrancando normalmente.

Caso típico: ya usas Linux, quieres instalar CachyOS y no tienes un USB libre
(o escribirlo tarda demasiado).

> [!WARNING]
> Esta herramienta **no** crea ni redimensiona particiones. Necesitas una
> partición FAT32 montada con espacio libre suficiente (4 GiB sobran). Haz copia
> de seguridad antes de tocar particiones y deja la instalación real al
> instalador de CachyOS.

## Requisitos

- Linux con bash 5+, `util-linux`, `coreutils`, `findmnt`, `blkid`, `lsblk`
- `curl` y `sha256sum` para descargas y verificación de checksum
- `libarchive` (`bsdtar`) para leer la ISO y extraer el kernel
- Uno de: `systemd` (bootctl), `grub`, `limine`, `refind`
- UEFI para systemd-boot, rEFInd y EFI stub; GRUB y Limine funcionan en UEFI y BIOS
- Una **partición FAT32 montada** con ~4 GiB libres para la ISO (el ESP también
  vale, pero normalmente es demasiado pequeño)
- Secure Boot desactivado, o una cadena de arranque firmada (la ISO live y los
  kernels extraídos no están firmados)

En CachyOS/Arch:

```bash
sudo pacman -S --needed libarchive curl
```

## Inicio rápido

### 1. Prepara una partición FAT32

Si ya tienes una partición FAT32 montada con 4 GiB libres, sáltate este paso y
usa su punto de montaje como `--store`.

Lo seguro es crear una partición **nueva** en espacio libre. No encojas un
sistema de archivos raíz montado y en uso. Ejemplo para un disco GPT con espacio
libre al final (`/dev/nvme0n1` — cámbialo por tu disco):

```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
sudo sgdisk --new=0:0:+4G --typecode=0:0700 --change-name=0:CACHYISO /dev/nvme0n1
sudo partprobe /dev/nvme0n1
sudo mkfs.vfat -F 32 -n CACHYISO /dev/nvme0n1pN   # N es la partición nueva
sudo mkdir -p /mnt/cachyiso
sudo mount /dev/nvme0n1pN /mnt/cachyiso
```

`0700` es el tipo "Microsoft basic data", que funciona bien para un almacén
FAT32. Si prefieres usar el ESP como almacén, pasa `--store /boot/efi` y
comprueba que tenga espacio suficiente.

### 2. Añade la ISO live al menú de arranque

```bash
git clone https://github.com/steaks-base/cachyos-diskboot.git
cd cachyos-diskboot
sudo ./install.sh              # o: sudo make install

sudo cachyos-diskboot detect   # comprueba ESP, almacén y gestores
sudo cachyos-diskboot add --download --store /mnt/cachyiso
```

`add` sin nombre de gestor configura **todos los gestores detectados**. El EFI
stub nunca se autodetecta porque no tiene menú: solo se configura si lo nombras
explícitamente. Para elegir un gestor explícitamente:

```bash
sudo cachyos-diskboot add systemd-boot --iso ~/Descargas/cachyos-desktop-linux-260809.iso --store /mnt/cachyiso
sudo cachyos-diskboot add grub         --download --store /mnt/cachyiso
sudo cachyos-diskboot add limine       --download --store /mnt/cachyiso
sudo cachyos-diskboot add refind       --download --store /mnt/cachyiso
sudo cachyos-diskboot add efistub      --download --store /mnt/cachyiso
```

### 3. Arranca

Reinicia y elige **CachyOS Live ISO (<tag>)** en el menú. La entrada inicia el
entorno live normal de CachyOS; ejecuta el instalador desde ahí.

### 4. Limpia después de instalar CachyOS

```bash
sudo cachyos-diskboot remove --tag cachyos-desktop-linux-260809 --delete-iso
```

Se eliminan las entradas de arranque y los kernels extraídos. Tu instalación de
CachyOS no se toca. La partición FAT32 no se borra; elimínala o reutilízala
cuando ya no la necesites.

## Instalación desde el AUR (no oficial)

`cachyos-diskboot-git` está empaquetado para el AUR. Es un paquete **no
oficial**: no tiene relación con CachyOS.

```bash
paru -S cachyos-diskboot-git
# o
yay -S cachyos-diskboot-git
```

El paquete instala los mismos archivos que `sudo make install` (`PREFIX=/usr`)
y compila desde el último commit, así que `pkgver` cambia con cada commit. Los
gestores de arranque son dependencias opcionales: instala solo los que uses.

Para compilarlo o publicarlo tú mismo:
[packaging/aur/README.md](packaging/aur/README.md).

## Cómo arranca la ISO

El kernel live se inicia con los parámetros que archiso espera cuando el medio
no es un CD/USB:

| Parámetro | Valor |
| --- | --- |
| `archisobasedir` | `arch` (detectado de la ISO) |
| `img_dev` | `UUID=<UUID del almacén FAT32>` |
| `img_loop` | `/cachyos/<nombre-de-la-iso>.iso` (absoluto desde la raíz del almacén) |
| `cow_spacesize` | `10G` por defecto |
| `copytoram` | `auto` por defecto |

Cada gestor recibe la ISO de la forma que entiende:

| Gestor | Firmware | Mecanismo |
| --- | --- | --- |
| systemd-boot | UEFI | Kernel + initramfs en `ESP/cachyos/<tag>/`, entradas en `ESP/loader/entries/` |
| GRUB | UEFI, BIOS | `loopback loop` dentro de la ISO desde `/etc/grub.d/40_cachyos_iso` |
| Limine | UEFI, BIOS | Kernel + initramfs en el almacén FAT, rutas `uuid(<uuid-fs>):/...` en `limine.conf` (ESP o almacén) |
| rEFInd | UEFI | Kernel + initramfs en `ESP/cachyos/<tag>/`, `menuentry` en `refind.conf` |
| EFI stub | UEFI | Kernel copiado como `.efi`, entrada NVRAM con `efibootmgr` (explícito) |

Detalles y ejemplos generados: [docs/BOOTLOADERS.md](docs/BOOTLOADERS.md).
Funcionamiento interno: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Comandos

| Comando | Qué hace |
| --- | --- |
| `add [gestor]` | Copia/descarga la ISO y crea entradas (por defecto: todos los detectados) |
| `remove [gestor]` | Elimina entradas y kernels extraídos |
| `list` | Muestra las ISO y las entradas instaladas |
| `detect` | Muestra firmware, ESP, particiones FAT y gestores detectados |
| `download` | Descarga la última ISO de CachyOS al almacén |
| `loader install NOMBRE` | Instala un gestor (`systemd-boot`, `grub`, `limine`, `refind`, `efistub`) |
| `help`, `version` | Ayuda y versión |

Ejecuta `cachyos-diskboot --help` para ver todas las opciones. Las más útiles:

```text
--iso RUTA            usa una ISO existente en vez de descargarla
--download            descarga la última ISO de CachyOS
--edition NOMBRE      desktop (por defecto), handheld, cli o kde
--store RUTA          partición FAT32 montada que guarda la ISO
--esp RUTA            punto de montaje del ESP (autodetectado por defecto)
--tag NOMBRE          etiqueta de la entrada (por defecto: el nombre de la ISO)
--with-ucode          usa las imágenes de microcódigo separadas de la ISO
--legacy              añade una entrada nomodeset de respaldo
--no-copytoram        no pasar copytoram=auto
--cow-size TAMAÑO     tamaño del overlay escribible (por defecto 10G)
--kernel-params TEXTO parámetros extra del kernel
--install-loader      instala el gestor elegido si falta
--dry-run             muestra comandos y contenido, no cambia nada
--yes                 sin confirmación
```

### Instalar un gestor de arranque

La herramienta también puede instalar el gestor:

```bash
sudo cachyos-diskboot loader install systemd-boot
sudo cachyos-diskboot loader install grub --firmware uefi
sudo cachyos-diskboot loader install grub --firmware bios --disk /dev/sda
sudo cachyos-diskboot loader install limine
sudo cachyos-diskboot loader install refind
sudo cachyos-diskboot loader install efistub
```

Instalar un gestor sobrescribe o registra entradas EFI. Revisa antes la salida
de `detect` y conserva un USB live o tus entradas actuales hasta comprobar que
la nueva configuración arranca.

## Archivo de configuración

Los ajustes opcionales van en `/etc/cachyos-diskboot.conf`:

```bash
STORE=/mnt/cachyiso
COW_SIZE=16G
LEGACY=1
```

Mira [config/cachyos-diskboot.conf.example](config/cachyos-diskboot.conf.example).
Las opciones de línea de comandos siempre tienen prioridad sobre el archivo.

## ¿Por qué FAT32 y no un sistema de archivos Linux normal?

El firmware, systemd-boot, Limine y rEFInd necesitan leer el kernel desde FAT.
Usar una sola partición FAT32 para la ISO hace además que el almacén sea visible
desde todos los gestores y desde el entorno live. FAT32 no admite archivos de
más de 4 GiB, así que la herramienta rechaza ISOs de 4 GiB o más (la ISO actual
de CachyOS desktop ocupa ~3 GiB).

## Solución de problemas

Mira [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). Causas habituales:

- La ISO está en una partición que no está montada (o no es FAT32).
- El kernel live no encuentra la ISO: cambió el UUID del almacén o la ruta de `img_loop`.
- Las entradas de GRUB no aparecen: no se ejecutó `grub-mkconfig` sobre el
  `grub.cfg` activo.
- Secure Boot está activo y la cadena de arranque no está firmada.

## Desarrollo

```bash
make test     # pruebas herméticas: ISO falsa, gestores falsos, sin root
make lint     # ShellCheck
make check    # ambas
```

La suite construye una ISO archiso falsa (un tar con la misma estructura
interna), simula `bootctl`, `grub-install`, `limine` y `efibootmgr`, y prueba
todos los backends. No descarga ninguna ISO ni necesita root.

- [CONTRIBUTING.md](CONTRIBUTING.md)
- [CHANGELOG.md](CHANGELOG.md)
- [SECURITY.md](SECURITY.md)
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)

## Estructura del proyecto

```text
bin/cachyos-diskboot        punto de entrada de la CLI
lib/common.sh               logs, helpers run/write, validaciones
lib/state.sh                valores por defecto y estado compartido
lib/detect.sh               detección de firmware, ESP, almacén y gestores
lib/iso.sh                  espejos, descarga, verificación, inspección, extracción
lib/cmdline.sh              línea de comandos loopback de archiso
lib/entries.sh              bloques marcados, staging, helpers de efibootmgr
lib/loaders/*.sh            un backend por gestor de arranque
tests/run.sh                suite de pruebas herméticas
packaging/aur/              paquete no oficial del AUR y script de publicación
docs/                       internals, notas por gestor, solución de problemas
completions/                completado para bash, zsh y fish
```

## Licencia

MIT. CachyOS, Arch Linux, GRUB, Limine, rEFInd y systemd-boot pertenecen a sus
respectivos proyectos; esta herramienta solo escribe configuración para ellos.
