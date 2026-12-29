"""Steam / Proton / RP6 diagnostic collection helpers (stdlib only)."""

from __future__ import annotations

import datetime as dt
import json
import os
import pwd
import re
import shlex
import shutil
import subprocess
from pathlib import Path
from typing import Any

TOOL_APP_NAME_PATTERNS = (
    "Steam Linux Runtime",
    "Proton ",
    "Steamworks Common Redistributables",
)

PROTON_LOG_KEYS = ("PROTON_LOG", "PROTON_LOG_DIR")
DEFAULT_PROTON_LOG_DIR = "/tmp/rp6-agent-doctor"

PROTON_ERROR_RE = re.compile(
    r"(err:|fatal|crash|exception|unhandled|segfault|abort|0xc0000|status_|"
    r"failed|missing|not found|cannot |unable to|nonexistent|vulkan|opengl|"
    r"gl_|wgl|egl|mesa|freedreno|turnip|dxvk|vkd3d|d3d|steamapi|godotsteam|"
    r"qx_native|script error|displayserver|error:)",
    re.IGNORECASE,
)

JOURNAL_FILTER_RE = re.compile(
    r"(pressure-vessel|proton|wine|fex|msm|adreno|gpu|segfault|oom|steam|plugin_loader|coredump)",
    re.IGNORECASE,
)


def get_user_context(decky_user: str | None = None, decky_home: str | None = None) -> dict[str, Any]:
    """Resolve the target desktop user, home, UID, Steam dir, and enriched PATH."""
    user = decky_user or os.environ.get("DECKY_USER") or os.environ.get("SUDO_USER") or ""
    if not user:
        try:
            user = pwd.getpwuid(os.getuid()).pw_name
        except KeyError:
            user = "tern"

    home = decky_home or os.environ.get("DECKY_USER_HOME") or ""
    uid = os.getuid()
    gid = os.getgid()
    try:
        pw = pwd.getpwnam(user)
        if not home:
            home = pw.pw_dir
        uid = pw.pw_uid
        gid = pw.pw_gid
    except KeyError:
        if not home:
            home = str(Path.home())

    extra_paths = [
        "/usr/share/omarchy/bin",
        f"{home}/.local/state/omarchy/agent-accounts/bin",
        f"{home}/.local/share/mise/shims",
        f"{home}/.local/bin",
        "/usr/local/sbin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
    ]
    current_path = os.environ.get("PATH", "")
    merged = []
    for p in extra_paths + current_path.split(":"):
        if p and p not in merged:
            merged.append(p)

    steam_dir = Path(home) / ".local" / "share" / "Steam"
    if not steam_dir.exists():
        alt = Path(home) / ".steam" / "steam"
        if alt.exists():
            steam_dir = alt.resolve()

    return {
        "user": user,
        "home": home,
        "uid": uid,
        "gid": gid,
        "runtime_dir": f"/run/user/{uid}",
        "steam_dir": str(steam_dir),
        "path": ":".join(merged),
    }


def _read_text_safe(path: Path, max_bytes: int = 512_000) -> str:
    try:
        size = path.stat().st_size
        with path.open("rb") as f:
            if size > max_bytes:
                f.seek(size - max_bytes)
            return f.read().decode("utf-8", errors="replace")
    except OSError:
        return ""


