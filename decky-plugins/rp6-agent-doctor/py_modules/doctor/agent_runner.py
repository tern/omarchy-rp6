"""Run local AI coding agents (Codex / Grok / Antigravity) to diagnose game failures."""

from __future__ import annotations

import asyncio
import json
import os
import re
import shutil
import tempfile
from pathlib import Path
from typing import Any


def detect_agents(ctx: dict[str, Any]) -> list[dict[str, Any]]:
    """Return available CLI agents and whether credentials appear present."""
    home = Path(ctx["home"])
    path_env = ctx["path"]

    specs = [
        ("codex", "Codex CLI", home / ".codex" / "auth.json"),
        ("grok", "Grok Build", home / ".grok" / "auth.json"),
        ("agy", "Antigravity (agy)", home / ".gemini" / "antigravity-cli" / "auth.json"),
    ]
    out: list[dict[str, Any]] = []
    for name, label, auth_path in specs:
        exe = shutil.which(name, path=path_env)
        has_auth = auth_path.is_file()
        if name == "agy" and not has_auth:
            # agy may also store session tokens inside antigravity-cli dir; mark unknown instead of false.
            has_auth = (home / ".gemini" / "antigravity-cli").is_dir() and False
        out.append({
            "id": name,
            "label": label,
            "installed": exe is not None,
            "path": exe or "",
            "auth_ready": has_auth,
        })
    return out


def _pick_agent(requested: str, agents: list[dict[str, Any]]) -> tuple[dict[str, Any] | None, str]:
    by_id = {a["id"]: a for a in agents}
    if requested and requested != "auto":
        item = by_id.get(requested)
        if item and item["installed"]:
            return item, ""
        return None, f"指定的 Agent `{requested}` 未安裝於 RP6。"

    for pref in ("codex", "grok", "agy"):
        item = by_id.get(pref)
        if item and item["installed"] and item["auth_ready"]:
            return item, ""
    for pref in ("codex", "grok", "agy"):
        item = by_id.get(pref)
        if item and item["installed"]:
            return item, ""
    return None, "RP6 上找不到可用的 AI Agent CLI（codex / grok / agy）。"


def _build_prompt(diag: dict[str, Any], symptom: str) -> str:
    compact = json.dumps(diag, ensure_ascii=False, indent=2)
    if len(compact) > 28_000:
        compact = compact[:28_000] + "\n... (truncated)"

    return (
        "你是 Retroid Pocket 6（RP6，QCS8550 ARM64 Linux / Omarchy / Hyprland / Freedreno FD740 / Turnip / "
        "Steam ARM64 / Proton Experimental ARM64 / FEX）的 Steam 遊戲除錯專家。\n"
        "請根據下方診斷資料，分析遊戲無法啟動或執行異常的根本原因，並提供安全、可執行的修復建議。\n"
        "請嚴格只輸出一段合法的 JSON 物件（不要有多餘前言或結尾文字），所有使用者可見文字請使用台灣繁體中文：\n"
        "{\n"
        '  "summary": "一句話問題總結",\n'
        '  "severity": "error | warning | ok",\n'
        '  "root_cause": "具體根因分析（引用日誌或 LaunchOptions 中的實際證據）",\n'
        '  "recommended_launch_options": "建議的新 Steam LaunchOptions 字串；若要清空錯誤參數請給空字串 \\"\\"；若不需更改請給 null",\n'
        '  "recommended_actions": [\n'
        "    {\n"
        '      "id": "unique_slug",\n'
        '      "title": "簡短按鈕標題",\n'
        '      "description": "此動作的作用",\n'
        '      "type": "set_launch_options | remove_file | clear_shader_cache | shell_command",\n'
        '      "value": "對應參數值（set_launch_options 為完整字串；remove_file 為絕對路徑；clear_shader_cache 為 app_id；shell_command 為單行指令）",\n'
        '      "safe": true\n'
        "    }\n"
        "  ],\n"
        '  "notes": ["補充提醒 1", "補充提醒 2"]\n'
        "}\n\n"
        f"使用者回報症狀：{symptom or '遊戲無法啟動或執行異常'}\n\n"
        "=== 診斷資料 JSON ===\n"
        f"{compact}\n"
    )


