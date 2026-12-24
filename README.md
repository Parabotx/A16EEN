# A16EEN

A16EEN is a from-scratch Linux desktop experience built around **Niri + Quickshell**.

The project is being designed as a cohesive desktop product rather than a conventional dotfile collection. The shell, interactions, visual language, services, installer, and eventually the compositor are intended to belong to A16EEN.

## Foundation

- **Niri** — Wayland compositor and window-management foundation
- **Quickshell** — desktop shell/UI layer
- **QML** — visual system
- **Rust** — future system services and compositor work
- **Wayland** — display protocol

## Current desktop features

- Full-screen wallpaper layer on every monitor
- Multi-monitor floating A16EEN dock
- Live workspace state from Niri's JSON event stream
- Keyboard-searchable application launcher with system application icons
- Centered white application launcher with searchable grid and system application icons
- A16EEN command center with slash-first command search
- Visual wallpaper picker with live previews
- Separate built-in and personal wallpaper collections
- MPRIS media controls for compatible players
- Optional rounded A16EEN MPV controls with playback, seeking, subtitle/audio switching, speed, mute, and fullscreen actions
- Notification daemon integration
- Network connection indicator
- Bluetooth power indicator
- Searchable 24-hour text clipboard history with one-line previews and click-to-copy
- Safe session controls with confirmation for reboot and power-off
- GTKLock password-entry lock screen with visible cursor, live time/date, and the current wallpaper (including a captured frame for animated backgrounds)
- Configurable inactivity locking, plus secure lock-before-suspend and lock-on-resume behavior
- Volume, microphone, media, and brightness keybindings
- Dedicated **A16EEN** Wayland session entry
- Lightweight curated font set for UI, display, text, and mono use
- Persistent user wallpaper collection with `a16 wallpaper`
- Isolated configuration under `~/.config/a16een/`

## Wallpaper Adaptive Appearance

