-- Retroid Pocket 6 keybinding overrides for Omarchy.
o.bind("SUPER + SHIFT + K", "Toggle on-screen keyboard", "rp6-osk-toggle")
o.bind("SUPER + SHIFT + G", "Toggle gamepad/desktop input mode", "rp6-input-mode toggle")

-- Keep Squeekboard and its touch candidate bar usable above lock screen if needed.
hl.layer_rule({ match = { namespace = "^osk$" }, above_lock = 2 })
hl.layer_rule({ match = { namespace = "^rp6-ime-candidates$" }, above_lock = 2 })

-- Scope Squeekboard action-row keysyms strictly to Squeekboard's
-- virtual keyboard so physical keyboards and InputPlumber are never affected.
-- F8-F12 are hardcoded in Squeekboard 1.43.1's keymap_idx = 0 so tapping the
-- action row never switches XKB keymaps under fcitx5's cached keyboard grab.
local osk_device = "hl-virtual-keyboard-squeekboard"
local osk_only = { inclusive = true, list = { osk_device } }
hl.device({ name = osk_device, resolve_binds_by_sym = true })
o.bind("F8", "OSK: toggle split/center layout", "rp6-osk-layout toggle", { device = osk_only })
o.bind("F9", "OSK: toggle IME", "rp6-ime-toggle", { device = osk_only })
o.bind("F10", "OSK: clipboard", "omarchy-menu-clipboard", { device = osk_only })
o.bind("F11", "OSK: emoji", "omarchy-menu-emoji", { device = osk_only })
o.bind("F12", "OSK: hide", "rp6-osk-toggle hide", { device = osk_only })
