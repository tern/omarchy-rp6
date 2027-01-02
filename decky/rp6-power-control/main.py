"""RP6 Power Control — Decky Loader backend entrypoint."""
from __future__ import annotations

import sys
from pathlib import Path
from typing import Any

import decky

_PLUGIN_DIR = Path(__file__).resolve().parent
_PY_MODULES = _PLUGIN_DIR / "py_modules"
if str(_PY_MODULES) not in sys.path:
    sys.path.insert(0, str(_PY_MODULES))

from rp6_power.control import load_controller, load_rgb_controller  # noqa: E402


class Plugin:
    def __init__(self) -> None:
        self.ctrl: Any = None
        self.rgb_ctrl: Any = None
        self.active_app_id = ""
        self.active_app_name = ""

    def _get_ctrl(self) -> Any:
        if self.ctrl is None:
            self.ctrl = load_controller()
        return self.ctrl

    def _get_rgb_ctrl(self) -> Any | None:
        if self.rgb_ctrl is None:
            self.rgb_ctrl = load_rgb_controller()
        return self.rgb_ctrl

    def _build_rgb_state(self) -> dict[str, Any]:
        rgb = self._get_rgb_ctrl()
        if rgb is None:
            return {
                "enabled": False,
                "preset": "cyan",
                "color": "#00d4ff",
                "brightness": 40,
                "available": False,
                "presets": [],
            }
        status = rgb.get_status()
        return {
            "enabled": bool(status["enabled"]),
            "preset": str(status["preset"]),
            "color": str(status["color"]),
            "brightness": int(status["brightness"]),
            "available": bool(status["available"]),
            "presets": list(status["presets"]),
        }

    def _build_state(self, running_app_id: str = "", running_app_name: str = "") -> dict[str, Any]:
        ctrl = self._get_ctrl()
        state = ctrl.load_state()
        app_id = str(running_app_id or self.active_app_id or "").strip()
        app_name = str(running_app_name or self.active_app_name or "").strip()
        pg = state["per_game"]
        entry = pg.get(app_id) if app_id else None
        per_game_enabled = entry is not None

        if per_game_enabled and entry is not None:
            scope = "game"
            active_profile = entry["profile"]
            active_fan = entry["fan_override"]
            active_name = app_name or entry.get("name", "")
        else:
            scope = "global"
            active_profile = state["profile"]
            active_fan = state["fan_override"]
            active_name = ""

        return {
            "global": {
                "profile": state["profile"],
                "fan_override": state["fan_override"],
                "effective_fan": ctrl.effective_fan_mode(state["profile"], state["fan_override"]),
            },
            "per_game_enabled": per_game_enabled,
            "per_game_entry": entry,
            "active": {
                "scope": scope,
                "app_id": app_id if scope == "game" else "",
                "app_name": active_name,
                "profile": active_profile,
                "fan_override": active_fan,
                "effective_fan": ctrl.effective_fan_mode(active_profile, active_fan),
            },
            "running_app": {
                "app_id": app_id,
                "app_name": app_name or (entry.get("name", "") if entry else ""),
            },
            "profiles": ctrl.list_profiles_meta(),
            "telemetry": ctrl.read_telemetry(),
            "rgb": self._build_rgb_state(),
        }

    def _apply_for_app(self, app_id: str, app_name: str = "") -> dict[str, Any]:
        ctrl = self._get_ctrl()
        state = ctrl.load_state()
        entry = state["per_game"].get(app_id) if app_id else None
        if entry is not None:
            if app_name and entry.get("name") != app_name:
                entry["name"] = app_name
                ctrl.save_state(state)
            return ctrl.apply_profile(entry["profile"], entry["fan_override"])
        return ctrl.apply_profile(state["profile"], state["fan_override"])

    async def _main(self) -> None:
        try:
            res = self._apply_for_app("")
            decky.logger.info(
                "RP6 Power Control started: profile=%s fan=%s (effective=%s) errors=%s",
                res["profile"],
                res["fan_override"],
                res["effective_fan"],
                res["errors"],
            )
        except Exception as exc:
            decky.logger.exception("RP6 Power Control startup error: %s", exc)

    async def _unload(self) -> None:
        decky.logger.info("RP6 Power Control unloaded")

    async def get_state(self, running_app_id: str = "", running_app_name: str = "") -> dict[str, Any]:
        return self._build_state(running_app_id, running_app_name)

    async def set_profile(
        self,
        profile: str,
        scope: str = "global",
        app_id: str = "",
        app_name: str = "",
    ) -> dict[str, Any]:
        ctrl = self._get_ctrl()
        if profile not in ctrl.PROFILES:
            raise ValueError(f"Unknown profile: {profile}")
        state = ctrl.load_state()
        aid = str(app_id or self.active_app_id or "").strip()
        aname = str(app_name or self.active_app_name or "").strip()

        if scope == "game" and aid:
            entry = state["per_game"].get(aid)
            if entry is None:
                entry = {
                    "name": aname,
                    "profile": profile,
                    "fan_override": state["fan_override"],
                }
                state["per_game"][aid] = entry
            else:
                entry["profile"] = profile
                if aname:
                    entry["name"] = aname
            ctrl.save_state(state)
            if aid == self.active_app_id or not self.active_app_id:
                ctrl.apply_profile(entry["profile"], entry["fan_override"])
        else:
            state["profile"] = profile
            ctrl.save_state(state)
            if not (self.active_app_id and self.active_app_id in state["per_game"]):
                ctrl.apply_profile(state["profile"], state["fan_override"])

        return self._build_state(aid, aname)

    async def set_fan_override(
        self,
        fan_override: str,
        scope: str = "global",
        app_id: str = "",
        app_name: str = "",
    ) -> dict[str, Any]:
        ctrl = self._get_ctrl()
        if fan_override not in ctrl.FAN_OVERRIDES:
            raise ValueError(f"Unknown fan override: {fan_override}")
        state = ctrl.load_state()
        aid = str(app_id or self.active_app_id or "").strip()
        aname = str(app_name or self.active_app_name or "").strip()

        if scope == "game" and aid:
            entry = state["per_game"].get(aid)
            if entry is None:
                entry = {
                    "name": aname,
                    "profile": state["profile"],
                    "fan_override": fan_override,
                }
                state["per_game"][aid] = entry
            else:
                entry["fan_override"] = fan_override
                if aname:
                    entry["name"] = aname
            ctrl.save_state(state)
            if aid == self.active_app_id or not self.active_app_id:
                ctrl.apply_profile(entry["profile"], entry["fan_override"])
        else:
            state["fan_override"] = fan_override
            ctrl.save_state(state)
            if not (self.active_app_id and self.active_app_id in state["per_game"]):
                ctrl.apply_profile(state["profile"], state["fan_override"])

        return self._build_state(aid, aname)

    async def set_per_game_enabled(
        self,
        app_id: str,
        app_name: str = "",
        enabled: bool = False,
    ) -> dict[str, Any]:
        ctrl = self._get_ctrl()
        aid = str(app_id or "").strip()
        aname = str(app_name or "").strip()
        if not aid:
            return self._build_state()

        state = ctrl.load_state()
        if enabled:
            if aid not in state["per_game"]:
                state["per_game"][aid] = {
                    "name": aname,
                    "profile": state["profile"],
                    "fan_override": state["fan_override"],
                }
                ctrl.save_state(state)
            entry = state["per_game"][aid]
            ctrl.apply_profile(entry["profile"], entry["fan_override"])
        else:
            if aid in state["per_game"]:
                del state["per_game"][aid]
                ctrl.save_state(state)
            ctrl.apply_profile(state["profile"], state["fan_override"])

        self.active_app_id = aid
        self.active_app_name = aname
        return self._build_state(aid, aname)

    async def on_running_app_changed(
        self,
        app_id: str = "",
        app_name: str = "",
    ) -> dict[str, Any]:
        ctrl = self._get_ctrl()
        new_id = str(app_id or "").strip()
        new_name = str(app_name or "").strip()
        prev_id = self.active_app_id
        self.active_app_id = new_id
        self.active_app_name = new_name

        state = ctrl.load_state()
        prev_had_pg = bool(prev_id and prev_id in state["per_game"])
        new_entry = state["per_game"].get(new_id) if new_id else None

        res = self._apply_for_app(new_id, new_name)
        switched = False
        toast_msg = ""
        if new_entry is not None:
            switched = True
            label = ctrl.PROFILES[new_entry["profile"]]["label"]
            title = new_name or new_entry.get("name") or f"App {new_id}"
            toast_msg = f"已套用 {title} 獨立檔位：{label}"
        elif prev_had_pg:
            switched = True
            label = ctrl.PROFILES[state["profile"]]["label"]
            toast_msg = f"已還原全域檔位：{label}"

        payload = self._build_state(new_id, new_name)
        payload["switched"] = switched
        payload["toast_msg"] = toast_msg
        payload["apply_errors"] = res.get("errors", [])
        return payload

    async def set_rgb(
        self,
        enabled: bool,
        preset: str = "",
        brightness: int = -1,
    ) -> dict[str, Any]:
        rgb = self._get_rgb_ctrl()
        if rgb is None:
            raise RuntimeError("rp6-rgb CLI is not installed")
        state = rgb.load_state()
        next_enabled = bool(enabled)
        next_preset = state["preset"]
        next_color = state["color"]
        if preset:
            token = str(preset).strip().lower()
            if token in rgb.PRESETS:
                next_preset = token
                next_color = rgb.PRESETS[token]["color"]
            else:
                norm = rgb._normalize_hex(token)
                if norm is None:
                    raise ValueError(f"Unknown RGB preset: {preset}")
                next_preset = "custom"
                next_color = norm
        if brightness >= 0:
            next_brightness = rgb._clamp_brightness(brightness, state["brightness"])
        else:
            next_brightness = state["brightness"]
        if next_enabled and next_brightness == 0:
            if brightness < 0:
                next_brightness = 40
            else:
                next_enabled = False

        res = rgb.apply_rgb(next_enabled, next_color, next_brightness)
        if res.get("errors"):
            decky.logger.warning("rp6-rgb apply warnings: %s", res["errors"])
        state["enabled"] = next_enabled
        state["preset"] = next_preset
        state["color"] = next_color
        state["brightness"] = next_brightness
        rgb.save_state(state)
        return self._build_state(self.active_app_id, self.active_app_name)
