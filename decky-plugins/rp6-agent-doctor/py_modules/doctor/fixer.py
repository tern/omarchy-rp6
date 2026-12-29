"""Safe backend repair action executor for RP6 Agent Doctor (stdlib only)."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
from pathlib import Path
from typing import Any

DANGEROUS_CMD_RE = re.compile(
    r"(rm\s+-rf\s+/(?:\s|$)|/dev/sd|/dev/mmc|/dev/nvme|abl_a|abl_b|mkfs|dd\s+if=|"
    r":\(\)\s*\{|shutdown|reboot|poweroff|chmod\s+-R\s+777\s+/|/boot/|/etc/passwd|/etc/shadow)",
    re.IGNORECASE,
)

FORBIDDEN_REMOVE_PREFIXES = (
    "/boot",
    "/etc",
    "/usr",
    "/var",
    "/lib",
    "/bin",
    "/sbin",
    "/dev",
    "/proc",
    "/sys",
)


def apply_backend_action(action: dict[str, Any], app_id: str, ctx: dict[str, Any]) -> dict[str, Any]:
    """Execute a validated repair action recommended by the agent."""
    atype = str(action.get("type", "")).strip()
    value = str(action.get("value", "")).strip()
    home = Path(ctx["home"]).resolve()
    steam_dir = Path(ctx["steam_dir"]).resolve()

    if atype == "set_launch_options":
        return {
            "ok": True,
            "handled_by_frontend": True,
            "message": "啟動選項需由前端透過 SteamClient.Apps.SetAppLaunchOptions 套用。",
        }

    if atype == "clear_shader_cache":
        target_app = value if value.isdigit() else app_id
        if not target_app.isdigit():
            return {"ok": False, "message": f"無效的 AppID：{target_app}"}
        cache_dir = steam_dir / "steamapps" / "shadercache" / target_app
        if not cache_dir.exists():
            return {"ok": True, "message": f"找不到 {target_app} 的 shader cache（已清空）。"}
        try:
            shutil.rmtree(cache_dir)
            return {"ok": True, "message": f"已清除 {cache_dir}。"}
        except OSError as exc:
            return {"ok": False, "message": f"清除失敗：{exc}"}

    if atype == "remove_file":
        if not value:
            return {"ok": False, "message": "未提供要移除的檔案路徑。"}
        target = Path(value).expanduser().resolve()
        if any(str(target).startswith(p) for p in FORBIDDEN_REMOVE_PREFIXES):
            return {"ok": False, "message": f"安全性攔截：禁止移除系統路徑 {target}"}
        if home not in target.parents and not str(target).startswith("/tmp/rp6-agent-doctor"):
            return {"ok": False, "message": f"安全性攔截：僅允許移除使用者家目錄或 /tmp/rp6-agent-doctor 內的檔案（{target}）。"}
        if not target.exists():
            return {"ok": True, "message": f"檔案不存在：{target}"}
        try:
            if target.is_dir():
                shutil.rmtree(target)
            else:
                target.unlink()
            return {"ok": True, "message": f"已移除 {target}。"}
        except OSError as exc:
            return {"ok": False, "message": f"移除失敗：{exc}"}

    if atype == "shell_command":
        if not value:
            return {"ok": False, "message": "未提供指令內容。"}
        if DANGEROUS_CMD_RE.search(value):
            return {"ok": False, "message": f"安全性攔截：拒絕執行高風險指令 `{value}`"}
        env = os.environ.copy()
        env["HOME"] = ctx["home"]
        env["PATH"] = ctx["path"]
        env["XDG_RUNTIME_DIR"] = ctx["runtime_dir"]
        cmd = ["bash", "-lc", value]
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
                *cmd,
            ]
        try:
            res = subprocess.run(cmd, capture_output=True, text=True, timeout=30, env=env, cwd=str(home))
            return {
                "ok": res.returncode == 0,
                "returncode": res.returncode,
                "stdout": res.stdout.strip()[:1500],
                "stderr": res.stderr.strip()[:1500],
                "message": "指令執行成功。" if res.returncode == 0 else f"指令失敗（exit {res.returncode}）。",
            }
        except (OSError, subprocess.SubprocessError) as exc:
            return {"ok": False, "message": f"執行錯誤：{exc}"}

    return {"ok": False, "message": f"不支援的修復動作類型：{atype}"}
