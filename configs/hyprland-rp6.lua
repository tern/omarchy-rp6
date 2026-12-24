-- Retroid Pocket 6 (QCS8550) handheld Hyprland 0.57+ Lua configuration.
-- Installed to ~/.config/hypr/hyprland.lua for Phase 2 bring-up.

-- Visionox VTDR6130 native DRM mode is 1080x1920@120 with DTS rotation = <270>.
-- Wayland wl_output_transform is counter-clockwise: transform = 1 is 90° CCW
-- (270° CW), matching fbcon=rotate:3 right-side-up landscape on RP6.
hl.monitor({
    output    = "DSI-1",
    mode      = "1080x1920@120",
    position  = "0x0",
    scale     = 1.5,
    transform = 1,
})

-- External USB-C DP / HDMI displays run at native resolution with 1.0 scale.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in     = 3,
        gaps_out    = 6,
        border_size = 3,
        col = {
            active_border   = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },
        layout      = "dwindle",
    },

    decoration = {
        rounding = 6,
    },

    input = {
        kb_layout = "us",
        follow_mouse = 1,
        touchdevice = {
            output    = "DSI-1",
            transform = 1,
        },
    },

    misc = {
        disable_hyprland_logo = false,
    },
})

-- Open a Wayland-native terminal automatically on Phase 2 startup.
hl.on("hyprland.start", function()
    hl.exec_cmd("foot")
end)

-- Minimal Phase 2 bindings for USB/BT keyboard testing.
hl.bind("SUPER + Return", hl.dsp.exec_cmd("foot"))
hl.bind("SUPER + Q",      hl.dsp.exec_cmd("foot"))
hl.bind("SUPER + C",      hl.dsp.window.close())
hl.bind("SUPER + M",      hl.dsp.exit())

-- RP6 physical volume rocker (gpio-keys) and brightness controls.
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),  { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),       { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),      { locked = true, repeating = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                   { locked = true, repeating = true })