def _extract_json_object(raw: str) -> dict[str, Any] | None:
    text = (raw or "").strip()
    if not text:
        return None
    # Strip markdown code fences if present.
    fenced = re.findall(r"```(?:json)?\s*(\{.*?\})\s*```", text, re.DOTALL)
    for block in reversed(fenced):
        try:
            obj = json.loads(block)
            if isinstance(obj, dict) and ("summary" in obj or "root_cause" in obj):
                return obj
        except json.JSONDecodeError:
            continue
    # Direct parse.
    try:
        obj = json.loads(text)
        if isinstance(obj, dict):
            return obj
    except json.JSONDecodeError:
        pass
    # Scan for the last valid JSON object containing summary/root_cause.
    decoder = json.JSONDecoder()
    best: dict[str, Any] | None = None
    for i, ch in enumerate(text):
        if ch != "{":
            continue
        try:
            obj, _end = decoder.raw_decode(text, i)
            if isinstance(obj, dict) and ("summary" in obj or "root_cause" in obj):
                best = obj
        except json.JSONDecodeError:
            continue
    return best


def _normalize_diagnosis(parsed: dict[str, Any] | None, raw_text: str, agent_id: str) -> dict[str, Any]:
    if not parsed:
        return {
            "agent": agent_id,
            "parsed": False,
            "severity": "warning",
            "summary": "Agent 已回覆，但輸出格式非標準 JSON",
            "root_cause": raw_text.strip()[:2000] or "(無輸出)",
            "recommended_launch_options": None,
            "recommended_actions": [],
            "notes": ["請參考上方原始回覆手動檢查。"],
            "raw": raw_text.strip()[:4000],
        }

    sev = str(parsed.get("severity", "warning")).lower()
    if sev not in ("error", "warning", "ok"):
        sev = "warning"

    rec_opts = parsed.get("recommended_launch_options", None)
    if rec_opts is not None:
        rec_opts = str(rec_opts)

    actions_raw = parsed.get("recommended_actions") or []
    actions: list[dict[str, Any]] = []
    if isinstance(actions_raw, list):
        for idx, item in enumerate(actions_raw[:6]):
            if not isinstance(item, dict):
                continue
            atype = str(item.get("type", "")).strip()
            if atype not in ("set_launch_options", "remove_file", "clear_shader_cache", "shell_command"):
                continue
            actions.append({
                "id": str(item.get("id") or f"action_{idx}"),
                "title": str(item.get("title") or atype)[:60],
                "description": str(item.get("description") or "")[:240],
                "type": atype,
                "value": str(item.get("value") if item.get("value") is not None else ""),
                "safe": bool(item.get("safe", False)),
            })

    notes_raw = parsed.get("notes") or []
    notes = [str(n)[:300] for n in notes_raw[:6]] if isinstance(notes_raw, list) else []

    return {
        "agent": agent_id,
        "parsed": True,
        "severity": sev,
        "summary": str(parsed.get("summary") or "已完成診斷")[:240],
        "root_cause": str(parsed.get("root_cause") or "")[:2000],
        "recommended_launch_options": rec_opts,
        "recommended_actions": actions,
        "notes": notes,
        "raw": raw_text.strip()[:4000],
    }


