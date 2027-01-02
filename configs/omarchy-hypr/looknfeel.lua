-- Compact spacing suited for Retroid Pocket 6 5.5" display (1280x720 logical).
hl.config({
  general = {
    gaps_in     = 3,
    gaps_out    = 6,
    border_size = 2,
  },
})

-- Float Steam game windows so fixed-aspect engines do not flicker when tiled.
o.window("^steam_app_.*", {
  float        = true,
  center       = true,
  idle_inhibit = "focus",
})

-- Launch Steam Big Picture Mode (English / Chinese UI) and PPSSPP fullscreen in gaming mode.
-- Also tile Big Picture (overriding Omarchy's default float on class "steam") and
-- re-fullscreen it on focus so exiting a game never leaves it as an off-screen floating window.
o.window({ class = "steam", title = "^Steam Big Picture (Mode|模式)$" }, {
  tile         = true,
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})
hl.on("window.active", function(window)
  if not window then
    return
  end
  if window.class == "steam" and (window.title == "Steam Big Picture Mode" or window.title == "Steam Big Picture 模式") then
    if (window.fullscreen or 0) == 0 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = window }))
    end
  end
end)
o.window("^PPSSPPSDL$", {
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})
o.window("^com\\.libretro\\.RetroArch$", {
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})
o.window("^retroarch$", {
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})

-- Work around Hyprland hardware-cursor rendering crashes on the RP6 GPU.
hl.config({
  cursor = {
    no_hardware_cursors = true,
  },
})
