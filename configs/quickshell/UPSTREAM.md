# Upstream provenance

MahaShell is the MahaDevan's OS desktop shell. It runs on **Quickshell**, the
QML toolkit for Wayland shells, and is written against one pinned version of it.

| What | Value |
|---|---|
| Toolkit | `quickshell` 0.3.2-1 (Arch `extra`, present at the pinned archive date `2026/11/01`) |
| Toolkit upstream | <https://git.outfoxxed.me/quickshell/quickshell>, tag `v0.3.2` |
| Toolkit licence | `LGPL-3.0-only` (LICENSE text kept as `LICENSE.LGPL-3.0`) |
| Our QML | MIT, like the rest of this repository (see `LICENSE` at the repo root) |

The QML in this directory is our own code. It uses only the types that the
installed `quickshell` package exports in
`/usr/lib/qt6/qml/Quickshell/**/quickshell-*.qmltypes` (the authoritative API
for 0.3.2), so no API is guessed: `PanelWindow`, `Variants`, `Scope`,
`SystemClock`, `DesktopEntries`, `QsMenuAnchor`, `Quickshell.Io.Process`,
`Quickshell.Hyprland`, `Quickshell.Networking`, `Quickshell.Bluetooth`,
`Quickshell.Services.{Pipewire,UPower,SystemTray,Notifications}`.

## Upstream shell configurations that were evaluated

The blueprint (M4) asks to adopt and fork a Quickshell-based Hyprland shell
rather than write one. These were the candidates:

| Upstream | Licence | Why it was not forked |
|---|---|---|
| Caelestia (`caelestia-dots/shell`) | GPL-3.0 | Large GPL tree, its own installer, Python and extra Qt modules; rebranding means carrying a GPL derivative of thousands of lines we would then have to keep in sync. |
| end-4 `dots-hyprland` | GPL-3.0 | Same licensing weight, and its shell expects its own Hyprland config, keybinds and theme set (it would replace `configs/hypr`, not extend it). |
| `noctalia-shell` | MIT | Closest fit licence-wise, but it pins its own Quickshell range, ships a daemon plus a settings app, and duplicates NetworkManager/Bluetooth handling we already drive from one place. |
| Quickshell's own examples | LGPL-3.0 | The `v0.3.2` source tarball does not contain them (they live outside the release archive), so there was nothing to pin to a commit. |

What all of them have in common is that every panel control still has to be
wired to *this* system: NetworkManager through Quickshell's networking service,
PipeWire for volume, brightnessctl for backlight, cliphist for the clipboard,
hyprlock for locking, `qs ipc` for the keybinds in `configs/hypr/modules/50-binds.lua`.
Forking would have added a large, GPL, fast-moving dependency in front of that
work.

**Decision:** ship a small shell of our own (11 QML files, ~1.1k lines), pinned
to Quickshell 0.3.2. If a future release wants an upstream theme or layout, the
panel is small enough to lift the pieces from one without adopting its whole
tree. This file is the record the blueprint asks for; it must be updated (with
the new tag and commit) whenever the toolkit version moves.

## Verifying the pin

```bash
pacman -Si quickshell | grep -E 'Version|Licenses'   # 0.3.2-1, LGPL-3.0-only
quickshell --version
```