def _read_head_and_tail(path: Path, head_lines: int = 25, tail_lines: int = 50, max_error_lines: int = 80) -> dict[str, Any]:
    """Read a bounded excerpt of a potentially huge log file."""
    if not path.is_file():
        return {}
    stat = path.stat()
    head: list[str] = []
    errors: list[str] = []
    tail_buf: list[str] = []
    total_lines = 0
    seen_errors: set[str] = set()

    try:
        with path.open("r", encoding="utf-8", errors="replace") as f:
            for line in f:
                total_lines += 1
                stripped = line.rstrip("\r\n")
                if len(head) < head_lines:
                    head.append(stripped[:400])
                tail_buf.append(stripped[:400])
                if len(tail_buf) > tail_lines:
                    tail_buf.pop(0)
                if len(errors) < max_error_lines and PROTON_ERROR_RE.search(stripped):
                    # Avoid flooding with repetitive unaligned atomic lines.
                    if "Handled unaligned atomic" in stripped or "Code: 80000002" in stripped:
                        continue
                    key = re.sub(r"^\d+\.\d+:[0-9a-f]+:[0-9a-f]+:", "", stripped)[:180]
                    if key not in seen_errors:
                        seen_errors.add(key)
                        errors.append(stripped[:400])
    except OSError as exc:
        return {"path": str(path), "error": str(exc)}

    return {
        "path": str(path),
        "size_bytes": stat.st_size,
        "mtime": dt.datetime.fromtimestamp(stat.st_mtime).isoformat(timespec="seconds"),
        "total_lines": total_lines,
        "head": head,
        "errors": errors,
        "tail": tail_buf,
    }


def _parse_acf(path: Path) -> dict[str, str]:
    text = _read_text_safe(path, max_bytes=128_000)
    data: dict[str, str] = {}
    for key in ("appid", "name", "installdir", "buildid", "LastPlayed", "StateFlags", "SizeOnDisk"):
        m = re.search(rf'"{key}"\s+"([^"]*)"', text)
        if m:
            data[key] = m.group(1)
    m_lang = re.search(r'"UserConfig"\s*\{[^}]*"language"\s+"([^"]*)"', text, re.DOTALL)
    if m_lang:
        data["language"] = m_lang.group(1)
    return data


def _extract_vdf_block(text: str, key: str, start: int = 0) -> tuple[str, int, int] | None:
    """Return (inner_body, body_start, body_end) for the first matching VDF key block."""
    pattern = re.compile(rf'"{re.escape(key)}"\s*\{{')
    m = pattern.search(text, start)
    if not m:
        return None
    depth = 1
    i = m.end()
    in_quotes = False
    escaped = False
    n = len(text)
    while i < n and depth > 0:
        ch = text[i]
        if in_quotes:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_quotes = False
        else:
            if ch == '"':
                in_quotes = True
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return text[m.end():i], m.end(), i
        i += 1
    return None


def _get_vdf_string(block: str, key: str) -> str:
    m = re.search(rf'"{re.escape(key)}"\s+"((?:\\.|[^"\\])*)"', block)
    if not m:
        return ""
    return m.group(1).replace('\\"', '"').replace("\\\\", "\\")


def get_launch_options_map(steam_dir: Path) -> dict[str, str]:
    """Extract per-app LaunchOptions from userdata/*/config/localconfig.vdf."""
    result: dict[str, str] = {}
    userdata = steam_dir / "userdata"
    if not userdata.is_dir():
        return result
    for cfg in sorted(userdata.glob("*/config/localconfig.vdf")):
        text = _read_text_safe(cfg, max_bytes=2_000_000)
        if not text:
            continue
        # Walk inside Software -> Valve -> Steam -> apps if present.
        scope = text
        for section in ("Software", "Valve", "Steam", "apps"):
            blk = _extract_vdf_block(scope, section)
            if not blk:
                scope = ""
                break
            scope = blk[0]
        if not scope:
            continue
        for m in re.finditer(r'"(\d+)"\s*\{', scope):
            appid = m.group(1)
            blk = _extract_vdf_block(scope, appid, m.start())
            if not blk:
                continue
            opts = _get_vdf_string(blk[0], "LaunchOptions")
            if opts:
                result[appid] = opts
    return result


def get_compat_tool_map(steam_dir: Path) -> dict[str, str]:
    """Extract CompatToolMapping entries from config/config.vdf."""
    mapping: dict[str, str] = {}
    cfg = steam_dir / "config" / "config.vdf"
    text = _read_text_safe(cfg, max_bytes=2_000_000)
    if not text:
        return mapping
    blk = _extract_vdf_block(text, "CompatToolMapping")
    if not blk:
        return mapping
    body = blk[0]
    for m in re.finditer(r'"(\d+)"\s*\{', body):
        appid = m.group(1)
        inner = _extract_vdf_block(body, appid, m.start())
        if not inner:
            continue
        name = _get_vdf_string(inner[0], "name")
        if name:
            mapping[appid] = name
    return mapping


