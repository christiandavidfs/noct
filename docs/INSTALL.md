# Installation guide

**English** · [Español](INSTALL.es.md)

This guide covers two things:

1. installing **Noct** on an existing Wayland desktop;
2. building, booting and testing **Noga Linux**, the reference live ISO.

If you only want the integration layer, start with [Noct](#noct). If you want the full
desktop, jump to [Noga Linux](#noga-linux).

---

## Noct

### Requirements

- Linux with Wayland (Niri, Umbriel, Hyprland, Sway…).
- Noctalia and Umbriel. The installer can install or update both.
- `git`, `curl` and a normal user with `sudo` access.
- Rust 1.80+ to build `noct`. The installer bootstraps Rust with `rustup` if it is missing.
- A running Noctalia session for runtime commands (`noctalia msg ...`).

### Quick install

```bash
git clone https://github.com/christiandavidfs/noct.git
cd noct

# 1. See the full plan without touching the system
./install.sh --dry-run

# 2. Install/update Noctalia, Umbriel, Noct and the Noctalia plugin
./install.sh --wallpaper fixed
```

`install.sh` is idempotent: running it again updates what is already there. It installs
`noct` in `~/.local/bin` by default and keeps its configuration in `~/.config/noct`.

After it finishes, log out and log back in selecting **Umbriel** as the session. If you
prefer to keep your current compositor, Noct also works with Niri; the bridge and keybind
commands are compositor-aware.

### What the installer does

- installs or updates Noctalia and Umbriel (package, repository or source build depending
  on the distribution);
- builds and installs the `noct` CLI;
- installs the Noctalia plugin `noct/effects` and enables its control-center tile;
- writes the managed Umbriel fragments (`~/.config/umbriel/noct/*`);
- configures the screenshot keybinds when they are free;
- applies the wallpaper mode you chose (`fixed` by default).

### Post-install checks

```bash
noct doctor
noct wallpaper status
noct effects current
noctalia msg panel-toggle noct/effects:panel
```

`noct doctor` reports missing pieces (Noctalia socket, greeter, Umbriel includes, plugin
state) and can repair some of them with `noct doctor --fix`.

### Installer options

| Option | Meaning |
| --- | --- |
| `--dry-run` | Print commands without running them |
| `--yes` | Do not ask for confirmation |
| `--lang en\|es` | Output language (default: system locale) |
| `--user` | Install Noctalia/Umbriel under `~/.local` (no sudo for them) |
| `--prefix PATH` | Noct install prefix (default `~/.local`) |
| `--system-prefix PATH` | Noctalia/Umbriel prefix (default `/usr/local`) |
| `--no-system` | Skip system dependency installation |
| `--no-noctalia` | Do not install/update Noctalia |
| `--no-umbriel` | Do not install/update Umbriel |
| `--no-udisks` | Skip automatic USB/removable drive mounting |
| `--keep-greeter-logo` | Keep the Noctalia greeter logo (hidden by default) |
| `--from-source` | Build Noctalia and Umbriel from source |
| `--wallpaper fixed\|bing-daily` | Wallpaper mode |
| `--wallpaper-path PATH` | Fixed wallpaper to apply |
| `--with-greeter` | Install `noctalia-greeter` (does not configure greetd) |
| `--no-migrate` | Do not migrate old Umbriel keybind syntax |

The installer follows the system locale and also accepts `--lang en` or `--lang es`.

### Removable drives

The installer sets up `udisks2` + `udiskie` with a user service, so USB sticks and
external SSDs are detected and mounted under `/run/media/$USER`. It also adds a
polkit rule for users in the `wheel` group (local, active session). Disable it with
`--no-udisks`.

### Greeter

If `noctalia-greeter` is installed, the installer sets `hide_logo = true` in
`/var/lib/noctalia-greeter/greeter.toml`, so the Noctalia owl does not appear on the
login screen. It applies the next time the greeter starts. Use
`--keep-greeter-logo` to keep it. The greeter is not part of the live Noga
ISO, which logs in automatically.

### Distribution notes

| Distribution | What the installer uses |
| --- | --- |
| Arch | `noctalia` from the official repositories, `umbriel-git` from AUR (`paru`/`yay`) |
| Debian/Ubuntu | Noctalia APT repository, backports when needed, `xdg-desktop-portal-umbriel` |
| Fedora | `noctalia`, Terra’s `umbriel-nightly`, source-build fallback |
| openSUSE | Noctalia OBS repository |
| Other | Source builds with best-effort dependencies |

### Updating

```bash
cd noct
git pull
./install.sh --wallpaper fixed
cargo build --release -p noct-cli   # only if you build manually
```

The plugin lives in `~/.local/share/noctalia/plugins/effects`. Re-run
`noct effects widget` after updating if you want to force a reinstall and re-enable it.

### Troubleshooting

**`noctalia msg` says it cannot connect**

Noctalia is not running in the current session, or `XDG_RUNTIME_DIR` / `WAYLAND_DISPLAY`
are not set. Start Noctalia inside your Wayland session and try again.

**The Noct Effects panel is not in the list**

Check that the plugin is loaded and enabled:

```bash
noctalia msg plugins list | grep noct
noctalia msg plugins enable noct/effects
noctalia msg panel-toggle noct/effects:panel
```

`noct effects widget` now runs the enable step automatically. If Noctalia was not running
when you installed it, run the commands above after logging in.

**Old Umbriel keybind syntax**

```bash
noct keys check
noct keys migrate --dry-run
noct keys migrate
```

**Qt/GL applications do not start under Wayland**

```bash
noct run <command>
```

`noct run` applies the Qt/GL fallback environment for the command.

**NVIDIA**

Use the proprietary/open driver with `nvidia_drm.modeset=1` (and `nvidia_drm.fbdev=1` on
recent drivers). Noct does not replace your driver; it only manages themes, effects and
configuration.

---

## Noga Linux

### What it is

Noga Linux is a minimal, CachyOS-based live ISO with **Umbriel + Noctalia + Noct** ready (Niri fallback)
to use.
The desktop session is **Rakia**, an Umbriel + Noctalia + Noct configuration built around
infinite scroll and infinite space. It appears as `rakia.desktop` in display managers. It keeps CachyOS repositories, keyring and package names, so updates continue to
come from CachyOS. The branding is Noga; the packages are not rebuilt or renamed.

Current status:

- **live ISO works** on BIOS (syslinux) and UEFI (systemd-boot);
- autologin into Umbriel + Noctalia as the `noga` user;
- **slim** edition for Intel/AMD and **NVIDIA** edition with `nvidia-open`;
- **NVIDIA edition verified on physical NVIDIA hardware**: both monitors detected and
  `nvidia-utils`/NVML reported the card;
- **Calamares installer** (offline): installs the live system to disk, writes GRUB for
  BIOS and UEFI, sets locale/keyboard/timezone to Madrid and configures autologin for the
  user created during installation;
- **Alt+Tab window switcher** (Quickshell): every window of every monitor and workspace,
  ordered by recent use, with previews and a direct jump;
- USB sticks and external drives are mounted automatically in the live session and in the
  installed system;
- **CachyOS tools included**: `cachy-update` (update notifier + daily timer),
  `cachyos-packageinstaller` (app store with AUR) and `cachyos-kernel-manager`;
- **base apps**: Brave, Thunar, mousepad, and the `noct/effects` widget enabled in
  Noctalia;
- **global Alt+Tab switcher** (Quickshell): every window of every monitor and workspace,
  with live previews when visible and a direct jump to the target;
- default desktop: dark theme, Noga wallpaper, Kepler mark in the launcher/dock.
- Umbriel falls back to software rendering when the machine has no hardware GL
  (VMware or QEMU without 3D acceleration), so the live still reaches the desktop.

> The installer has been tested on BIOS and UEFI virtual machines. Back up your data before
> installing on real hardware. Secure Boot is still untested.

### Download

Prebuilt ISOs are published under
[GitHub Releases](https://github.com/christiandavidfs/noct/releases). You can also build
from source with the steps below.

### Build requirements

Build on CachyOS (recommended) or on an Arch system with the CachyOS repositories and
`cachyos-keyring` configured.

```bash
sudo pacman -S --needed archiso syslinux libisoburn squashfs-tools dosfstools mtools
```

You also need:

- ~15 GB free disk space;
- root (the build creates a chroot and loop devices);
- a working CachyOS mirror (the profile pins a few known-good mirrors for the build);
- `target/release/noct` if you want the CLI inside the live image.

### Build the ISO

```bash
git clone https://github.com/christiandavidfs/noct.git
cd noct

# Validate the profile and package list without building
./iso/build.sh --check

# Build the CLI that will be copied into the live image
cargo build --release -p noct-cli

# Slim edition (recommended for Intel/AMD)
sudo ./iso/build.sh --slim

# NVIDIA edition (nvidia-open + nvidia-utils in the live image)
sudo ./iso/build.sh --nvidia
```

Output:

```text
build/iso-out/noga-YYYY.MM.DD-x86_64.iso
build/iso-out/noga-nvidia-YYYY.MM.DD-x86_64.iso
build/iso-out/noga-slim.iso       # symlink to the latest slim build
build/iso-out/noga-nvidia.iso     # symlink to the latest NVIDIA build
```

Each ISO gets a `.sha256` file. The build log is written to
`build/iso-slim.log` or `build/iso-nvidia.log`.

### Write the ISO to a USB stick

```bash
# Replace /dev/sdX with the USB device, NOT a partition
sudo dd if=build/iso-out/noga-slim.iso of=/dev/sdX bs=4M status=progress oflag=sync
sync
```

You can also use **balenaEtcher** or **Ventoy**. The ISO is hybrid: it boots from USB and
from optical media.

### Boot

- **UEFI**: select the USB device in the firmware boot menu. The systemd-boot menu shows
  *Noga Linux (UEFI)* and *Noga Linux (modo seguro)*.
- **BIOS/CSM**: the syslinux menu shows the same options plus *Arrancar sistema existente*,
  *Reiniciar* and *Apagar*.

**Secure Boot** must be disabled: the ISO is not signed. If you need Secure Boot, sign the
kernel and bootloader with `sbctl` or use a shim; that is outside the current scope.

### Live session

| | |
| --- | --- |
| User | `noga` (autologin, no password) |
| Sudo | passwordless in the live session |
| Rescue console | `Ctrl+Alt+F2`, login `root` (no password) |
| Terminal | `Mod+Return` (foot) |
| Browser | `Mod+B` (Brave) |
| File manager | `Mod+E` (Thunar) |
| Launcher | `Super` (tap) |
| Launcher (Niri fallback) | `Mod+D` or `Mod+Space` |
| Dock | `Mod+Shift+D` |
| Switch windows | `Alt+Tab` / `Alt+Shift+Tab` |
| Control center | `Mod+S` |
| Noctalia settings | `Mod+Shift+S` |
| Display (arrangement) | `Mod+Shift+M` |
| Wallpaper | `Mod+Shift+Return` |
| Lock screen | `Mod+Alt+L` |
| Session menu | `Mod+Shift+Q` |
| Screenshot (region) | `Print` |
| Screenshot (window) | `Shift+Print` |
| Screenshot (monitor) | `Ctrl+Print` |
| Quit session | `Mod+Escape` |

### Window switcher (Alt+Tab)

Rakia includes a global window switcher built with Quickshell (the same engine as
Noctalia). It opens on the focused monitor and lists **every window of every monitor and
workspace**, ordered by recent use.

| Key | Action |
| --- | --- |
| `Alt+Tab` | Open and select the previous window; commits automatically after 850 ms |
| `Alt+Shift+Tab` | Open starting from the least recently used window |
| `Tab` / arrows / wheel | Browse; browsing cancels the automatic commit and keeps the HUD open |
| `Enter` / click | Jump to the selected window (switches monitor/workspace if needed) |
| `Esc` / click outside | Cancel |

![Rakia Alt+Tab window switcher](images/rakia-switcher.webp)

The selected card shows a JPEG capture of the screen at open time; windows on a
workspace that is not currently visible show their icon and a placeholder. The HUD never
moves windows: it changes the active monitor/workspace and focuses the chosen window.

- Files: `/usr/share/rakia/switcher/shell.qml` and `/usr/local/bin/rakia-switcher`.
- It starts with the session through `[general].autostart` in the Umbriel config.
- To disable it, remove `"rakia-switcher daemon"` from `autostart` and the `Alt+Tab` /
  `Alt+Shift+Tab` binds, then run `umbriel msg config-reload`. If you only remove the
  autostart entry, the wrapper starts the daemon on first use (about one second).
- Requirements: Quickshell (the ISO includes the `quickshell` package, which provides
  `qs`) and `grim`. If either is missing, the wrapper falls back to Umbriel's
  `window-focus-last`.
- Memory: about 90 MB while idle; the full-screen capture is released after closing.

### Boot editor

`Mod+Shift+B` opens **Noga Boot** (also **Arranque de Noga** in the launcher).
It lists the installed kernels and changes the default one for the next boots.

- **GRUB**: updates `GRUB_TOP_LEVEL` and `GRUB_DEFAULT=0`, then runs
  `grub-mkconfig`. This is the value CachyOS uses; `cachyos-kernel-manager`
  installs kernels but does not change it.
- **systemd-boot**: changes the default entry in `loader.conf`.
- Every change is saved in `/var/backups/noga-boot` and can be undone from the
  panel or with `noga-boot rollback`.
- The panel authenticates with `pkexec`; it never edits a kernel package.

```bash
noga-boot list
noga-boot set linux-cachyos-bore --dry-run
sudo noga-boot set linux-cachyos-bore
sudo noga-boot rollback
```

Limine is detected but not edited yet. If a kernel lacks its initramfs or module
directory, the tool refuses to select it.

### System panel

`Mod+Shift+I` (or **Sistema de Noga** in the launcher) opens **Noga System**. It
collects the status that usually takes several commands:

- pending updates (`checkupdates`, cached for 10 minutes) and the last system
  update, with the matching pacman snapshot;
- running kernel and next-boot kernel, with a warning when they differ;
- pending restart for kernel, glibc, systemd or microcode;
- memory, disk, load, GPU and driver, failed services, firewall and Secure Boot.

Actions: **Update** opens `cachy-update` in a terminal, **Restart now** (with
confirmation) and **Change kernel** opens the boot editor. The panel changes
nothing by itself: it reads status and launches the existing tools.

```bash
noga-system status
noga-system updates
noga-system --json status
noga-system updates --force
```

`noga-system status` does not use the network. `noga-system updates` queries the
repositories and stores the result in `~/.cache/noga-system`; `--force` ignores the
cache. The full snapshot list needs root (`pkexec noga-system snapshots`), but the
panel shows the number `snap-pac` writes to `/var/log/pacman.log`.

### Display panel

`Mod+Shift+M` (or **Display** in the launcher, or **Arrangement and resolution** inside
Noga System) opens Rakia's display panel. It shows a map with the monitors at their real
positions and, for each one, lets you:

- change **resolution** and **refresh rate** and apply the mode with a button;
- change **rotation** (0°, 90°, 180°, 270° and the flipped variants);
- place it **left, right, above or below** the others;
- type an **exact position** in logical pixels.

Changes are applied live with `wlr-randr` when available and written to
`~/.config/umbriel/config.toml`, so they survive reboots. **Noga System → Display** also
chooses the **default monitor** for new windows; if that monitor is disconnected, the
cursor's monitor is used.

The panel works with any number of monitors and does not need the community
`umbriel-monitor-control` plugin. The ISO ships CachyOS's stable Umbriel (r1813), while
a development host may run r1890+; Rakia abstracts the workspace syntax difference with
`rakia-workspace`.

### Snapshots

`Mod+Shift+H` (or **Snapshots de Noga** in the launcher) opens **Noga Snapshots**.
The list is read from `/run/noga-system/snapshots.json`, refreshed every 5
minutes by `noga-snapshots-cache.timer` without asking for a password. If the
cache does not exist yet, the panel offers to read it once with `pkexec`.

- **Create**: adds a manual snapshot with a description.
- **Restore /etc**: restores only the configuration files under `/etc` changed
  since the snapshot, running `snapper undochange N..0 <files>`, and **creates a
  safety snapshot first** so the restore can be undone. Do not restart while it
  runs; restart afterwards to verify the result. `--scope all` reverts the whole
  system, but snapper advises against it: boot the whole snapshot from GRUB
  instead.
- **Automatic cleanup**: keeps the newest 5, 10, 20 or 30 snapshots and never
  deletes the oldest, the newest, important, active snapshots or pre/post pairs.
  The panel shows how many would be deleted before you confirm.
- **Manual selection**: a checkbox per snapshot to pick exactly what to delete;
  protected snapshots show a lock and cannot be selected. Pre/post pairs are
  selected and deleted together.
- **Delete**: removes one or more snapshots permanently.

Restoring here reverts files, not the boot. To return to a whole snapshot,
restart and choose the snapshots entry that `grub-btrfs` adds to the GRUB menu.

```bash
noga-system snapshots                  # needs root
sudo noga-system snapshots --cache
sudo noga-system snapshot-create --description "before updating"
sudo noga-system snapshot-delete 12 13
sudo noga-system snapshot-cleanup --keep 10 --dry-run
sudo noga-system snapshot-cleanup --keep 10
sudo noga-system snapshot-restore 12
```

### Appearance

The ISO and the installed system share the same visual base:

- **Fonts**: Inter for the interface; Noto Sans and DejaVu as fallback through
  Fontconfig and `~/.config/gtk-3.0/settings.ini` / `gtk-4.0`.
- **Icons**: Papirus-Dark; **cursors**: Adwaita; **sounds**: freedesktop.
- **Plymouth**: `rakia` theme with the Kepler logo. The installer adds the
  `plymouth` hook to the initramfs and `splash` to the boot options; the live
  image does not use it.
- **GRUB**: `rakia` theme with a Kepler background, menu on the right and its own
  font (`GRUB_THEME` and `GRUB_FONT` in `/etc/default/grub`).
- **Syslinux** (live): dark splash with the brand and Rakia-green selection.

```bash
# List or change the Plymouth theme
plymouth-set-default-theme -l
sudo plymouth-set-default-theme rakia
sudo mkinitcpio -P

# Go back to the previous Plymouth theme
sudo plymouth-set-default-theme spinner
sudo mkinitcpio -P
```

To remove the GRUB theme, delete `GRUB_THEME` and `GRUB_FONT` from
`/etc/default/grub` and run `sudo grub-mkconfig -o /boot/grub/grub.cfg`.

### Rakia repository

The ISO installer already adds `[rakia]` and imports the key; the steps below are for existing systems or for testing the repo by hand.

The ISO installs Rakia's local packages and leaves their files under pacman
ownership. To receive updates on an installed system, add the repository to
`/etc/pacman.conf`:

```ini
[rakia]
SigLevel = Required DatabaseOptional
Server = https://christiandavidfs.github.io/noct/repo/$arch
```

Import the public key and sync:

```bash
sudo pacman-key --add /usr/share/rakia/keys/rakia-repo.asc
sudo pacman-key --lsign-key 31FC8F4B22F19C5775AD9BDE67C2564FA94F61AC
sudo pacman -Sy
sudo pacman -S rakia-desktop
```

`rakia-tools` ships the key at `/usr/share/rakia/keys/rakia-repo.asc`. The
private key is not in the repository: it lives in the signer's `GNUPGHOME`
(`~/.gnupg-noga-repo` by default) and must be backed up.

To test the local repository before publishing:

```bash
cd ~/repos/noct
./packaging/build.sh
sudo pacman-key --add packaging/keys/rakia-repo.asc
sudo pacman-key --lsign-key 31FC8F4B22F19C5775AD9BDE67C2564FA94F61AC
printf '[rakia-local]\nSigLevel = Required DatabaseOptional\nServer = file://%s/packaging/repo/$arch\n' "$PWD" | sudo tee -a /etc/pacman.conf
sudo pacman -Sy
sudo pacman -S rakia-desktop
```

Packages:

- `rakia-tools`: CLI, Noctalia plugins, keybinds and system units.
- `rakia-branding`: wallpapers, Plymouth and GRUB theme.
- `rakia-config`: skel configuration, GTK and Fontconfig.
- `noct-bin`: the `noct` CLI.
- `rakia-desktop`: metapackage depending on the above.

### Umbriel cheatsheet

The keybind overlay is disabled at startup to keep the desktop clean
(`[general].show_cheatsheet = false`). Open it manually from a terminal:

```bash
umbriel msg cheatsheet-open     # open
umbriel msg cheatsheet-toggle   # open/close
umbriel msg cheatsheet-close    # close
```

If `umbriel msg` cannot find the socket, point it at the session socket:

```bash
UMBRIEL_SOCKET=/run/user/$(id -u)/umbriel-wayland-0.sock umbriel msg cheatsheet-open
```

To show it at every login, set `show_cheatsheet = true` in
`~/.config/umbriel/config.toml` and reload:

```bash
umbriel msg config-reload
```

To toggle it with a key, add this under `[keybinds]` in the same file:

```toml
"Mod+Shift+Slash" = "cheatsheet-toggle"
```

### Add your own shortcuts

Umbriel reads user shortcuts from **`~/.config/umbriel/config.toml`**, inside the
`[keybinds]` table. The file is watched, so saving it applies the change; validate or
reload manually with:

```bash
umbriel config validate
umbriel msg config-reload
```

Examples:

```toml
[keybinds]
"Mod+Shift+Slash" = "cheatsheet-toggle"
"Mod+Alt+B" = "spawn foot"
"Mod+V" = "spawn noctalia msg panel-toggle clipboard"
"Mod+Shift+E" = { action = "spawn noctalia msg screenshot-region", repeat = false }
```

`Mod` is Super in a native session. The value is either an Umbriel action name
(`window-close`, `cheatsheet-toggle`, …), a command starting with `spawn`, or the
workspace helper:

```toml
"Mod+2" = "spawn rakia-workspace switch 2"
```

Use `rakia-workspace move 2` and `rakia-workspace move-column 2` to move a window or a
column. The helper picks the right syntax for the running Umbriel version (r1813
positional, r1890+ `--index`) and targets the keyboard-focused monitor. Run
`umbriel msg --help` for the action list. Use the table form with `repeat = false` for
launchers.

For the fallback Niri session, edit **`~/.config/niri/config.kdl`** inside `binds { … }`:

```kdl
Mod+Alt+B { spawn "foot"; }
Mod+Shift+Slash { show-hotkey-overlay; }
```

The defaults used for new users live in `/etc/skel/.config/umbriel/config.toml` (Umbriel)
and `/etc/skel/.config/niri/config.kdl` (Niri fallback). The per-user file always wins.

### Compatibility with Umbriel and Noctalia updates

Rakia is a layer, not a fork: it only uses public configuration and IPC. To keep an
update from breaking the desktop, a small user service validates and repairs the
configuration automatically.

**When it runs**

- at login (`rakia-compat.service`, oneshot);
- as soon as the `umbriel` or `noctalia` binary changes (`rakia-compat.path`);
- every 20 minutes and 45 seconds after boot (`rakia-compat.timer`);
- whenever you run it by hand.

**What it does**

- validates `~/.config/umbriel/config.toml` with the installed binary
  (`umbriel config validate --json`);
- removes keys that Umbriel no longer accepts and parks shortcuts whose action no longer
  exists, so a single renamed action never invalidates the whole config;
- migrates `spawn noctalia msg …` shortcuts to `spawn noct msg …`, which tolerates
  renamed Noctalia commands at runtime;
- keeps the last valid configuration in
  `~/.local/state/noct/umbriel-config.good.toml` and restores it only if the file stops
  being valid TOML (the broken copy is kept next to it);
- never rewrites values that are still valid.

**Manual use**

```bash
noct compat              # report only
noct compat --apply      # repair and update the last-good snapshot
noct compat --json       # machine-readable report
noct doctor              # includes the last compatibility pass
```

State lives in `~/.local/state/noct/`: `compat.json` (last report), `compat.log`
(changes) and `umbriel-config.good.toml` (last valid config). If something cannot be
repaired automatically, Noct keeps the desktop working, logs the exact Umbriel message
and sends a desktop notification.

**Shortcuts and IPC**

Shortcuts that talk to Noctalia call `noct msg <command>` instead of `noctalia msg`.
`noct msg` resolves the command against the installed Noctalia, applies a small alias
table for renamed verbs and, if the command disappears, logs it and exits without
breaking the session. You can always call `noctalia msg` directly.

Wi-Fi:

```bash
nmtui
# or
nmcli device wifi list
nmcli device wifi connect "SSID" password "password"
```

USB sticks and external SSDs are detected and mounted automatically under
`/run/media/$USER/<label>` (`udisks2` + `udiskie`). To unmount or power off:

```bash
udisksctl unmount -b /dev/sdX1
udisksctl power-off -b /dev/sdX
```

The live system uses CachyOS + Arch repositories. The pacman keyring is created in a tmpfs
at boot, so the ISO stays small and can still install packages:

```bash
sudo pacman -Syu
```

### Install to disk

The ISO includes an offline Calamares installer. It partitions the selected disk, creates
the user, applies locale/keyboard/timezone, unpacks the live system and installs GRUB for
BIOS or UEFI. USB and external drives are mounted automatically in the installed system too.

Launch it from the application launcher (`Instalar Noga Linux`) or with
`noga-install` in a terminal. The dock is hidden automatically while Calamares is open.

The installer locates the live image wherever the boot loader left it, so it also works
when the ISO is booted through Ventoy (normal or memdisk mode), YUMI or a plain USB
stick. If the source cannot be found, it stops with a clear message instead of a
misleading filesystem error.

The installer has been tested on BIOS and UEFI virtual machines; back up your data before
installing on real hardware.

### Login and snapshots

The installed system uses **Noctalia Greeter** and asks for the user's password. The live
session keeps autologin. To enable autologin on an installed system:

```bash
sudo noga-greetd --autologin
```

If the root filesystem is **btrfs**, the installer creates a `snapper` configuration and
enables `snap-pac`, `snapper-timeline.timer`, `snapper-cleanup.timer` and `grub-btrfsd`.
Every `pacman` transaction gets a pre/post snapshot and GRUB shows the snapshots, so a bad
update can be rolled back from the boot menu. With ext4 none of this is enabled.

`fwupd` (with a daily metadata refresh), `power-profiles-daemon` and CUPS are included and
enabled. Documentation is available offline in `/usr/share/doc/noga`.

**Noga Welcome** (launcher: *Bienvenida a Noga*) collects the usual first steps: update,
drivers with `chwd`, LibreOffice, Steam/Lutris, development tools and the documentation.
The `multilib` repository is enabled so Steam and 32-bit games can be installed normally.

### CachyOS tools

The image ships the CachyOS desktop utilities from the same repositories:

- **`cachy-update`** — update notifier. Its user timer (`arch-update.timer`) is enabled at
  login and checks once a day (plus two minutes after boot), including pre/post-update
  tasks. Run it by hand with `cachy-update`.
- **`cachyos-packageinstaller`** — app store with AUR support (`CachyOS Package Installer`
  in the launcher). Privilege prompts use Noctalia's built-in polkit agent, so no extra
  agent is needed.
- **`cachyos-kernel-manager`** — install and switch between Arch and CachyOS kernels
  (`CachyOS Kernel Manager`).

The live and the installed system keep the CachyOS/Arch sync databases, so `pacman`
knows the repositories from the first boot (`sudo pacman -S …`). They update through
CachyOS like any other package; nothing is pinned or rebuilt.

### Test in QEMU

Umbriel and Niri need a real GL renderer. With QEMU’s plain `virtio-vga` (no 3D) the
compositor skips software EGL and you get a black screen even though the system booted.
Use `virtio-vga-gl`:

```bash
cp /usr/share/edk2/x64/OVMF_VARS.4m.fd /tmp/OVMF_VARS.fd

qemu-system-x86_64 \
  -machine q35,smm=on,accel=kvm \
  -cpu host -smp 4 -m 3072 \
  -device virtio-vga-gl -display gtk,gl=on \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
  -drive if=pflash,format=raw,file=/tmp/OVMF_VARS.fd \
  -drive file=build/iso-out/noga-slim.iso,media=cdrom,readonly=on \
  -boot order=d
```

For a headless boot, replace `-display gtk,gl=on` with
`-display egl-headless,rendernode=/dev/dri/renderD128` and use the serial console
(`console=ttyS0`) or the QMP monitor to inspect the guest.

To test the BIOS path, remove the two `pflash` drives and keep `-boot order=d`; SeaBIOS
boots the syslinux menu.

### Editions

| Edition | Live packages | Use |
| --- | --- | --- |
| `slim` | Intel/AMD firmware, Mesa, Vulkan | Most laptops and desktops |
| `nvidia` | adds `nvidia-open`, `nvidia-utils`, `nvidia-prime`, `nvidia-settings` | NVIDIA laptops/desktops |

The NVIDIA edition adds `nvidia_drm.modeset=1 nvidia_drm.fbdev=1` to the kernel command
line.

### Installer capabilities

- **Erase disk**, **install alongside another OS**, **replace a partition** and **manual**
  partitioning. Alongside resizes an existing ext4/btrfs/xfs partition when it has enough
  free space to shrink (roughly 12.5 GiB for Noga).
- **LUKS2** encryption with GRUB and the systemd/sd-encrypt initramfs hooks. GRUB asks for
  the passphrase once; the initramfs uses a keyfile so it is not asked a second time.
- Optional **swap file**, editable **hostname** and timezone.
- Optional package groups (browser, office, gaming, development) installed from the
  CachyOS/Arch repositories; they need network at install time.
- Preflight warnings for low storage/RAM, battery, network and Secure Boot (the ISO is
  unsigned).

### Known limitations of the current pre-release

- Hibernation with an encrypted swap file is not configured; the swap file is for swap.
- GRUB uses its default keyboard layout for the LUKS passphrase prompt; alphanumeric
  passphrases work, but a Spanish-specific layout is not applied there yet.
- The ISO is unsigned; Secure Boot must be disabled. The installer warns if it is enabled.
- The installer has been tested on BIOS/UEFI virtual machines, including LUKS and
  alongside/resize. Back up before installing on real hardware.

---

## License

MIT. See [LICENSE](../LICENSE).