Open the Command Center with **Super + /** and run `/transparency`. The **Wallpaper Adaptive Appearance** switch at the top is **off by default**; nothing changes until you enable it.

When enabled, A16EEN samples the current wallpaper, detects whether it is predominantly light or dark, and uses Matugen to generate one shared Material palette. The palette follows every wallpaper change automatically:

- **Foot** terminal, **Fuzzel** launcher, and **Kitty** when installed.
- **GTK 3 and GTK 4** application surfaces and text.
- **Qt 6** applications through Qt6ct, unless you already selected a different Qt platform theme.
- Core A16EEN Quickshell surfaces, including the launcher, navbar, dock, large clock, Command Center, popup cards, media card, and Quick Tools.
- Niri window opacity and background blur on **Niri 26.04 or newer**. Older Niri versions still get the generated palette and subtle opacity, but not the compositor blur effect.

Light wallpapers choose a light palette with stronger window opacity for contrast; dark wallpapers choose a dark palette with a little more transparency. Foreground, selection, border, and accent colors are generated together rather than independently guessed. The generated palette is shared across the supported apps so their colors stay coordinated.

Turn the switch off at any time to remove A16EEN's injected theme includes and restore the previous Qt color-scheme selection. Existing application windows may need to be restarted before GTK, Qt, terminal, or launcher changes are visible. Applications that draw their own interface or ignore GTK/Qt system themes may keep their own colors; this is not a forced per-app skin.

Matugen, Qt6ct, and ImageMagick are installed with the normal Arch update workflow. The palette and preferences stay in your user configuration/state directories; A16EEN does not replace your wallpaper or modify the actual image.

## Lock screen

Open the Command Center with **Super + /** and run:

    /lockscreen

The lockscreen settings are organized into three tabs:

- **Behavior** — configure idle locking (**1, 3, 5, 10, 15, or 30 minutes**), lock-on-suspend, and Lock Now.
- **Dynamic key** — optionally enable a time-derived code. It uses local 12-hour `HHMM` time without AM/PM and supports adding or subtracting up to 720 minutes. It is **off by default**; for example, 11:53 minus 20 minutes becomes `1133`.
- **Temporary** — create named passwords that expire after 1, 3, 5, 10, or a custom number of successful unlocks (up to 100). A maximum of 10 codes can be stored at once; expired codes can be removed from the same tab.

These additional methods apply only to A16EEN's GTKLock PAM service. The normal Linux account password remains available as the fallback and is never replaced. Temporary passwords are stored as salted scrypt hashes, not plaintext, in `~/.local/state/a16een/lockscreen-auth.json` with owner-only permissions. The dynamic method is disabled until the user enables it.

Automatic locking is handled before suspend and checked again after resume. A16EEN also installs a systemd-logind drop-in so closing the lid suspends on battery, external power, and while docked; the logind configuration is reloaded without restarting the login manager. If the lid switch or sleep behavior is customized elsewhere, review `/etc/systemd/logind.conf.d/99-a16een-lid.conf`. General idle/sleep preferences remain in `~/.config/a16een/lockscreen.conf`.

The lock screen itself also includes two optional GTKLock modules installed from Arch's official repositories:

- **Media controls** appear below the clock only when an MPRIS-compatible player is present. The card shows track artwork and metadata with previous, play/pause, and next controls. The keyboard's **XF86AudioStop** media key stops the current player even while locked.
- **Power controls** sit along the bottom edge and provide **Log out**, **Suspend**, **Restart**, and **Power off**. Log out sends Niri's `quit` action; the other buttons use fixed systemd actions. These controls never unlock or expose the desktop.

The media and power modules are `gtklock-playerctl-module` and `gtklock-powerbar-module`. If either module is unavailable, GTKLock still starts with its normal password screen.

## Clipboard history

The navbar utilities panel includes a searchable clipboard history for copied text. A16EEN watches the Wayland text clipboard, moves repeated items back to the top, and removes entries after 24 hours. Each row shows a single-line preview; click an item to copy it back, or remove one item or clear the history.

History stays on the local machine at `~/.local/state/a16een/clipboard-history.json`. The file is stored with user-only permissions. Clipboard history is text-only; copied text may include sensitive information, so it remains available for up to 24 hours unless you remove it earlier.

## Quick Tools: System Controls, Updates, App Locker, and Session Snapshots

The navbar's **Quick Tools** grid lists these four tools alongside the existing shortcuts. Selecting one opens its own full-screen workspace with the feature controls; the other Quick Tools entries are hidden while that workspace is active. Use **Quick Tools**, the close control, or `Esc` to return to the tools list. The Updates screen keeps a visible **Check now** action for an immediate refresh, independent of the once-per-day automatic check.

### System Controls

System Controls provides a compact live panel for common desktop adjustments. Drag the **Volume** and **Brightness** sliders to the desired level, mute or unmute the default audio output, and toggle Wi-Fi, Bluetooth, Night Light, and Do Not Disturb. The panel reads its initial state from `a16een-control snapshot` and applies changes through the existing fixed `a16een-control` actions. Controls that are unavailable on the current hardware or desktop session are shown as unavailable; failed actions are reported and the panel refreshes from the system rather than showing a false success state. This tool is included in normal A16EEN updates.

### Updates

The updater checks two separate sources:

- **A16EEN** — compares the installed revision with the public `main` branch on GitHub and reports newer commits and changed files.
- **Arch Linux system packages** — uses `checkupdates` from `pacman-contrib`, which checks available upgrades without modifying the system package databases. Package count, current and target versions, and a best-effort estimated download size are shown when package metadata is available.

The status is refreshed automatically at most once per 24 hours and can be forced from the UI with **Check now**. This tool only reports updates; it never installs packages automatically. Update A16EEN through `a16 -u`, and update Arch Linux through the normal full system upgrade workflow (for example, `sudo pacman -Syu`). The estimated download size is informational and can be incomplete when package metadata is unavailable or out of date.

### App Locker

Choose an installed desktop application, set a password, and use **Open** in App Locker to launch it after verification. Launches from A16EEN's main application launcher and App Shelf also route protected applications to the password prompt. Workspace Presets and Session Snapshot restoration skip protected apps rather than silently bypassing the lock. Passwords are stored as salted scrypt hashes in `~/.local/state/a16een/app-locker.json`, not as plaintext; the state directory and files are restricted to the current user. Five incorrect attempts trigger a short cooldown.

**Security boundary:** this is an A16EEN launch guard, not a system-wide sandbox or OS account boundary. It cannot prevent the same Linux user from starting an application through a terminal or an external launcher. Use it for an extra local convenience barrier, not to protect highly sensitive data from another process running as the same user.

### Session Snapshots

A16EEN preserves the last automatic snapshot on login, then refreshes it every **30 minutes**, plus any named snapshots you create manually. The first new automatic capture happens after that initial 30-minute interval so startup cannot immediately overwrite a useful recovery snapshot. The automatic snapshot is refreshed in place; up to 30 named snapshots are retained. Snapshots include restorable desktop app IDs and their workspace names, not document contents or application-private state.

Select **Restore** to relaunch the available applications and attempt to return newly opened windows to their saved workspaces. Apps that are no longer installed are skipped. Some applications reopen an existing instance instead of creating a new window, and unsaved documents, browser state, and exact window geometry cannot be guaranteed. Snapshot files are stored locally at `~/.local/state/a16een/session-snapshots.json` with user-only permissions.

The Quick Tools helper can also be used directly:

```sh
a16een-quick-tools updates
a16een-quick-tools updates --force
a16een-quick-tools app-locker apps
a16een-quick-tools snapshot list
```

## Icon Themes

A16EEN includes a graphical icon-theme switcher available from the Command Center with:

    /icons

The launcher already resolves application icons through Quickshell's system icon theme. A16EEN persists the selected theme and reloads its shell automatically when a theme changes.

Curated themes include **System Default**, **Papirus**, **Papirus Dark**, **Breeze**, **Elementary**, **Tela Circle**, **Tela Circle Blue**, **Tela Circle Dracula**, and **Tokyo Night**. Icon themes are now installed on demand: normal A16EEN updates do not install large icon packs. The graphical /icons screen installs only the theme you choose; Tokyo Night is downloaded from its upstream `TokyoNight-SE` release the first time it is selected. Compatible GTK applications and file managers can also use the selected icon theme, so application and folder icons stay consistent.

CLI equivalents:

    a16 icons theme list
    a16 icons theme current
    a16 icons theme set papirus-dark
    a16 icons theme cleanup

Existing applications may need to be restarted before they redraw with the new icon theme.

## Workspace Presets

A16EEN includes **Workspace Presets** for manually opening a complete working setup without adding anything to system startup.

Open the graphical builder from the Command Center with:

    /presets

Create a preset such as **AGAZ**, then choose its applications one at a time. After each app is selected, A16EEN asks which named workspace should receive it:

    01  HOME
    02  CODE
    03  WEB
    04  COMMS
    05  STUDIO
    06  MUSIC

Save the preset, and it appears as a reusable card with **OPEN**, **EDIT**, and **REMOVE** actions. Opening a preset launches each selected application, waits for its window to appear, explicitly places that window on the requested named workspace through Niri IPC, and finally returns focus to the workspace you were using before the preset was opened. Niri supports named workspaces and window-to-workspace IPC actions, which A16EEN uses for this flow.

Preset data is stored locally in:

    ~/.local/state/a16een/workspace-presets.json

The feature only uses applications exposed through the XDG desktop-entry index. A16EEN stores the parsed desktop-entry command rather than asking users to type arbitrary shell commands, keeping the graphical workflow controlled and predictable. Quickshell exposes both the application index and its parsed DesktopEntry.command for this purpose.

The CLI entry point is:

    a16 presets

## Workspace Studio

Open the Command Center with **Super + /** and run:

    /workspace

Workspace Studio lets you choose a layout profile independently for each named workspace:

- **Adaptive** — a single tiled column uses the full available workspace width. When another tiled column opens, A16EEN balances the visible columns so two apps sit side by side.
- **Columns** — keeps tiled columns at a consistent half-width, with additional columns available in Niri's horizontally scrolling layout.
- **Canvas** — moves tiled windows in that workspace into Niri's floating layer and starts them in a staggered 2×2 spread. Drag and resize the panels freely. A16EEN records only the windows it moved and restores those windows to tiling when you leave Canvas; windows that were already floating are left alone.

The workspace rail selector offers **Vertical** and **Horizontal** placement. It uses the A16EEN navbar edge: left/right for a vertical rail and top/bottom for a horizontal rail. Niri itself keeps its workspace stack vertically ordered, so this changes the A16EEN rail placement rather than rotating Niri's internal workspace order.

The layout profile registry is stored locally in:

    ~/.local/state/a16een/workspace-layouts.json

## Wallpaper

A16EEN keeps two wallpaper collections.

Built-in A16EEN wallpapers live in the GitHub repository at:

```
quickshell/a16een/assets/wallpapers/
```

Put any supported static wallpaper there. The filename does not matter. Keep:

```
default.png
```

as the first-launch default.

Personal wallpapers live in:

```
~/Pictures/a16een/
```

A16EEN creates this folder during installation. User files are never overwritten by A16EEN updates.

Use **Super + /**, then choose:

```
/wallpaper
```

A16EEN opens a clean visual picker with minimal previews and the real image filenames. Select any wallpaper to make it active. Selecting `default.png` returns to the A16EEN default.

Workspace Studio also lets you assign a different wallpaper to each named workspace. Open **/workspace**, choose a workspace, and use **Change** in its Workspace Wallpaper section. The picker shows the current workspace assignment; choosing **Reset** (the ↺ control) removes that assignment and falls back to the global wallpaper. Assignments are saved locally in `~/.local/state/a16een/workspace-wallpapers.json` and survive shell restarts and A16EEN updates.

