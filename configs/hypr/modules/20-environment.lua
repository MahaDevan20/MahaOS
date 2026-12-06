-- Session environment. Cursor size is what GTK and Qt both read, and
-- QT_QPA_PLATFORMTHEME makes Qt applications follow qt6ct's palette.
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Wayland for every toolkit that still needs to be told, and the xdg-desktop-portal
-- backend Hyprland ships. Without this, screencopy in the shell and portal-based
-- screenshots land on the GTK portal instead.
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
