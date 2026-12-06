-- Session startup: the shell, the portal/polkit agents, and the wallpaper.
-- A missing binary is harmless: Hyprland ignores the failed exec.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
    hl.exec_cmd("hyprpolkitagent")
    -- MahaShell: bar, launcher, notifications, quick settings, clipboard,
    -- wallpaper picker. It is the only thing that draws a panel; NetworkManager
    -- and BlueZ are driven from its Quick Settings instead of tray applets.
    hl.exec_cmd("qs -p /usr/share/mahadevanos/quickshell/shell.qml")
    -- The wallpaper the user last picked, or the shipped default.
    hl.exec_cmd("sh -c 'bg=$(cat \"$HOME/.config/mahadevanos/wallpaper\" 2>/dev/null); [ -f \"$bg\" ] || bg=/usr/share/backgrounds/mahadevanos/wallpaper.png; swaybg -i \"$bg\" -m fill'")
end)