async def run_agent_diagnosis(
    diag: dict[str, Any],
    agent_name: str,
    symptom: str,
    ctx: dict[str, Any],
    timeout_sec: int = 120,
) -> dict[str, Any]:
    """Execute the selected CLI agent non-interactively and return normalized diagnosis."""
    agents = detect_agents(ctx)
    chosen, err = _pick_agent(agent_name, agents)
    if not chosen:
        return {
            "agent": agent_name,
            "parsed": False,
            "severity": "error",
            "summary": "沒有可用的 Agent CLI",
            "root_cause": err,
            "recommended_launch_options": None,
            "recommended_actions": [],
            "notes": [],
            "raw": err,
        }

    agent_id = chosen["id"]
    exe = chosen["path"]
    prompt = _build_prompt(diag, symptom)

    env = os.environ.copy()
    env["HOME"] = ctx["home"]
    env["USER"] = ctx["user"]
    env["LOGNAME"] = ctx["user"]
    env["PATH"] = ctx["path"]
    env["XDG_RUNTIME_DIR"] = ctx["runtime_dir"]
    env["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={ctx['runtime_dir']}/bus"

    tmp_out: Path | None = None
    if agent_id == "codex":
        fd, tmp_path = tempfile.mkstemp(prefix="rp6_doctor_codex_", suffix=".txt")
        os.close(fd)
        os.chmod(tmp_path, 0o666)
        tmp_out = Path(tmp_path)
        cmd = [exe, "exec", "--skip-git-repo-check", "-o", str(tmp_out), prompt]
    elif agent_id == "grok":
        cmd = [exe, "agent", prompt]
    else:
        cmd = [exe, "-p", prompt, "--output-format", "text", "--mode", "plan", "--disable-slash-commands"]

    if os.geteuid() == 0:
        cmd = [
            "runuser",
            "-u",
            ctx["user"],
            "--",
            "env",
            f"HOME={ctx['home']}",
            f"PATH={ctx['path']}",
            f"XDG_RUNTIME_DIR={ctx['runtime_dir']}",
            f"DBUS_SESSION_BUS_ADDRESS=unix:path={ctx['runtime_dir']}/bus",
            *cmd,
        ]

    try:
        proc = await asyncio.create_subprocess_exec(
            *cmd,
            stdin=asyncio.subprocess.DEVNULL,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            env=env,
            cwd=ctx["home"],
        )
        stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=timeout_sec)
        stdout = stdout_b.decode("utf-8", errors="replace")
        stderr = stderr_b.decode("utf-8", errors="replace")

        raw = stdout
        if tmp_out and tmp_out.is_file():
            file_txt = tmp_out.read_text(encoding="utf-8", errors="replace").strip()
            if file_txt:
                raw = file_txt

        if proc.returncode != 0 and not raw.strip():
            return {
                "agent": agent_id,
                "parsed": False,
                "severity": "error",
                "summary": f"Agent `{agent_id}` 執行失敗（exit {proc.returncode}）",
                "root_cause": (stderr or stdout).strip()[:1500] or "未提供錯誤輸出",
                "recommended_launch_options": None,
                "recommended_actions": [],
                "notes": ["若為未登入錯誤，請先在 RP6 終端機登入該 Agent CLI，或切換至另一個已登入的 Agent。"],
                "raw": (stderr + "\n" + stdout).strip()[:3000],
            }

        parsed = _extract_json_object(raw)
        return _normalize_diagnosis(parsed, raw or stderr, agent_id)
    except asyncio.TimeoutError:
        try:
            proc.kill()  # type: ignore[possibly-undefined]
        except Exception:
            pass
        return {
            "agent": agent_id,
            "parsed": False,
            "severity": "error",
            "summary": f"Agent `{agent_id}` 診斷逾時（>{timeout_sec}s）",
            "root_cause": "CLI 執行超過時間限制。",
            "recommended_launch_options": None,
            "recommended_actions": [],
            "notes": ["可稍後重試，或改選速度較快的 Agent。"],
            "raw": "",
        }
    except Exception as exc:
        return {
            "agent": agent_id,
            "parsed": False,
            "severity": "error",
            "summary": f"無法啟動 Agent `{agent_id}`",
            "root_cause": str(exc),
            "recommended_launch_options": None,
            "recommended_actions": [],
            "notes": [],
            "raw": str(exc),
        }
    finally:
        if tmp_out and tmp_out.exists():
            try:
                tmp_out.unlink()
            except OSError:
                pass
