-- Keybindings. Every bind here has a line in configs/hypr/shortcuts.tsv and
-- scripts/gen-shortcuts.sh fails if the two disagree, so `mhelp keys` always
-- matches the running desktop.
local mod      = "SUPER"
local terminal = "kitty"
-- The shell's IPC entry point: one target for every panel the keybinds open.
-- `qs ipc` resolves the running instance by config path, so the path is not
-- optional: without it every keybind failed with "Could not find default config
-- directory or shell.qml" (found by booting the M4 ISO).
local shell    = "qs -p /usr/share/mahadevanos/quickshell/shell.qml ipc call mahashell "

hl.bind(mod .. " + Q",      hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + D",      hl.dsp.exec_cmd(shell .. "launcher"))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd("dolphin"))
hl.bind(mod .. " + V",      hl.dsp.exec_cmd(shell .. "clipboard"))
hl.bind(mod .. " + SHIFT + E", hl.dsp.exec_cmd(shell .. "settings"))
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd(shell .. "wallpaper"))
hl.bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd(shell .. "center"))

hl.bind(mod .. " + C",      hl.dsp.window.close())
hl.bind(mod .. " + SHIFT + Q", hl.dsp.exit())
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
hl.bind(mod .. " + Space",  hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + P",      hl.dsp.window.pseudo())
hl.bind(mod .. " + J",      hl.dsp.layout("togglesplit"))

hl.bind(mod .. " + left",   hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right",  hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + up",     hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + down",   hl.dsp.focus({ direction = "down" }))

hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + mouse:272",  hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273",  hl.dsp.window.resize(), { mouse = true })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),       { locked = true, repeating = true })
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("playerctl play-pause"),                             { locked = true })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("playerctl next"),                                   { locked = true })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("playerctl previous"),                               { locked = true })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl set +5%"),                            { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"),                           { locked = true, repeating = true })

-- Screenshots go to the clipboard (and the wallpaper/screenshot buttons in
-- Quick Settings do the same thing from the panel).
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("grim -g \"$(slurp)\" - | wl-copy"))
hl.bind(mod .. " + PRINT",     hl.dsp.exec_cmd("grim - | wl-copy"))
hl.bind(mod .. " + ALT + R",   hl.dsp.exec_cmd("sh -c 'mkdir -p ~/Videos; if pgrep -x wf-recorder >/dev/null; then pkill -INT -x wf-recorder; else nohup wf-recorder -f ~/Videos/mahaos-$(date +%Y%m%d-%H%M%S).mp4 >/dev/null 2>&1 & fi'"))

-- Start hyprlock directly. `loginctl lock-session` was the first attempt and it
-- did nothing: Hyprland does not listen for logind's Lock signal and no other
-- client did either, so the bind (and the Lock button) left the screen open
-- (found by pressing it on the M4 ISO).
hl.bind(mod .. " + SHIFT + L", hl.dsp.exec_cmd("pidof hyprlock >/dev/null || hyprlock"))

-- Reload after editing the config: a typo must be recoverable without a logout.
hl.bind(mod .. " + SHIFT + R", hl.dsp.reload_config())
-- Last resort for a config that Hyprland itself rejects: put the shipped
-- defaults back (the compositor keeps running on its built-in defaults until
-- it is restarted, and tty2 is always reachable with Ctrl+Alt+F2).
hl.bind(mod .. " + SHIFT + ALT + R", hl.dsp.exec_cmd("kitty -e mahadevanos-reset-hyprland"))
