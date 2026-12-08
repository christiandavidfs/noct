# Noga Linux — hoja de ruta

Objetivo: una distro CachyOS con el escritorio Rakia que se pueda instalar sin miedo,
actualizar sin romperse y usar sin tocar la terminal. Esta lista está ordenada por
impacto, no por dificultad.

## Fase 0 — Base usable (en curso)

- [x] ISO live BIOS/UEFI con Umbriel + Noctalia + Noct.
- [x] Instalador Calamares offline con GRUB (BIOS/UEFI).
- [x] Capa de compatibilidad (`noct compat`, `noct msg`) ante updates de Umbriel/Noctalia.
- [x] Renderizado software cuando no hay GL por hardware (VMware, QEMU, `nomodeset`).
- [x] Instalador localiza el squashfs en Ventoy, YUMI y USB quemado.
- [x] Brave, Thunar, mousepad, `gvfs`.
- [x] Repositorios de CachyOS/Arch disponibles desde el primer arranque.
- [x] Widget `noct/effects` instalado y habilitado por defecto.
- [ ] Verificar en hardware real: Wi-Fi, suspensión, teclas de brillo, dos monitores.

## Fase 1 — Confianza y seguridad

- [x] **Greeter real**: Noctalia Greeter con contraseña en el sistema instalado;
      `noga-greetd --autologin` queda como opción explícita (live sí).
- [x] **LUKS2 probado de punta a punta**: instalación y arranque con GRUB + keyfile en
      initramfs en QEMU. Quedan teclado español en el prompt de GRUB, TRIM y hibernación.
- [ ] **Secure Boot**: `sbctl`, claves propias, firma de GRUB/kernel en el instalador y
      documentación del enrolado. Bloqueado: hace falta una clave de firma y hardware.
- [ ] **ISOs firmadas**: minisign/GPG sobre ISO y `SHA256SUMS`, publicadas en la release.
      Bloqueado: hace falta la clave de firma.
- [x] **Cortafuegos por defecto** (`ufw`): denegar entrada, permitir salida.
- [ ] Revisar permisos del usuario live y sudoers antes de cada release.

## Fase 2 — Instalador de verdad

- [x] Instalar **junto a Windows/otro Linux** (alongside + resize) además de borrar disco,
      reemplazar una partición o particionado manual. Probado con resize real en QEMU.
- [x] **Swap explícito**: swapfile opcional en la página de particionado.
- [x] **Sistemas de archivos con consecuencias**: ext4 por defecto; btrfs/xfs disponibles
      y snapshots cuando la raíz es btrfs.
- [x] **Hostname y zona horaria** seleccionables (Madrid solo como propuesta).
- [x] **Grupos de paquetes**: navegador/oficina/gaming/dev desde los repos (requieren red).
- [x] **Preflight**: espacio, batería, red, Secure Boot; avisos antes de formatear.
- [x] Resumen del instalador con el dispositivo real (`/dev/vda`, `/dev/nvme0n1`, …).
- [x] **Editor de arranque** (`Noga Boot`): elige el kernel por defecto de GRUB
      (`GRUB_TOP_LEVEL`) o systemd-boot, con backup y rollback; Limine pendiente.

## Fase 3 — Actualizaciones reversibles

- [x] btrfs + **snapper** + **grub-btrfs**: snapshots y entradas de rollback en GRUB
      cuando la raíz es btrfs (paquetes, config y hook del instalador).
- [x] **Panel de sistema** (`Noga System`): estado, kernel, GPU, disco, servicios,
      actualizaciones, firewall, Secure Boot y reinicio pendiente; abre
      `cachy-update` y el editor de arranque.
- [x] **Panel de snapshots** (`Noga Snapshots`): listar, crear, borrar y restaurar
      `/etc` con snapshot de seguridad previo; limpieza masiva y selección manual con
      protección de extremos e importantes, caché sin contraseña y guía para arrancar
      un snapshot desde GRUB.
- [ ] Badge en la barra y notificación cuando hay actualizaciones o reinicio pendiente.
- [ ] Probar el rollback completo de punta a punta (snapshot → GRUB → sistema
      anterior) y documentar los pasos por tipo de arranque.

## Fase 4 — Hardware

- [x] **Noga Welcome** (zenity): actualizar, drivers con `chwd`, LibreOffice, gaming,
      desarrollo y documentación. Multilib habilitado para Steam.