def parse_gameprocess_log(steam_dir: Path) -> dict[str, dict[str, Any]]:
    """Parse gameprocess_log.txt for each app's most recent launch and exit info."""
    log_path = steam_dir / "logs" / "gameprocess_log.txt"
    text = _read_text_safe(log_path, max_bytes=512_000)
    if not text:
        return {}

    add_re = re.compile(r"^\[([^\]]+)\]\s+AppID\s+(\d+)\s+adding PID\s+(\d+)\s+as a tracked process")
    exit_re = re.compile(r"^\[([^\]]+)\]\s+AppID\s+(\d+)\s+no longer tracking PID\s+(\d+),\s+exit code\s+(-?\d+)")

    stats: dict[str, dict[str, Any]] = {}
    for line in text.splitlines():
        line = line.strip()
        m_add = add_re.match(line)
        if m_add:
            ts, appid, pid = m_add.groups()
            entry = stats.setdefault(appid, {})
            if entry.get("active_pid") is None:
                entry["last_start"] = ts
            entry["active_pid"] = pid
            entry["last_event"] = ts
            continue
        m_exit = exit_re.match(line)
        if m_exit:
            ts, appid, _pid, rc = m_exit.groups()
            entry = stats.setdefault(appid, {})
            entry["last_exit"] = ts
            entry["last_exit_code"] = int(rc)
            entry["last_event"] = ts
            entry["active_pid"] = None
            start_ts = entry.get("last_start")
            if start_ts:
                try:
                    t0 = dt.datetime.strptime(start_ts, "%Y-%m-%d %H:%M:%S")
                    t1 = dt.datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
                    dur = (t1 - t0).total_seconds()
                    entry["last_duration_sec"] = max(0, int(dur))
                    entry["quick_exit"] = 0 <= dur <= 20
                except ValueError:
                    pass
    return stats


def _is_tool_app(name: str) -> bool:
    return any(pat in name for pat in TOOL_APP_NAME_PATTERNS)


def list_installed_games(steam_dir_str: str) -> list[dict[str, Any]]:
    """Return installed Steam apps sorted with real games and recently played first."""
    steam_dir = Path(steam_dir_str)
    steamapps = steam_dir / "steamapps"
    if not steamapps.is_dir():
        return []

    launch_opts = get_launch_options_map(steam_dir)
    compat_map = get_compat_tool_map(steam_dir)
    proc_stats = parse_gameprocess_log(steam_dir)
    default_compat = compat_map.get("0", "")

    games: list[dict[str, Any]] = []
    for acf in sorted(steamapps.glob("appmanifest_*.acf")):
        info = _parse_acf(acf)
        appid = info.get("appid", "")
        name = info.get("name", appid)
        if not appid:
            continue
        is_tool = _is_tool_app(name)
        ps = proc_stats.get(appid, {})
        proton_log_path = _find_latest_proton_log(appid, steam_dir.parent.parent.parent)
        games.append({
            "app_id": appid,
            "name": name,
            "install_dir": info.get("installdir", ""),
            "build_id": info.get("buildid", ""),
            "language": info.get("language", ""),
            "last_played": int(info.get("LastPlayed", "0") or 0),
            "is_tool": is_tool,
            "compat_tool": compat_map.get(appid, default_compat),
            "launch_options": launch_opts.get(appid, ""),
            "last_start": ps.get("last_start", ""),
            "last_exit": ps.get("last_exit", ""),
            "last_exit_code": ps.get("last_exit_code"),
            "last_duration_sec": ps.get("last_duration_sec"),
            "quick_exit": bool(ps.get("quick_exit", False)),
            "has_proton_log": proton_log_path is not None,
        })

    games.sort(key=lambda g: (g["is_tool"], -(1 if g["last_start"] else 0), -g["last_played"], g["name"]))
    return games


