"""Thin loaders that reuse RP6 backend CLIs as single source of truth."""
from __future__ import annotations

from importlib.machinery import SourceFileLoader
import importlib.util
from pathlib import Path
from typing import Any

_CLI_PATH = Path("/usr/local/bin/rp6-power-mode")
_RGB_CLI_PATH = Path("/usr/local/bin/rp6-rgb")
_MOD_CACHE: Any = None
_RGB_MOD_CACHE: Any = None


def load_controller() -> Any:
    global _MOD_CACHE
    if _MOD_CACHE is not None:
        return _MOD_CACHE
    if not _CLI_PATH.exists():
        raise FileNotFoundError(f"Missing required backend CLI: {_CLI_PATH}")
    loader = SourceFileLoader("rp6_power_mode_cli", str(_CLI_PATH))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    if spec is None:
        raise RuntimeError(f"Cannot load module spec from {_CLI_PATH}")
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    _MOD_CACHE = mod
    return mod


def load_rgb_controller() -> Any | None:
    global _RGB_MOD_CACHE
    if _RGB_MOD_CACHE is not None:
        return _RGB_MOD_CACHE
    if not _RGB_CLI_PATH.exists():
        return None
    loader = SourceFileLoader("rp6_rgb_cli", str(_RGB_CLI_PATH))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    if spec is None:
        return None
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    _RGB_MOD_CACHE = mod
    return mod