- [x] `fwupd` + `fwupd-refresh.timer`.
- [x] `power-profiles-daemon` habilitado.
- [x] Impresión: `cups` con socket habilitado y `system-config-printer`.
- [ ] Bluetooth con interfaz (Noctalia) y emparejamiento probado.
- [ ] Optimus/`prime-run` documentado y probado en portátil híbrido.
- [ ] Matriz de pruebas: Intel, AMD, NVIDIA, Wi-Fi, Ethernet, suspend/lid,
      monitores (dos y tres).

## Fase 5 — Pulido

- [x] **Plymouth** con tema Rakia y **tema de GRUB** con la marca Kepler; el
      instalador añade el hook y `splash` al initramfs.
- [ ] Greeter de Noctalia con la marca Kepler.
- [ ] Bloqueo de pantalla al suspender y al cerrar sesión.
- [x] Documentación offline en `/usr/share/doc/noga` (README, INSTALL, ROADMAP).
- [x] **Alt+Tab global**: HUD 3D con todas las ventanas de todos los monitores y
      workspaces, orden por uso reciente y salto directo (Quickshell).
- [x] **Panel de pantalla** (**Noga Display**, `Mod+Shift+M`): mapa de disposición,
      resolución, refresco, rotación, posición exacta y monitor por defecto para las
      ventanas nuevas.
- [x] Fuentes Inter/Noto, iconos Papirus, cursores Adwaita, sonidos freedesktop y
      OSD coherente con el tema de Noctalia.
- [x] Fondos propios (orbital, chrome, particles, Kepler) y pantalla de bienvenida.

## Fase 6 — Ingeniería y distribución

- [x] **Repo `[rakia]`**: `rakia-tools`, `rakia-branding`, `rakia-config`,
      `noct-bin` y `rakia-desktop`; la ISO instala los paquetes locales y deja los
      archivos bajo pacman.
- [x] Firmar paquetes y base de datos, publicar el repo en GitHub Pages y probar
      una instalación remota con `SigLevel = Required DatabaseOptional`.
- [ ] Configurar e importar la clave en el sistema instalado de la VM y probar un
      `pacman -Syu` real.
- [x] CI que construye los paquetes `[rakia]` y el repositorio en un contenedor
      Arch, con artefactos descargables.
- [x] Workflow de CI que construye la ISO en tags/manual con la imagen CachyOS y
      la sube como artefacto.
- [ ] **Smoke test en QEMU** en CI: arranque BIOS y UEFI, llegada al escritorio,
      instalación desatendida y arranque del sistema instalado.
- [x] `shellcheck`, `clippy`, `cargo test` y `bash -n` en CI.
- [ ] `build.sh --check` dentro de un contenedor Arch/CachyOS en CI.
- [ ] Versionado por fecha, changelog y notas de release generadas.
- [ ] Espejo/torrent además de GitHub Releases.
- [x] Inventario de paquetes (`.pkglist.txt`) junto a la ISO; firma opcional con
      `NOCT_SIGN_KEY` (minisign).
- [ ] Build reproducible verificado (`SOURCE_DATE_EPOCH` ya está).

## Pendiente de probar (VM o segundo disco)

Estas funciones están implementadas pero necesitan una prueba real antes de
publicar la próxima release. No bloquean el desarrollo; bloquean la publicación.
Marcar solo después de verificarlas en una VM con btrfs o en un disco secundario.

### Snapshots

- [ ] `noga-snapshots-cache.timer` genera `/run/noga-system/snapshots.json` al
      arrancar y cada 5 minutos; el panel abre sin pedir contraseña.
- [ ] Crear un snapshot desde el panel con descripción y verlo en `snapper list`.
- [ ] Borrar uno individualmente y en bloque con **Limpieza automática**,
      comprobando que se conservan el más antiguo, el más reciente, los
      importantes, los activos y los pares pre/post.
- [ ] Selección manual: casillas, candados en los protegidos y borrado de varios.
- [ ] Restaurar `/etc` desde un snapshot: se crea el snapshot de seguridad y solo
      cambian archivos de configuración.
- [ ] Probar `--scope all` únicamente en una VM desechable.
- [ ] Arrancar un snapshot desde GRUB (`grub-btrfs`) y documentar el rollback
      completo en un sistema con `rootflags=subvol=@`.