def _find_latest_proton_log(app_id: str, home_dir: Path | None = None) -> Path | None:
    candidates = [
        Path(DEFAULT_PROTON_LOG_DIR) / f"steam-{app_id}.log",
    ]
    if home_dir is not None:
        candidates.append(home_dir / f"steam-{app_id}.log")
    existing = [p for p in candidates if p.is_file()]
    if not existing:
        return None
    existing.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return existing[0]


def build_proton_log_options(
    current_options: str,
    enable: bool,
    log_dir: str = DEFAULT_PROTON_LOG_DIR,
    owner_uid: int | None = None,
    owner_gid: int | None = None,
) -> str:
    """Idempotently inject or strip PROTON_LOG=1 PROTON_LOG_DIR=<log_dir> while preserving other options."""
    if enable:
        log_path = Path(log_dir)
        try:
            log_path.mkdir(parents=True, exist_ok=True)
            if os.geteuid() == 0 and owner_uid is not None and owner_gid is not None:
                os.chown(log_path, owner_uid, owner_gid)
        except OSError:
            pass

    raw = (current_options or "").strip()
    if not raw:
        if enable:
            return f"PROTON_LOG=1 PROTON_LOG_DIR={log_dir} %command%"
        return ""

    # Tokenize respecting quotes.
    try:
        tokens = shlex.split(raw, posix=True)
    except ValueError:
        tokens = raw.split()

    kept: list[str] = []
    for tok in tokens:
        if any(tok.startswith(f"{k}=") for k in PROTON_LOG_KEYS):
            continue
        kept.append(tok)

    if enable:
        env_tokens = [f"PROTON_LOG=1", f"PROTON_LOG_DIR={log_dir}"]
        if "%command%" in kept:
            idx = kept.index("%command%")
            new_tokens = kept[:idx] + env_tokens + kept[idx:]
        else:
            new_tokens = env_tokens + ["%command%"] + kept
    else:
        # If only %command% remains after stripping, clear LaunchOptions completely.
        non_cmd = [t for t in kept if t != "%command%"]
        if not non_cmd:
            return ""
        new_tokens = kept

    return " ".join(shlex.quote(t) if (" " in t and t != "%command%") else t for t in new_tokens)


def _grep_app_lines(path: Path, app_id: str, max_lines: int = 40) -> list[str]:
    text = _read_text_safe(path, max_bytes=512_000)
    if not text:
        return []
    matches = [ln.strip()[:350] for ln in text.splitlines() if app_id in ln]
    return matches[-max_lines:]


def _inspect_game_files(game_dir: Path) -> dict[str, Any]:
    if not game_dir.is_dir():
        return {"exists": False, "path": str(game_dir)}

    entries: list[dict[str, Any]] = []
    engine = "unknown"
    binaries: list[dict[str, str]] = []
    file_bin = shutil.which("file")

    for child in sorted(game_dir.iterdir(), key=lambda p: p.name.lower())[:50]:
        try:
            st = child.stat()
            entries.append({"name": child.name, "size": st.st_size, "is_dir": child.is_dir()})
        except OSError:
            continue
        low = child.name.lower()
        if low.endswith(".pck") or "godot" in low:
            engine = "godot"
        elif low == "unityplayer.dll" or low.endswith("_data"):
            engine = "unity"
        elif "unreal" in low:
            engine = "unreal"

        if file_bin and child.is_file() and low.endswith((".exe", ".dll", ".x86_64", ".sh")):
            if len(binaries) < 8:
                try:
                    out = subprocess.run(
                        [file_bin, "-b", str(child)],
                        capture_output=True,
                        text=True,
                        timeout=3,
                    )
                    binaries.append({"name": child.name, "type": out.stdout.strip()[:160]})
                except (OSError, subprocess.SubprocessError):
                    pass

    return {
        "exists": True,
        "path": str(game_dir),
        "engine_guess": engine,
        "top_entries": entries,
        "binaries": binaries,
    }


