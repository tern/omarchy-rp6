-- Retroid Pocket 6 (QCS8550) display override for Omarchy.
-- Visionox VTDR6130 native DRM mode is 1080x1920@120; Wayland transform = 1
-- (90 deg CCW = 270 deg CW) produces right-side-up 1920x1080@120Hz (1280x720 @ 1.5x).
hl.monitor({
  output    = "DSI-1",
  mode      = "1080x1920@120",
  position  = "0x0",
  scale     = 1.5,
  transform = 1,
})

-- External USB-C DP / HDMI displays run at native resolution, scale 1.
hl.monitor({
  output   = "",
  mode     = "preferred",
  position = "auto",
  scale    = 1,
})

hl.env("GDK_SCALE", "1")