### Paneles y acciones

- [ ] Atajos `Mod+Shift+B`, `Mod+Shift+I`, `Mod+Shift+H` y `Mod+Shift+M`.
- [ ] Panel de pantalla y monitor por defecto en la ISO instalada (Umbriel r1813).
- [ ] Scroll y barra visible en Noga System y Noga Snapshots con contenido largo.
- [ ] **Actualizar** abre `cachy-update`; **Reiniciar** pide confirmación;
      **Cambiar kernel** abre Noga Boot.
- [ ] `pkexec` encuentra `/usr/local/bin/noga-system` en el sistema instalado,
      no solo en el host de desarrollo.

### Repositorio y paquetes

- [ ] `packaging/build.sh` genera los cinco paquetes y `rakia.db` en un host
      limpio (sin depender de `RAKIA_SRC`).
- [ ] Calamares instala `rakia-desktop` desde `/usr/share/rakia/repo` y los
      archivos quedan bajo pacman (`pacman -Qo /usr/local/bin/noga-system`).
- [ ] `pacman -Syu` actualiza `rakia-tools`/`rakia-branding` sin tocar
      configuraciones de usuario.
- [x] Repo remoto de GitHub Pages responde y `pacman -Sy` lo ve.
- [x] Atajos de workspace compatibles con Umbriel r1813 (selector posicional) y r1890+ (`--index`) mediante `rakia-workspace`.
- [x] Paquetes y base de datos firmados; clave pública en `rakia-tools`.
- [ ] CI de paquetes en GitHub Actions.
- [ ] CI de ISO en tag/manual.
- [ ] Smoke test de la ISO en QEMU.

### Apariencia y arranque

- [ ] Plymouth muestra el logo de Rakia y el spinner en el sistema instalado
      (el live no lo usa) y no rompe el prompt de LUKS.
- [ ] Tema de GRUB: fondo Kepler, menú legible a la derecha, fuente Rakia y
      timeout correcto en BIOS y UEFI.
- [ ] Inter/Noto, Papirus-Dark, cursores Adwaita y sonidos freedesktop en Thunar,
      mousepad, Brave y apps GTK.
- [ ] Splash de Syslinux legible en el live (texto encima del fondo oscuro).

### ISO e instalador

- [ ] Construir la ISO con `python`, `pciutils`, `pacman-contrib`, las unidades de
      caché y los plugins habilitados.
- [ ] Instalar en VM BIOS y UEFI; comprobar que los tres paneles y sus atajos
      funcionan tras el primer arranque.
- [ ] Instalar con btrfs y verificar que el timer existe, arranca y llena la caché.
- [ ] Revalidar LUKS2 + GRUB con los cambios nuevos.
- [ ] Hardware real: Wi-Fi, suspensión, brillo y dos/tres monitores.

### Bloqueado

- [ ] Secure Boot y firma de la ISO: requieren claves de firma y hardware.

## Opcionales (no bloquean)

- **AdGuard DNS**: filtrado de anuncios a nivel de sistema. Aplazado por el riesgo de
  romper portales cautivos y redes con DNS propio; si se retoma, hacerlo como opción
  explícita en el welcome, no por defecto.

## Decisiones abiertas

- **Kernel**: seguir con `linux` de Arch o pasar a `linux-cachyos` (+ variante NVIDIA).
  Más rendimiento y coherencia con CachyOS; más superficie de fallo con drivers.
- **Flatpak/Flathub**: cómodo para apps que no están en repos, pero rompe la promesa
  offline y añade otra fuente de actualizaciones.
- **Firewall**: activarlo por defecto puede romper servicios locales (KDE Connect, juegos);
  decidir reglas antes de activarlo.
- **Autologin**: conveniencia en live, riesgo en disco. Propuesta: preguntar en Calamares.

## Criterio de “state of the art”

1. Se instala en BIOS y UEFI, con o sin Secure Boot, sin tocar la terminal.
2. Un update no puede dejar el sistema sin arrancar: snapshot o rollback.
3. El escritorio sobrevive a updates de Umbriel/Noctalia sin pasos manuales.
4. Todo lo que hace falta para empezar (navegador, archivos, ajustes, drivers) está
   instalado o a un clic.
5. Cada release está firmada, probada en VM y publicada con changelog.