def _collect_engine_logs(compat_dir: Path) -> list[dict[str, Any]]:
    appdata = compat_dir / "pfx" / "drive_c" / "users" / "steamuser" / "AppData"
    if not appdata.is_dir():
        return []

    found: list[Path] = []
    patterns = ("*.log", "session_sentinel*.json", "shader_warmup*.json", "display_override.cfg", "settings.cfg")
    for pat in patterns:
        for p in appdata.rglob(pat):
            if p.is_file():
                found.append(p)
    # Sort newest first and bound count.
    found.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    items: list[dict[str, Any]] = []
    for p in found[:10]:
        if p.name.endswith(".log"):
            items.append(_read_head_and_tail(p, head_lines=20, tail_lines=40, max_error_lines=40))
        else:
            txt = _read_text_safe(p, max_bytes=8192)
            items.append({
                "path": str(p),
                "mtime": dt.datetime.fromtimestamp(p.stat().st_mtime).isoformat(timespec="seconds"),
                "content": txt[:2500],
            })
    return items


def _run_cmd_quick(args: list[str], timeout: int = 5, env: dict[str, str] | None = None) -> str:
    try:
        res = subprocess.run(args, capture_output=True, text=True, timeout=timeout, env=env)
        return (res.stdout + res.stderr).strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return f"(error: {exc})"


def _collect_hypr_window_titles(ctx: dict[str, Any], env: dict[str, str]) -> list[str]:
    """Return mapped Hyprland window titles (e.g. Wine error dialogs like 'Unable to initialize video driver')."""
    hypr_env = env.copy()
    runtime_dir = ctx.get("runtime_dir", "")
    if runtime_dir:
        hypr_env.setdefault("XDG_RUNTIME_DIR", runtime_dir)
    if not hypr_env.get("HYPRLAND_INSTANCE_SIGNATURE") and runtime_dir:
        hypr_root = Path(runtime_dir) / "hypr"
        if hypr_root.is_dir():
            candidates = [
                p for p in hypr_root.iterdir()
                if p.is_dir() and (p / ".socket.sock").exists()
            ]
            if not candidates:
                candidates = [p for p in hypr_root.iterdir() if p.is_dir()]
            if candidates:
                candidates.sort(key=lambda p: p.stat().st_mtime, reverse=True)
                hypr_env["HYPRLAND_INSTANCE_SIGNATURE"] = candidates[0].name
    if not hypr_env.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return []

    raw = _run_cmd_quick(["hyprctl", "clients"], env=hypr_env)
    if not raw or raw.startswith("(error:") or "no open windows" in raw.lower():
        return []

    titles: list[str] = []
    current_class = ""
    current_title = ""
    current_mapped = True
    for line in raw.splitlines() + ["Window "]:
        if line.startswith("Window "):
            if current_mapped and (current_title or current_class):
                label = f"{current_class}: {current_title}" if current_class and current_title else (current_title or current_class)
                titles.append(label[:200])
            current_class = ""
            current_title = ""
            current_mapped = True
            m = re.search(r"->\s*(.+?):?\s*$", line)
            if m:
                current_title = m.group(1).strip()
            continue
        stripped = line.strip()
        if stripped.startswith("class:"):
            current_class = stripped.split(":", 1)[1].strip()
        elif stripped.startswith("title:"):
            current_title = stripped.split(":", 1)[1].strip()
        elif stripped.startswith("mapped:"):
            current_mapped = stripped.split(":", 1)[1].strip() not in ("0", "false", "False")
    return titles[:20]


