-- Retroid Pocket 6 autostart overrides for Omarchy.
-- Start Squeekboard AFTER omarchy-fcitx5 owns zwp_input_method_v2 on seat0,
-- otherwise Squeekboard grabs the single IM slot at boot and disables fcitx5.
o.exec_on_start("bash -c 'for _ in $(seq 1 50); do systemctl --user is-active --quiet omarchy-fcitx5.service && break; sleep 0.2; done; sleep 1.0; exec uwsm-app -- squeekboard'")

-- InputPlumber boots on the empty Default profile, so sticks and face buttons
-- stay dead until the desktop map is loaded. This is a shell command, so it
-- uses exec_on_start rather than launch_on_start.
o.exec_on_start("rp6-input-mode desktop")
