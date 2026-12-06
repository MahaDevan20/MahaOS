-- Layer rules and window rules.
--
-- The shell's own surfaces are marked so a blur can be applied to the bar and
-- the popups without turning blur on for every layer surface.
hl.layer_rule({ name = "mahashell-bar", match = { namespace = "mahashell-bar" } })

-- Floating utility windows that should not be tiled.
hl.window_rule({ match = { class = "^(pavucontrol|nm-connection-editor|blueman-manager)$" }, float = true })
hl.window_rule({ match = { class = "^(qt6ct|nwg-look)$" }, float = true })
-- File dialogs follow their parent application.
hl.window_rule({ match = { title = "^(Open File|Save File|Choose File)$" }, float = true })