def _collect_system_info(ctx: dict[str, Any]) -> dict[str, Any]:
    env = os.environ.copy()
    env["PATH"] = ctx["path"]
    locales = _run_cmd_quick(["locale", "-a"], env=env).splitlines()
    fex_svc = _run_cmd_quick(["systemctl", "is-active", "rp6-fex-mesa.service"], env=env)
    vulkan_raw = _run_cmd_quick(["vulkaninfo", "--summary"], env=env)
    vulkan_lines = [
        ln.strip()
        for ln in vulkan_raw.splitlines()
        if any(k in ln for k in ("deviceName", "driverName", "driverInfo", "apiVersion", "ERROR", "WARNING"))
    ][:12]
    journal_raw = _run_cmd_quick(["journalctl", "-n", "120", "--no-pager"], env=env)
    journal_hits = [ln[:300] for ln in journal_raw.splitlines() if JOURNAL_FILTER_RE.search(ln)][-25:]
    coredumps_raw = _run_cmd_quick(["coredumpctl", "list", "--no-pager"], env=env)
    coredumps = coredumps_raw.splitlines()[-6:] if coredumps_raw else []
    return {
        "uname": _run_cmd_quick(["uname", "-a"], env=env),
        "locales": locales,
        "rp6_fex_mesa_service": fex_svc,
        "vulkan_summary": vulkan_lines,
        "window_titles": _collect_hypr_window_titles(ctx, env),
        "journal_hits": journal_hits,
        "recent_coredumps": coredumps,
    }


def collect_diagnostics(
    app_id: str,
    ctx: dict[str, Any],
    data_dir: str | None = None,
    launch_options_override: str | None = None,
    symptom: str = "",
) -> dict[str, Any]:
    """Collect a bounded diagnostic bundle for a Steam AppID and save it to disk."""
    steam_dir = Path(ctx["steam_dir"])
    home_dir = Path(ctx["home"])
    acf_path = steam_dir / "steamapps" / f"appmanifest_{app_id}.acf"
    acf = _parse_acf(acf_path) if acf_path.is_file() else {}
    install_dir_name = acf.get("installdir", "")
    game_dir = steam_dir / "steamapps" / "common" / install_dir_name if install_dir_name else Path("")
    compat_dir = steam_dir / "steamapps" / "compatdata" / app_id

    launch_opts_map = get_launch_options_map(steam_dir)
    compat_map = get_compat_tool_map(steam_dir)
    proc_stats = parse_gameprocess_log(steam_dir).get(app_id, {})

    effective_launch_opts = (
        launch_options_override
        if launch_options_override is not None and launch_options_override != ""
        else launch_opts_map.get(app_id, "")
    )
    if launch_options_override == "__EXPLICIT_EMPTY__":
        effective_launch_opts = ""

    proton_log_path = _find_latest_proton_log(app_id, home_dir)
    proton_log = _read_head_and_tail(proton_log_path) if proton_log_path else {}

    report: dict[str, Any] = {
        "captured_at": dt.datetime.now().isoformat(timespec="seconds"),
        "app_id": app_id,
        "name": acf.get("name", f"App {app_id}"),
        "build_id": acf.get("buildid", ""),
        "language": acf.get("language", ""),
        "symptom": symptom,
        "launch_options": effective_launch_opts,
        "compat_tool": compat_map.get(app_id, compat_map.get("0", "")),
        "recent_process": proc_stats,
        "files": _inspect_game_files(game_dir) if install_dir_name else {"exists": False},
        "compatdata_exists": compat_dir.is_dir(),
        "steam_logs": {
            "gameprocess": _grep_app_lines(steam_dir / "logs" / "gameprocess_log.txt", app_id, 25),
            "console": _grep_app_lines(steam_dir / "logs" / "console_log.txt", app_id, 35),
            "compat": _grep_app_lines(steam_dir / "logs" / "compat_log.txt", app_id, 25),
            "shader": _grep_app_lines(steam_dir / "logs" / "shader_log.txt", app_id, 25),
        },
        "proton_log": proton_log,
        "engine_logs": _collect_engine_logs(compat_dir),
        "system": _collect_system_info(ctx),
    }

    if data_dir:
        reports_dir = Path(data_dir) / "reports"
        try:
            reports_dir.mkdir(parents=True, exist_ok=True)
            stamp = dt.datetime.now().strftime("%Y%m%d_%H%M%S")
            out_path = reports_dir / f"diag_{app_id}_{stamp}.json"
            out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
            report["report_path"] = str(out_path)
        except OSError:
            pass

    return report