The wallpaper manager also supports:

```
a16 wallpaper list
a16 wallpaper current
a16 wallpaper current-path
a16 wallpaper catalog
a16 wallpaper set <filename>
a16 wallpaper set <builtin|custom> <filename>
a16 wallpaper next
a16 wallpaper previous
a16 wallpaper reset
```

Supported static image formats include PNG, JPG, JPEG, WEBP, BMP, TIFF, TGA, SVG, PPM, PGM, PBM, XPM, and XBM. Animated GIF and animated WebP files play in the Animated tab; still WebP images remain in the static Wallpaper tab. MP4, WEBM, MOV, M4V, and MKV wallpapers use Qt Multimedia's video renderer, loop silently, and pause or resume with A16EEN's desktop animation policy. Video previews play muted only while their tile is hovered, so opening the picker does not start every video at once. The installed `qt6-imageformats` and `qt6-multimedia` modules provide the image and video loading backends.

## Music widget artwork

The music widget randomly displays transparent animated WebP images and WebM video stickers from two collections.

Bundled artwork, committed to GitHub and shipped during install/update:

```
quickshell/a16een/assets/music-elements/
```

Add repository-owned `.webp` and `.webm` files in this folder. Subfolders are supported and both formats are deployed to `~/.config/a16een/quickshell/a16een/assets/music-elements/`.

