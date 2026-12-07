#!/usr/bin/env bash
# Offline checks for the M4 desktop: the Quickshell shell, the split Hyprland
# config, the SDDM greeter theme and the packages that ship them.
#
#   tests/desktop/check-shell.sh
#
# Nothing here needs a running session or a built ISO. What it cannot check is
# that the panel looks right: that is done in QEMU (scripts/test-install-auto.sh
# and the live-session screenshot in tests/evidence/).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
pass=0
fail=0
ok()   { echo "ok: $*"; pass=$((pass + 1)); }
bad()  { echo "FAIL $*"; fail=$((fail + 1)); }

cd "$ROOT" || exit 1

echo "=== the Quickshell shell parses"
shell_files=(configs/quickshell/*.qml)
if command -v qmllint >/dev/null 2>&1; then
  for f in "${shell_files[@]}"; do
    if qmllint "$f" >/tmp/qmllint.log 2>&1; then
      ok "$(basename "$f") parses"
    else
      bad "$(basename "$f") does not parse:"
      head -5 /tmp/qmllint.log
    fi
  done
else
  echo "note: qmllint not installed; QML syntax not checked here"
fi
# `function f(): void` is valid QML (qmllint accepts it) but qmlformat rejects
# it, so qmllint is the parser of record.

echo "=== every QML file is installed by the package"
for f in "${shell_files[@]}"; do
  grep -q 'configs/quickshell/"\*\.qml' packaging/mahadevanos-settings/PKGBUILD ||
    { bad "the PKGBUILD does not install the .qml files"; break; }
done
[[ -f configs/quickshell/shell.qml ]] && ok "shell.qml exists" || bad "shell.qml is missing"
grep -q 'Theme.js' packaging/mahadevanos-settings/PKGBUILD \
  && ok "Theme.js is installed" || bad "Theme.js is not installed"
grep -q 'usr/share/mahadevanos/quickshell' packaging/mahadevanos-settings/PKGBUILD \
  && ok "the shell lands in /usr/share/mahadevanos/quickshell" \
  || bad "the shell install path is missing from the PKGBUILD"

echo "=== the session starts the shell"
grep -q 'qs -p /usr/share/mahadevanos/quickshell/shell.qml' configs/hypr/modules/60-autostart.lua \
  && ok "autostart starts MahaShell" || bad "autostart does not start the shell"
grep -q 'mahashell' configs/hypr/modules/50-binds.lua \
  && ok "the keybinds go through the shell IPC target" || bad "no keybind talks to the shell"
grep -q 'ipc call mahashell' configs/hypr/modules/50-binds.lua \
  && ok "the keybinds use qs ipc call mahashell" || bad "the keybinds use a different IPC call"

echo "=== the clipboard history is fed"
grep -q 'wl-paste --type text --watch cliphist store' configs/hypr/modules/60-autostart.lua \
  && ok "text clipboard changes are stored" || bad "nothing feeds cliphist (the panel would be empty)"
grep -q 'wl-paste --type image --watch cliphist store' configs/hypr/modules/60-autostart.lua \
  && ok "image clipboard changes are stored" || bad "images are never stored"

 echo "=== the Hyprland config is split and complete"
mapfile -t listed < <(sed -n 's/^[[:space:]]*"\([0-9][0-9]-[a-z]*\)",$/\1/p' configs/hypr/hyprland.lua)
mapfile -t present < <(find configs/hypr/modules -name '*.lua' -printf '%f\n' | sed 's/\.lua$//' | sort)
if (( ${#listed[@]} == 0 )); then
  bad "the loader does not list any modules"
else
  ok "the loader lists ${#listed[@]} modules"
fi
for m in "${present[@]}"; do
  printf '%s\n' "${listed[@]}" | grep -qx "$m" || bad "module $m exists but the loader does not load it"
done
for m in "${listed[@]}"; do
  [[ -f "configs/hypr/modules/$m.lua" ]] || bad "the loader names $m but the file is missing"
done
(( ${#present[@]} == ${#listed[@]} )) && ok "loader and modules/ agree (${#present[@]} files)"

echo "=== keybindings are documented"
if bash scripts/gen-shortcuts.sh --check; then
  ok "learning/shortcuts.md matches the config"
else
  bad "learning/shortcuts.md is stale (run scripts/gen-shortcuts.sh)"
fi
binds=$(grep -cE '^[[:space:]]*hl\.bind\(' configs/hypr/modules/50-binds.lua)
(( binds > 0 )) && ok "$binds binds in 50-binds.lua" || bad "no binds in 50-binds.lua"

echo "=== the safe fallback exists"
[[ -x scripts/mahadevanos-reset-hyprland ]] \
  && ok "mahadevanos-reset-hyprland is executable" \
  || bad "scripts/mahadevanos-reset-hyprland is missing or not executable"
grep -q 'mahadevanos-reset-hyprland' packaging/mahadevanos-settings/PKGBUILD \
  && ok "the repair script is packaged" || bad "the repair script is not packaged"
grep -q 'SHIFT + ALT + R' configs/hypr/modules/50-binds.lua \
  && ok "a keybind opens the repair script" || bad "no keybind for the repair script"
grep -q 'pcall(dofile' configs/hypr/hyprland.lua \
  && ok "one bad module cannot take the session down" || bad "the loader is not defensive"
grep -q 'Ctrl + Alt + F2' learning/desktop.md \
  && ok "the TTY escape hatch is documented" || bad "the TTY escape hatch is not documented"

echo "=== hyprlock is configured"
[[ -f configs/hypr/hyprlock.conf ]] && ok "hyprlock.conf exists" || bad "hyprlock.conf is missing"
grep -q 'input-field' configs/hypr/hyprlock.conf \
  && ok "hyprlock.conf has a password field" || bad "hyprlock.conf has no input-field"
grep -q 'exec_cmd("pidof hyprlock >/dev/null || hyprlock")' configs/hypr/modules/50-binds.lua \
  && ok "the lock bind starts hyprlock" || bad "the lock bind does not start hyprlock"

echo "=== the SDDM greeter theme"
for f in Main.qml metadata.desktop theme.conf angle-down.png; do
  [[ -f "configs/sddm/theme/$f" ]] && ok "theme/$f exists" || bad "theme/$f is missing"
done
grep -q 'Theme-API=2.0' configs/sddm/theme/metadata.desktop \
  && ok "the theme declares Theme-API=2.0" || bad "the theme has no Theme-API"
grep -q 'sddm.login' configs/sddm/theme/Main.qml \
  && ok "the theme logs in" || bad "the theme never calls sddm.login"
grep -q '^Current=mahadevanos' configs/sddm/10-mahadevanos.conf \
  && ok "SDDM selects the theme" || bad "SDDM still selects another theme"
grep -q 'usr/share/sddm/themes/mahadevanos' packaging/mahadevanos-branding/PKGBUILD \
  && ok "the theme is packaged" || bad "the theme is not packaged"

echo "=== the ISO carries the shell packages"
for p in quickshell cliphist hyprlock wf-recorder plymouth; do
  grep -qx "$p" iso/packages/desktop.txt \
    && ok "$p is in iso/packages/desktop.txt" || bad "$p is not in the ISO package list"
done
grep -q "'quickshell'" packaging/mahadevanos-settings/PKGBUILD \
  && ok "mahadevanos-settings depends on quickshell" || bad "the dependency is missing"

echo "=== Dolphin is configured the way the spec asks"
grep -q '^ShowTerminalPanel=true' configs/dolphin/dolphinrc \
  && ok "Dolphin starts with its terminal panel open" || bad "the terminal panel is not enabled"
grep -q '^BrowseThroughArchives=true' configs/dolphin/dolphinrc \
  && ok "Dolphin browses archives" || bad "archive browsing is not enabled"
for p in konsole dolphin-plugins kio-extras ark; do
  grep -qx "$p" iso/packages/desktop.txt \
    && ok "$p is in the ISO (Dolphin terminal/Git/network/archives)" \
    || bad "$p is missing from the ISO package list"
done

 echo "=== Plymouth is enabled on the installed system"
grep -q 'plymouth' installer/postinstall/10-mkinitcpio.sh \
  && ok "the mkinitcpio hook is installed" || bad "the plymouth hook is missing"
grep -q 'plymouth-set-default-theme mahadevanos' installer/postinstall/10-mkinitcpio.sh \
  && ok "the branded theme is selected" || bad "the theme is never selected"
grep -q 'splash' installer/calamares/modules/grubcfg.conf \
  && ok "the installed cmdline asks for the splash" || bad "the cmdline has no splash"

echo "=== the beginner guide knows the desktop"
[[ -f learning/desktop.md ]] && ok "learning/desktop.md exists" || bad "learning/desktop.md is missing"
if MAHADEVANOS_DOCS="$ROOT/learning" bash learning/mhelp desktop >/tmp/mhelp-desktop.txt 2>&1; then
  ok "mhelp desktop prints the guide"
  grep -q 'Quick Settings' /tmp/mhelp-desktop.txt \
    && ok "the guide explains Quick Settings" || bad "the guide does not mention Quick Settings"
else
  bad "mhelp desktop failed"
fi
grep -q 'desktop' packaging/mahadevanos-learning/PKGBUILD \
  && ok "the guide is packaged" || bad "the guide is not packaged"

echo
echo "tests/desktop/check-shell.sh: $pass passed, $fail failed"
(( fail == 0 ))
