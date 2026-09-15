#!/bin/bash
# Install omarchy-appimage-installer: link the commands, register the
# .AppImage MIME handler, and add the Omarchy menu rows.
#
# Idempotent — safe to re-run after a `git pull`.
# Undo it all with: ./install.sh --uninstall
#
# Overridable for testing: BIN_DIR, DESKTOP_DIR, MENU_FILE, MIMEAPPS

set -e
ROOT="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"

BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
DESKTOP_DIR="${DESKTOP_DIR:-$HOME/.local/share/applications}"
MENU_FILE="${MENU_FILE:-$HOME/.config/omarchy/extensions/omarchy-menu.jsonc}"
MIMEAPPS="${MIMEAPPS:-$HOME/.config/mimeapps.list}"
HANDLER=appimage-install-handler.desktop

say() { printf '\n\e[1m%s\e[0m\n' "$*"; }
die() { printf '\e[31mError:\e[0m %s\n' "$*" >&2; exit 1; }

ACTION=install
case "${1:-}" in
  "")          ;;
  --uninstall) ACTION=uninstall ;;
  -h|--help)   echo "Usage: ./install.sh [--uninstall]"; exit 0 ;;
  *)           die "unknown option: $1 (try --help)" ;;
esac

# Delete a row from the JSONC menu file by key. Splicing the line out keeps the
# surrounding comments, which a JSON round-trip would discard.
menu_remove() {
  python3 - "$MENU_FILE" "$1" <<'PY'
import re, sys
menu_path, key = sys.argv[1], sys.argv[2]
try:
    s = open(menu_path).read()
except FileNotFoundError:
    sys.exit(0)
m = re.search(r'^[ \t]*"%s"[ \t]*:.*$' % re.escape(key), s, re.M)
if not m:
    print(f"  not present: {key}"); sys.exit(0)
end = m.end() + (1 if s[m.end():m.end() + 1] == '\n' else 0)
s = s[:m.start()] + s[end:]
# Removing the last row leaves "…,\n}", which is invalid.
s = re.sub(r',(\s*)\}(\s*)$', r'\1}\2', s)
open(menu_path, 'w').write(s)
print(f"  removed row: {key}")
PY
}

if [[ $ACTION == uninstall ]]; then
  say "Unlinking commands from $BIN_DIR"
  for f in "$ROOT"/bin/*; do
    b=$(basename "$f") link="$BIN_DIR/$b"
    # Only our own symlinks — the per-app links appimage-install creates point
    # into ~/Applications and must survive.
    if [[ -L $link && $(readlink -f "$link") == "$(readlink -f "$f")" ]]; then
      rm -f "$link"; echo "  $b"
    else
      echo "  skipped $b (not a link into this repo)"
    fi
  done

  say "Deregistering the .AppImage file handler"
  rm -f "$DESKTOP_DIR/$HANDLER"
  if [[ -f $MIMEAPPS ]]; then
    # Three shapes: sole value, mid-list, and last-in-list.
    sed -i "\|=$HANDLER;\?\$|d; s|$HANDLER;||g; s|;$HANDLER\$||" "$MIMEAPPS"
    echo "  cleaned $MIMEAPPS"
  fi
  update-desktop-database "$DESKTOP_DIR" &>/dev/null || true

  say "Removing the Omarchy menu rows"
  for row in "$ROOT"/menu/*.jsonc; do
    menu_remove "$(python3 -c 'import re,sys; print(re.search(r"\"([^\"]+)\"", open(sys.argv[1]).read()).group(1))' "$row")"
  done

  say "Done"
  # Apps installed by this tool keep working: their launchers point straight at
  # ~/Applications, and their $PATH symlinks were never ours to remove.
  mapfile -t still < <(grep -ls '^X-AppImage-Installer=appimage-install$' "$DESKTOP_DIR"/*.desktop 2>/dev/null || true)
  if (( ${#still[@]} )); then
    echo "  ${#still[@]} installed AppImage(s) left in place and still working:"
    for d in "${still[@]}"; do echo "    $(sed -n 's/^Name=//p' "$d" | head -1)"; done
    echo "  To remove those too, do it before deleting this repo:"
    echo "    $ROOT/bin/appimage-install --remove <name>"
  else
    echo "  Nothing else installed. The repo directory can be deleted."
  fi
  exit 0
fi

say "Checking prerequisites"
for c in omarchy-menu-select omarchy-notification-send omarchy-launch-floating-terminal-with-presentation; do
  command -v "$c" >/dev/null || die "  $c not found — this needs Omarchy (https://omarchy.org)."
done
command -v python3 >/dev/null || die "  python3 not found (needed to merge the menu file)."
pacman -Q fuse2 &>/dev/null || echo "  note: fuse2 is missing; appimage-install will offer to add it"
echo "  ok"

say "Linking commands into $BIN_DIR"
mkdir -p "$BIN_DIR"
for f in "$ROOT"/bin/*; do
  ln -sfn "$f" "$BIN_DIR/$(basename "$f")"
  echo "  $(basename "$f")"
done
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "  WARNING: $BIN_DIR is not on your PATH" ;;
esac

say "Registering the .AppImage file handler"
mkdir -p "$DESKTOP_DIR"
ln -sfn "$ROOT/applications/$HANDLER" "$DESKTOP_DIR/$HANDLER"
update-desktop-database "$DESKTOP_DIR" &>/dev/null || true
xdg-mime default "$HANDLER" \
  application/vnd.appimage application/x-iso9660-appimage 2>/dev/null ||
  echo "  WARNING: could not set the default handler; double-click install may not work"
echo "  double-clicking an .AppImage now opens the installer"

say "Adding the Omarchy menu rows"
mkdir -p "$(dirname "$MENU_FILE")"
[[ -f $MENU_FILE ]] || printf '{\n}\n' > "$MENU_FILE"
for row in "$ROOT"/menu/*.jsonc; do
  python3 - "$MENU_FILE" "$row" <<'PY'
import re, sys
menu_path, row_path = sys.argv[1], sys.argv[2]
row = open(row_path).read().strip().rstrip(',')
key = re.search(r'"([^"]+)"', row).group(1)
s = open(menu_path).read()

# Replacing keeps the file idempotent; appending twice would corrupt it.
pattern = re.compile(r'^[ \t]*"%s"[ \t]*:.*$' % re.escape(key), re.M)
m = pattern.search(s)
if m:
    # Keep the old line's trailing comma: a replaced row is not always the last
    # one, and dropping it leaves the file invalid. Splice rather than re.sub,
    # which would treat backslashes in the row as replacement escapes.
    comma = ',' if m.group(0).rstrip().endswith(',') else ''
    s = s[:m.start()] + row + comma + s[m.end():]
    action = "replaced"
else:
    idx = s.rindex('}')
    body = s[:idx].rstrip()
    if body and not body.endswith((',', '{')):
        body += ','
    s = body + '\n' + row + '\n}\n'
    action = "added"
open(menu_path, 'w').write(s)
print(f"  {action} row: {key}")
PY
done

say "Done"
cat <<'TXT'
  Super+Space -> Install -> AppImage picks a downloaded .AppImage.
  Super+Space -> Remove  -> AppImage uninstalls one (hidden until you have one).

  Commands:
    appimage-install <file.AppImage>    install one (see --help for options)
    appimage-install --list             list what this installed
    appimage-install --remove <name>    uninstall, with optional data purge
    appimage-install --prune            report dangling launchers and orphans

  Undo this installer with: ./install.sh --uninstall
TXT
