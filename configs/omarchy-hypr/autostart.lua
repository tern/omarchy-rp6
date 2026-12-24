-- Retroid Pocket 6 autostart overrides for Omarchy.
-- Start Squeekboard so D-Bus toggle (sm.puri.OSK0) and text-input popups are ready immediately.
o.launch_on_start("squeekboard")

-- InputPlumber boots on the empty Default profile, so sticks and face buttons
-- stay dead until the desktop map is loaded. This is a shell command, so it
-- uses exec_on_start rather than launch_on_start.
o.exec_on_start("rp6-input-mode desktop")
