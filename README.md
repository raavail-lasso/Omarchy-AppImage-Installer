# omarchy-appimage-installer

Install AppImages onto [Omarchy](https://omarchy.org) as first-class desktop
apps — real icon, real launcher, real `$PATH` command — and uninstall them
again without leaving orphaned handlers and config dirs behind.

An AppImage is a single executable file. Download it and nothing knows it
exists: no menu entry, no icon, no command. The usual fix is a hand-written
`.desktop` file, which then rots. This does it properly, and — the part nobody
bothers with — tracks enough to undo it later.

## What it does

- **Lifts the app's own metadata** out of the bundle: name, icon, categories,
  MIME types, window class. No guessing, no hand-written launchers.
- **Installs the icon at its real size** into the hicolor theme, so GTK and Qt
  stop rescaling a 512px icon it found in the `256x256` directory.
- **Fixes Electron apps on Wayland.** Detects Electron bundles and adds the
  Ozone flags, so they render natively on Hyprland instead of through XWayland.
- **Puts it on `$PATH`.** `~/.local/bin/<name>` symlinks to the AppImage.
- **Uninstalls cleanly**, including the URL-scheme handlers the app registered
  behind your back and its `mimeapps.list` lines — then *offers*, separately,
  to purge its config dirs and keyring secrets.
- **Adds menu rows.** `Super+Space → Install → AppImage` and
  `Super+Space → Remove → AppImage`.
- **Handles double-clicks.** Opening an `.AppImage` in a file manager runs the
  installer in a floating terminal.

## Requirements

Omarchy (for `omarchy-menu-select`, `omarchy-notification-send` and
`omarchy-launch-floating-terminal-with-presentation`) and `python3` to merge
the menu file. `fuse2` is needed to *run* most AppImages — `appimage-install`
offers to add it if it is missing. Installing works without it either way,
since metadata is read with `--appimage-extract`, which does not use FUSE.

## Install

```bash
git clone https://github.com/raavail-lasso/Omarchy-AppImage-Installer.git ~/Projects/Omarchy-AppImage-Installer
~/Projects/Omarchy-AppImage-Installer/install.sh
```

The repo is public, so the HTTPS clone needs no SSH key or login on a fresh
machine. `install.sh` resolves its own location, so it runs from any directory
— no `cd` required.

That is the whole setup. Nothing else has to be carried across from your other
machines: this repo is self-contained, with no config or manifests of its own.

It does three things:

1. Symlinks `bin/` into `~/.local/bin`, putting `appimage-install` on `$PATH`.
2. Symlinks the handler into `~/.local/share/applications` and makes it the
   default for `application/vnd.appimage`, so double-clicking an `.AppImage`
   in a file manager opens the installer.
3. Adds the two `appimage` rows to
   `~/.config/omarchy/extensions/omarchy-menu.jsonc`.

Nothing package-owned is modified, so `omarchy update` will not revert any of it.

Re-running is safe and is how you update: after a `git pull` the commands
update themselves, since they are symlinks into the repo, and the menu rows are
replaced rather than appended.

## Usage

```bash
appimage-install ~/Downloads/Obsidian-1.8.10.AppImage
appimage-install --list
appimage-install --remove obsidian
appimage-install --prune
```

Or use the menu: `Super+Space → Install → AppImage` lists every `.AppImage` in
Downloads, Desktop and your home directory.

### Install options

| Option | Effect |
|---|---|
| `--name NAME` | Display name (default: the AppImage's own metadata) |
| `--electron` / `--no-electron` | Force the Wayland/Ozone flags on or off (auto-detected) |
| `--no-sandbox` | Add `--no-sandbox`, if the app refuses to start without it |
| `--extra-args ARGS` | Extra arguments appended to `Exec=` |
| `--categories CATS` | Desktop categories, e.g. `Development;IDE;` |
| `--keep` | Copy the AppImage instead of moving it |

### Removal and purging

`--remove` shows three groups before touching anything: what this tool created,
what the *app* registered that is now orphaned, and the app's own data
directories and keyring secrets.

The third group has its own confirmation. `-y` covers the first two only —
`--purge` is the only way to auto-approve deleting data this tool did not
create. `--no-purge` skips the question entirely.

It also refuses to remove a running app without `--force`, because a live
AppImage holds a FUSE mount over the file being deleted.

## Where things go

| Path | What |
|---|---|
| `~/Applications/<slug>.AppImage` | The AppImage itself |
| `~/.local/bin/<slug>` | Symlink onto `$PATH` |
| `~/.local/share/applications/<slug>.desktop` | The launcher |
| `~/.local/share/icons/hicolor/<size>/apps/<slug>.*` | The icon |

Each generated launcher carries `X-AppImage-Installer=appimage-install`,
`X-AppImage-Path=` and `X-AppImage-AppName=`. The first is the ownership
marker — removal refuses to touch any `.desktop` without it. The third is the
app's *internal* name, which rarely matches its display name and is what makes
`--purge` able to find its data.

## Uninstall

There are two different things you might mean, and they are separate commands:

| Goal | Command |
|---|---|
| Remove one app you installed | `appimage-install --remove <name>` |
| Remove this tooling itself | `./install.sh --uninstall` |

**Order matters.** Remove the apps first, while `appimage-install` still
exists:

```bash
appimage-install --list                # what is installed
appimage-install --remove <name>       # repeat per app; offers to purge its data
~/Projects/Omarchy-AppImage-Installer/install.sh --uninstall
rm -rf ~/Projects/Omarchy-AppImage-Installer     # optional
```

`install.sh --uninstall` removes the command symlinks, the MIME handler and its
`mimeapps.list` lines, and both menu rows. It only unlinks symlinks that point
back into this repo, so the per-app `~/.local/bin/<slug>` links survive.

**AppImages you installed are left alone** — their launchers point straight at
`~/Applications`, so they keep working with this repo gone. It lists any that
are still installed and says so. But `appimage-install --remove` is the only
thing that knows how to clean them up properly, so deleting the repo first
leaves you removing launchers, icons and `mimeapps.list` lines by hand.

Note that `appimage-install --uninstall` is *not* a flag — it exits with
`unknown option`. The uninstaller is `install.sh`.
