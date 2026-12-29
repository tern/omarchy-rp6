"""RP6 Agent Doctor — Decky Loader backend entrypoint."""

from __future__ import annotations

import asyncio
import json
import sys
from pathlib import Path
from typing import Any

import decky

_PLUGIN_DIR = Path(__file__).resolve().parent
_PY_MODULES = _PLUGIN_DIR / "py_modules"
if str(_PY_MODULES) not in sys.path:
    sys.path.insert(0, str(_PY_MODULES))

from doctor.agent_runner import detect_agents, run_agent_diagnosis  # noqa: E402
from doctor.fixer import apply_backend_action  # noqa: E402
from doctor.steam_env import (  # noqa: E402
    build_proton_log_options,
    collect_diagnostics,
    get_user_context,
    list_installed_games,
)


class Plugin:
    async def _main(self) -> None:
        self.loop = asyncio.get_event_loop()
        self.ctx = get_user_context(
            decky_user=getattr(decky, "DECKY_USER", None),
            decky_home=getattr(decky, "DECKY_USER_HOME", None),
        )
        self.settings_path = Path(decky.DECKY_PLUGIN_SETTINGS_DIR) / "settings.json"
        self.runtime_dir = Path(decky.DECKY_PLUGIN_RUNTIME_DIR)
        self.last_result_path = self.runtime_dir / "last_result.json"

        self.settings = self._load_settings()
        self.state: dict[str, Any] = {
            "running": False,
            "phase": "idle",
            "status_text": "就緒",
            "selected_app_id": "",
            "last_report": None,
            "last_diagnosis": None,
            "last_action_result": None,
        }
        self._load_last_result()
        decky.logger.info(
            "RP6 Agent Doctor loaded (user=%s steam_dir=%s)",
            self.ctx["user"],
            self.ctx["steam_dir"],
        )

    async def _unload(self) -> None:
        decky.logger.info("RP6 Agent Doctor unloading")

    async def _uninstall(self) -> None:
        decky.logger.info("RP6 Agent Doctor uninstalling")

    def _load_settings(self) -> dict[str, Any]:
        defaults: dict[str, Any] = {
            "selected_agent": "auto",
            "auto_apply_safe": False,
            "launch_option_backups": {},
        }
        try:
            if self.settings_path.is_file():
                loaded = json.loads(self.settings_path.read_text(encoding="utf-8"))
                if isinstance(loaded, dict):
                    defaults.update(loaded)
        except Exception as exc:
            decky.logger.warning("Failed to load settings: %s", exc)
        return defaults

    def _save_settings(self) -> None:
        try:
            self.settings_path.parent.mkdir(parents=True, exist_ok=True)
            self.settings_path.write_text(
                json.dumps(self.settings, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
        except Exception as exc:
            decky.logger.warning("Failed to save settings: %s", exc)

    def _load_last_result(self) -> None:
        try:
            if self.last_result_path.is_file():
                data = json.loads(self.last_result_path.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    self.state["last_report"] = data.get("report")
                    self.state["last_diagnosis"] = data.get("diagnosis")
                    self.state["selected_app_id"] = data.get("app_id", "")
        except Exception as exc:
            decky.logger.warning("Failed to load last result: %s", exc)

    def _save_last_result(self, app_id: str, report: dict[str, Any] | None, diagnosis: dict[str, Any] | None) -> None:
        try:
            self.runtime_dir.mkdir(parents=True, exist_ok=True)
            self.last_result_path.write_text(
                json.dumps({"app_id": app_id, "report": report, "diagnosis": diagnosis}, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
        except Exception as exc:
            decky.logger.warning("Failed to save last result: %s", exc)

    def _compact_report(self, report: dict[str, Any] | None) -> dict[str, Any] | None:
        if not report:
            return None
        return {
            "app_id": report.get("app_id"),
            "name": report.get("name"),
            "captured_at": report.get("captured_at"),
            "launch_options": report.get("launch_options"),
            "compat_tool": report.get("compat_tool"),
            "report_path": report.get("report_path", ""),
            "has_proton_log": bool(report.get("proton_log")),
            "engine_log_count": len(report.get("engine_logs") or []),
            "quick_exit": bool((report.get("recent_process") or {}).get("quick_exit", False)),
            "last_exit_code": (report.get("recent_process") or {}).get("last_exit_code"),
        }

    def _public_state(self) -> dict[str, Any]:
        return {
            "running": self.state["running"],
            "phase": self.state["phase"],
            "status_text": self.state["status_text"],
            "selected_app_id": self.state["selected_app_id"],
            "selected_agent": self.settings.get("selected_agent", "auto"),
            "auto_apply_safe": bool(self.settings.get("auto_apply_safe", False)),
            "agents": detect_agents(self.ctx),
            "games": list_installed_games(self.ctx["steam_dir"]),
            "last_report": self._compact_report(self.state["last_report"]),
            "last_diagnosis": self.state["last_diagnosis"],
            "launch_option_backups": self.settings.get("launch_option_backups", {}),
            "last_action_result": self.state["last_action_result"],
        }

    async def _emit_update(self) -> None:
        try:
            await decky.emit("rp6_doctor_update", self._public_state())
        except Exception as exc:
            decky.logger.warning("Failed to emit update: %s", exc)

    async def get_state(self) -> dict[str, Any]:
        return self._public_state()

    async def refresh_games(self) -> list[dict[str, Any]]:
        return list_installed_games(self.ctx["steam_dir"])

    async def set_settings(self, agent: str = "auto", auto_apply_safe: bool = False) -> dict[str, Any]:
        if agent not in ("auto", "codex", "grok", "agy"):
            agent = "auto"
        self.settings["selected_agent"] = agent
        self.settings["auto_apply_safe"] = bool(auto_apply_safe)
        self._save_settings()
        return self._public_state()

    async def save_launch_option_backup(self, app_id: str, original_options: str, force: bool = False) -> bool:
        backups = self.settings.setdefault("launch_option_backups", {})
        if app_id in backups and not force:
            return False
        backups[app_id] = original_options
        self._save_settings()
        return True

    async def get_launch_option_backup(self, app_id: str) -> str | None:
        backups = self.settings.get("launch_option_backups", {})
        if app_id in backups:
            return str(backups[app_id])
        return None

    async def clear_launch_option_backup(self, app_id: str) -> bool:
        backups = self.settings.get("launch_option_backups", {})
        if app_id in backups:
            del backups[app_id]
            self._save_settings()
            return True
        return False

    async def compute_proton_log_options(self, current_options: str, enable: bool) -> str:
        return build_proton_log_options(
            current_options,
            enable,
            owner_uid=self.ctx["uid"],
            owner_gid=self.ctx["gid"],
        )

    async def _run_pipeline(
        self,
        app_id: str,
        symptom: str,
        agent: str,
        current_launch_options: str,
    ) -> dict[str, Any]:
        self.state["running"] = True
        self.state["selected_app_id"] = app_id
        self.state["phase"] = "collecting"
        self.state["status_text"] = f"正在收集 AppID {app_id} 診斷日誌..."
        self.state["last_action_result"] = None
        await self._emit_update()

        try:
            loop = asyncio.get_running_loop()
            override = current_launch_options if current_launch_options != "" else None
            report = await loop.run_in_executor(
                None,
                collect_diagnostics,
                app_id,
                self.ctx,
                str(self.runtime_dir),
                override,
                symptom,
            )
            self.state["last_report"] = report
            self.state["phase"] = "analyzing"
            chosen_agent = agent or self.settings.get("selected_agent", "auto")
            self.state["status_text"] = f"正在呼叫 Agent（{chosen_agent}）分析根因..."
            await self._emit_update()

            diagnosis = await run_agent_diagnosis(report, chosen_agent, symptom, self.ctx)
            self.state["last_diagnosis"] = diagnosis
            self.state["phase"] = "done" if diagnosis.get("parsed") else "error"
            self.state["status_text"] = diagnosis.get("summary", "診斷完成")
            self._save_last_result(app_id, report, diagnosis)
            return {
                "report": self._compact_report(report),
                "diagnosis": diagnosis,
            }
        except Exception as exc:
            decky.logger.exception("Diagnosis pipeline failed")
            err_diag = {
                "agent": agent,
                "parsed": False,
                "severity": "error",
                "summary": "診斷流程發生例外錯誤",
                "root_cause": str(exc),
                "recommended_launch_options": None,
                "recommended_actions": [],
                "notes": [],
                "raw": str(exc),
            }
            self.state["last_diagnosis"] = err_diag
            self.state["phase"] = "error"
            self.state["status_text"] = str(exc)
            return {"report": None, "diagnosis": err_diag}
        finally:
            self.state["running"] = False
            await self._emit_update()

    async def start_diagnosis(
        self,
        app_id: str,
        symptom: str = "",
        agent: str = "auto",
        current_launch_options: str = "",
    ) -> dict[str, Any]:
        if self.state["running"]:
            return {"started": False, "message": "已有診斷任務進行中。"}
        self.loop.create_task(self._run_pipeline(str(app_id), symptom, agent, current_launch_options))
        return {"started": True, "message": "已開始診斷。"}

    async def run_diagnosis_sync(
        self,
        app_id: str,
        symptom: str = "",
        agent: str = "auto",
        current_launch_options: str = "",
    ) -> dict[str, Any]:
        return await self._run_pipeline(str(app_id), symptom, agent, current_launch_options)

    async def apply_action(self, app_id: str, action: dict[str, Any]) -> dict[str, Any]:
        result = apply_backend_action(action, str(app_id), self.ctx)
        self.state["last_action_result"] = result
        await self._emit_update()
        return result
