-- Retroid Pocket 6 keybinding overrides for Omarchy.
o.bind("SUPER + SHIFT + K", "Toggle on-screen keyboard", "rp6-osk-toggle")
o.bind("SUPER + SHIFT + G", "Toggle gamepad/desktop input mode", "rp6-input-mode toggle")
o.bind("SUPER + SHIFT + L", "Toggle RP6 handheld launcher", "rp6-launcher-toggle")
o.rebind("XF86PowerOff", "Turn off screen (keep running)", "rp6-screen-off")
o.bind("SUPER + ALT + O", "Turn off screen (keep running)", "rp6-screen-off")

-- Cycle workspaces 1-5 on the focused monitor (triggered by back-right paddle M2).
local function rp6_cycle_workspaces_1_to_5()
  local monitor = hl.get_active_monitor()
  local ws = (monitor and monitor.active_workspace) or hl.get_active_workspace()
  local slots = (o.workspaces and o.workspaces.slots) or 10
  local id = ws and ws.id or 0
  local next_slot = 1
  if id >= 1 then
    local slot = ((id - 1) % slots) + 1
    if slot >= 1 and slot < 5 then
      next_slot = slot + 1
    end
  end

  if o.workspaces and o.workspaces.focus then
    o.workspaces.focus(next_slot)()
  else
    hl.dispatch(hl.dsp.focus({ workspace = tostring(next_slot) }))
  end
end

o.rp6_cycle_workspaces_1_to_5 = rp6_cycle_workspaces_1_to_5
if o.bind_expressions then
  o.bind_expressions[rp6_cycle_workspaces_1_to_5] = "o.rp6_cycle_workspaces_1_to_5()"
end
o.bind("SUPER + ALT + W", "Cycle workspaces 1-5", rp6_cycle_workspaces_1_to_5)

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

-- RP6 voice input (top-right Start button via InputPlumber KeyF14) and TTS read-aloud.
-- In Linux XKB's default us keymap, evdev KEY_F14 (184 / <FK14> 192) maps to XF86Launch5.
o.bind_hold(
  "XF86Launch5",
  "Start voice dictation (RP6 Start)",
  "rp6-voice-input start",
  "Stop voice dictation (RP6 Start)",
  "rp6-voice-input stop",
  { ignore_mods = true }
)
o.bind("SUPER + SHIFT + V", "Toggle voice dictation", "rp6-voice-input toggle")
o.bind("SUPER + SHIFT + R", "Read selected text aloud (TTS)", "rp6-tts toggle")