Personal artwork, which is preserved across updates:

```
~/Pictures/a16een/music-elements/
```

Put your own `.webm` transparent stickers or `.webp` animated images in the personal folder or its subfolders. WebM remains the source format: A16EEN prepares a small RGBA animated-WebP rendering cache with FFmpeg so alpha is preserved on Linux Qt multimedia backends that flatten transparent WebM frames. The conversion is only a runtime cache; your original WebM files are never changed. If FFmpeg/libwebp preparation is unavailable, the widget falls back to the native WebM renderer.

The artwork switches both when the song changes and at unpredictable intervals between 10 and 75 seconds. It holds a maximum of **four prepared WebM animations** under `~/.cache/a16een/music-elements/`; as the queue rotates, the previous used entry is dropped when another source is available. Each prepared animation is capped at 192×192 pixels and 12 fps, only the selected animation plays, and the rest remain paused and ready. Playback and rotation pause when the music stops or a normal window overlaps the artwork area, and resume when the area is uncovered. The widget does not draw a background behind the video, so transparent pixels show through to the existing widget surface.

If the widget shows only the ♫ glyph, run:

```sh
a16 music diagnose
```

This read-only report checks the Qt WebP plugin, Qt Multimedia package, Qt library versions, WebP/WebM files in both artwork folders, the helper's discovered URLs, media metadata when `webpmux`/`ffprobe` are available, and recent Quickshell image/video-loading messages. If dependency installation was skipped on Arch Linux, run a full upgrade and install both backends with `sudo pacman -Syu --needed qt6-imageformats qt6-multimedia`.

## MPV player theme

