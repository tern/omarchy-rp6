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
  idle_inhibit = "fullscreen",
})

-- Launch Steam Big Picture Mode (English / Chinese UI) and PPSSPP fullscreen in gaming mode.
o.window({ class = "steam", title = "^Steam Big Picture (Mode|模式)$" }, {
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})
o.window("^PPSSPPSDL$", {
  fullscreen   = true,
  idle_inhibit = "fullscreen",
})
