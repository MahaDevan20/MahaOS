-- Colours, gaps, decoration and animations. The accent is #23ebd1, the same
-- teal the shell, Kitty and the GRUB theme use.
hl.config({
    general = {
        gaps_in      = 4,
        gaps_out     = 8,
        border_size  = 2,
        col = {
            active_border   = { colors = { "rgba(23ebd1ee)", "rgba(1b6b7aee)" }, angle = 45 },
            inactive_border = "rgba(2a3644aa)",
        },
        resize_on_border = true,
        layout           = "dwindle",
    },

    decoration = {
        rounding         = 8,
        active_opacity   = 1.0,
        inactive_opacity = 0.96,
        blur = {
            enabled = true,
            size    = 4,
            passes  = 2,
        },
        shadow = {
            enabled      = true,
            range        = 12,
            render_power = 3,
            color        = "rgba(00000055)",
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    misc = {
        force_default_wallpaper  = 0,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        focus_on_activate        = true,
    },
})

hl.curve("easeOut", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.0 } } })

hl.animation({ leaf = "global",     enabled = true, speed = 4, bezier = "easeOut" })
hl.animation({ leaf = "windows",    enabled = true, speed = 4, bezier = "easeOut" })
hl.animation({ leaf = "fade",       enabled = true, speed = 4, bezier = "easeOut" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "easeOut", style = "slide" })