A16EEN provides a clean white MPV on-screen controller as one centered row of separate rounded containers at the bottom: the media title, a gold play/pause button, a white timeline capsule with black played progress, subtitle/audio selectors, and a lock button. The subtitle and audio selectors open small menus above the bar so users can choose an available track. Lock mode hides every other control and blocks wheel actions until the user clicks Unlock. Controls appear while the pointer moves and auto-hide when inactive. Audio-only MPV sessions used by the A16EEN music widget are left alone.

The installer deploys the theme into an A16EEN-owned directory and backs up changed theme files. It adds a small managed include block to `~/.config/mpv/mpv.conf` rather than replacing that file or the user's `input.conf`. The MPV configuration is backed up before the include block is added or removed.

Manage the theme from the terminal:

```sh
a16 mpv theme status
a16 mpv theme off
a16 mpv theme on
```

Changes take effect the next time MPV is opened. Turning the A16EEN theme off restores MPV's standard on-screen controller and keeps the rest of the user's settings intact. An explicit opt-out is retained across A16EEN updates.

## One-command installation

Install or update A16EEN from one terminal command:

```sh
curl -fL https://raw.githubusercontent.com/Parabotx/A16EEN/main/install.sh -o /tmp/a16een-install.sh && bash /tmp/a16een-install.sh && rm -f /tmp/a16een-install.sh
```

The bootstrap is interactive by default. It shows what it will do, asks before installing A16EEN's dependency set, keeps a persistent source checkout under `~/.local/share/a16een/source`, and fast-forwards that checkout when a newer A16EEN commit exists. It does not reinstall an unchanged A16EEN checkout. Use `--non-interactive` for automation.

When dependencies are missing, the project installer uses Arch's normal full-sync transaction (`pacman -Syu --needed`) instead of performing a partial package upgrade. If the transaction fails because a mirror/database is temporarily out of sync, the interactive installer offers one forced database refresh and retry. Existing dependencies are not reinstalled.

Current automatic dependencies include:

```
niri
quickshell
foot
fuzzel
brightnessctl
playerctl
pipewire
wireplumber
upower
swaylock
gtklock
gtklock-playerctl-module
gtklock-powerbar-module
ffmpeg
xwayland-satellite
xdg-desktop-portal-gtk
networkmanager
bluez
bluez-utils
nm-connection-editor
curl
xdg-desktop-portal
xdg-utils
pacman-contrib
qt6-imageformats
qt6-multimedia
qt6-svg
```

Niri and Quickshell are available as official Arch packages.

## Updating

The normal installer is also the updater. Running the command again checks GitHub and updates only when A16EEN changed:

```sh
curl -fL https://raw.githubusercontent.com/Parabotx/A16EEN/main/install.sh -o /tmp/a16een-install.sh && bash /tmp/a16een-install.sh && rm -f /tmp/a16een-install.sh
```

After installation, update with the short flag:

```sh
a16 -u
```

You can also use the dedicated updater command:

```sh
a16-update
```

The updater supports concise flags too: `a16-update -s` shows revision status, `a16-update -r` rolls back, and `a16-update -h` shows its help. The matching A16 shortcuts are `a16 -s` for status and `a16 -b` for rollback.

Use `-y` only when you intentionally want to skip the rollback confirmation.


Updates are fast-forward-only. If the local A16EEN source has uncommitted changes, the updater stops instead of overwriting them. Previous A16EEN runtime configuration revisions are backed up under `~/.local/state/a16een/backups/`.

Use:

```sh
a16 doctor
```

to run read-only diagnostics, including Niri configuration validation.

## Manual installation from a clone

```sh
git clone https://github.com/Parabotx/A16EEN.git
cd A16EEN
bash scripts/install.sh
```

## A16EEN visual resources

A16EEN keeps its built-in asset set small and reuses open-source libraries when a feature needs a specialized visual. The curated sources and their licenses are documented in [docs/RESOURCES.md](docs/RESOURCES.md).

Useful sources include Lucide, Iconoir, Phosphor, OpenMoji, Twemoji, Lottie, Rive, and selected open-source typefaces. We do not vendor entire repositories into the desktop.

### Wallpaper locations

Built-in A16EEN wallpapers:

```
quickshell/a16een/assets/wallpapers/
```

Personal wallpapers:

```
~/Pictures/a16een/
```

A16EEN preserves the user's personal collection across updates. Root-level image files from the earlier wallpaper setup are also imported automatically during installation so existing wallpapers are not lost.

## A16EEN icon system

A16EEN uses two icon sources:

- application icons come from each application's XDG desktop entry, so the real app icon is shown in the dock and launcher;
- A16EEN's own interface icons use pinned Lucide SVG assets.

Lucide is used as a generic UI icon source because it provides a large open-source SVG collection. A16EEN pins the icon source to a known release rather than downloading from a moving branch. The installer refreshes the runtime icon set when A16EEN is installed or updated, while bundled SVG fallbacks keep the dock usable when the network is unavailable. citeturn175664search1turn815170search0

You can manually refresh the icon set with:

```sh
a16 icons
```

## A16 terminal command

A16 installs a unified `a16` command for terminal control:

```sh
a16 launcher
a16 control open
a16 overview
a16 close
a16 maximize
a16 fullscreen
a16 float
a16 center
a16 workspace 2
a16 lock
a16 logout
a16 reboot
a16 poweroff
a16 suspend
a16 hibernate
a16 volume up
a16 volume down
a16 volume mute
a16 brightness up
a16 brightness down
a16 media toggle
a16 media next
a16 screenshot
a16 screenshot-screen
a16 screenshot-window
a16 restart-shell
a16 -u
a16 -b
a16 -d
a16 -s
```

Quick shortcuts include `a16 -h` for help, `a16 -u` to update, `a16 -r` to restart the shell, `a16 -s` for status, `a16 -d` for diagnostics, `a16 -b` for rollback, and `a16 -v` for version information. Natural two-word aliases include `a16 shell restart`, `a16 app open`, `a16 control open`, `a16 screen shot`, and `a16 system update`.

Reboot and power-off require confirmation unless `--yes` / `-y` is explicitly supplied. Logout uses Niri's IPC action, which retains Niri's own confirmation behavior. The CLI keeps desktop actions behind fixed commands and arguments rather than accepting arbitrary shell input.

## Keyboard controls

```
Super + Space          Application launcher
Super + /              A16EEN command center
Super + O              Niri overview
Super + Return         Terminal
Super + X              Close window
Super + F              Fullscreen toggle
Super + T              Exit fullscreen
Super + M              Maximize column
Super + H/J/K/L        Navigate
Super + 1..6           Workspaces
Super + Shift + 1..6  Move window to workspace
Super + Alt + L        Lock screen
XF86AudioStop           Stop media (also works while locked)
Super + Alt + M         Stop media from the lock screen
```

## Architecture

```
A16EEN shell
      │
   Quickshell
      │
      Niri
      │
  Wayland / Linux
```

Long-term:

```
A16EEN shell + services
          │
   A16EEN compositor
          │
        Smithay
          │
       Wayland
          │
        Linux
```

Niri is the first compositor target, not the final boundary of the project.

## Safety direction

Application launching uses the XDG desktop-entry index exposed by Quickshell. That means A16EEN can launch applications regardless of whether they came from pacman or another source, provided the application installs a valid `.desktop` entry in an XDG application directory. The desktop-entry specification defines those application directories through `$XDG_DATA_DIRS/applications/`. Quickshell exposes visible Application entries through `DesktopEntries.applications` and provides a parsed command plus `execute()` for launching them. Apps that do not install a desktop entry (for example a bare executable or unintegrated AppImage) are intentionally not auto-executed from arbitrary launcher text. citeturn964132search2turn105124search0turn105124search9 System actions use fixed executable argument lists, and destructive session actions require a second confirmation click.

The installer does not execute package names or commands supplied by the user. On Arch, installing new packages through pacman is intentionally a full-sync operation because Arch does not support partial upgrades. It uses a fixed repository URL and a fixed dependency list. It never deletes the user's normal Niri configuration.

A16EEN is still early software. Keep your existing desktop session available as a fallback while testing new builds.

## Stage A — Foundation hardening

Stage A is the gate for future feature work. The current repository includes session-environment isolation, staged Niri validation, resilient shell supervision, Niri's XWayland integration, portal setup, foundation diagnostics, configuration backups, and safe update/rollback tooling. The remaining Stage A work is live hardware and compatibility verification; see [docs/STAGE-A.md](docs/STAGE-A.md).


## Gemini AI Assistant

A16EEN includes an optional Gemini-powered desktop assistant in **Quick Tools → A16EEN AI**.

1. Open **Quick Tools** from the navbar and select **A16EEN AI**.
2. Click **Open Google AI Studio**, create or copy a Gemini API key, and paste it into the key field.
3. Select **Save & Connect**. A16EEN tests the connection before opening the assistant.

Google AI Studio: https://aistudio.google.com/apikeys

The API key is stored locally in `~/.config/a16een/ai/gemini-api-key` with owner-only file permissions. It is sent to Google only in the Gemini API authentication header. User prompts and the system details required for a requested action are sent to Gemini for processing. The assistant does not automatically upload the clipboard, screenshots, or arbitrary file contents.

The assistant can inspect system/network status, run A16EEN diagnostics, list and change wallpapers (including a truly random choice), search and open installed desktop applications, focus workspaces, adjust supported audio/brightness/power settings, open ordinary web pages, lock the screen, and restart the A16EEN shell.

Power actions such as closing the focused window, logging out, suspending, restarting, or powering off are shown in a review card with a specific explanation and require a deliberate confirmation. Routine, reversible actions do not pause for approval. The action executor exposes a fixed allowlist of typed functions; Gemini output is never run as a shell command.

The assistant requires an internet connection and a working Gemini API key. It uses the Gemini 3.8 Flash API by default. You can check the key state with `a16 ai status` or remove the saved key with `a16 ai key remove`. The desktop's normal controls and terminal commands continue to work without AI.

## LAN Audio Sync

A16EEN's **Tools → Audio Sync** uses a clear **Share / Join** flow for nearby devices on the same private Wi-Fi/LAN.

On the host, open **Share** and press the central **Share** button while audio or video is playing in MPV. The live Share screen displays the host's active network interface names, private IPv4 addresses, and connection port. On the receiving device, open **Join**, scan for active shares, and select the host. The host gets an approval popup; once accepted, playback starts on the joining device and follows the host's playback position and pause state. The host can adjust each receiver's master volume independently. Multiple receivers can join one session.

Network scanning runs when you first enter **Join** and only runs again when you press **Refresh**. It sends discovery requests to the global broadcast, multicast address, and each active IPv4 interface's directed broadcast. If a network blocks discovery broadcasts, enter the exact host address shown under **Share Address**, including port 43817 if needed. Share and Join check that the local LAN listener is healthy and attempt to start or recover it before connecting. A16EEN adds private-network-only allow rules for TCP port 43817 and UDP port 43818 when firewalld or ufw is active. Guest Wi-Fi or client isolation can still block device-to-device traffic.

Pairing is required before control; discovery alone cannot change another device. The feature uses a per-device random credential after the host approves the request and only accepts private/local-network peers. It synchronizes MPV playback (including the A16EEN Music player); browser tabs and unrelated player apps are not captured automatically.

### Build mode: local A16EEN developer agent

Select **Build** in the assistant's mode selector when you want AI to change A16EEN itself. The agent inspects the installed source checkout, searches and reads connected components, prepares complete multi-file changes, validates supported syntax, and shows an approval card before writing anything. Approved changes are backed up and mapped into live Quickshell, Niri, and lock-screen configuration where applicable. The agent can run A16EEN's fixed quick/full test suites and roll back its latest applied change.

Build mode is scoped to the A16EEN source checkout. It does not read personal files, API keys, clipboard contents, or arbitrary directories, and it has no generic shell, sudo, or package-install capability. Changes to installer scripts and system binaries are prepared in the source tree; after approval, the agent can open a terminal for the local deployment installer. Users can also run `a16 -ul` to deploy local source changes without fetching GitHub or resetting the checkout. See [docs/AI_DEVELOPER_AGENT.md](docs/AI_DEVELOPER_AGENT.md) for the full workflow and safety model.


The navbar has dedicated icon-only **Gaming** and **A16EEN AI** containers above the workspace rail on vertical layouts. Gaming sits directly above AI and has its own visibility, background, and icon-color settings under `/navbar` → **Appearance** → **Gaming**. The Gaming tile is currently a visual entry point; its click behavior will be connected when the gaming destination is defined. Open `/navbar` → **Appearance** → **A16EEN AI** to show/hide the AI tile and adjust its background and icon color. The AI tile opens the same Gemini assistant in Quick Tools.
