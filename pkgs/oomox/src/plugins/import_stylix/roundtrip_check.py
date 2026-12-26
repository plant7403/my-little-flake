#!/usr/bin/env python3
"""Round-trip check for export_stylix <-> import_stylix plugins.

Stubs gi/Gdk and heavy oomox_gui submodules, loads the real color/terminal
helpers plus both plugins, then checks:
  1. full colorscheme -> export -> import -> export  (base16/dark/niri/opacity)
  2. flat stylix payload -> import -> export         (base16/dark/opacity)
Known unavoidable delta: niri gradient "to" is recomputed from SEL_BG/BG on
export (import stores only "from"), so flat-input "to" is not preserved.
Also: export derives base03 from WM_BORDER_UNFOCUS before the synthesized
mix fallback, so a flat payload whose niri inactive.from != base03 exports
base03 == inactive.from (import stores the pair in one shared key).

Run: python3 roundtrip_check.py   (exit 0 = converged)
"""

import importlib.util
import json
import sys
import types
from pathlib import Path

SRC = Path(__file__).resolve().parents[2]  # pkgs/oomox/src


def _stub(name: str, **attrs: object) -> types.ModuleType:
    mod = types.ModuleType(name)
    for key, value in attrs.items():
        setattr(mod, key, value)
    sys.modules[name] = mod
    return mod


class _RGBA:
    def __init__(self) -> None:
        self.red = self.green = self.blue = 0.0
        self.alpha = 1.0

    def parse(self, text: str) -> bool:
        s = text.lstrip("#")
        self.red, self.green, self.blue = (int(s[i : i + 2], 16) / 255 for i in (0, 2, 4))
        return True


_gdk = types.SimpleNamespace(RGBA=_RGBA)
_gtk = types.SimpleNamespace()
_stub("gi")
sys.modules["gi"].repository = _stub("gi.repository", Gtk=_gtk, Gdk=_gdk)  # type: ignore[attr-defined]

_pkg = _stub("oomox_gui")
_pkg.__path__ = [str(SRC / "oomox_gui")]  # type: ignore[attr-defined]
_stub("oomox_gui.config", DEFAULT_ENCODING="utf-8", USER_CONFIG_DIR="/tmp", TERMINAL_TEMPLATE_DIR="/tmp")
_stub("oomox_gui.i18n", translate=lambda s: s)
_stub("oomox_gui.theme_model", get_theme_model=lambda *a, **k: None)
_stub("oomox_gui.plugin_api", OomoxExportPlugin=object, OomoxImportPlugin=object)
_stub("oomox_gui.export_common", DialogWithExportPath=object)

sys.path.insert(0, str(SRC))


def _load(mod_name: str, path: Path) -> types.ModuleType:
    spec = importlib.util.spec_from_file_location(mod_name, path)
    assert spec and spec.loader
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


export_mod = _load("export_stylix_plugin", SRC / "plugins" / "export_stylix" / "oomox_plugin.py")
import_mod = _load("import_stylix_plugin", SRC / "plugins" / "import_stylix" / "oomox_plugin.py")

FULL_COLORSCHEME = {
    "NAME": "Probe Theme",
    "THEME_STYLE": "materia",
    "BG": "101418", "FG": "d8dee9", "HDR_BG": "1c222b", "HDR_FG": "d8dee9",
    "SEL_BG": "88c0d0", "SEL_FG": "101418", "TXT_BG": "101418", "TXT_FG": "d8dee9",
    "BTN_BG": "1c222b", "BTN_FG": "d8dee9", "ACCENT_BG": "88c0d0",
    "WM_BORDER_FOCUS": "81a1c1", "WM_BORDER_UNFOCUS": "4c566a",
    "CARET1_FG": "d8dee9", "CARET2_FG": "d8dee9", "ICONS_LIGHT": "88c0d0",
    "TERMINAL_BACKGROUND": "0b0e13", "TERMINAL_FOREGROUND": "d8dee9",
    "TERMINAL_COLOR0": "111111", "TERMINAL_COLOR1": "bf616a", "TERMINAL_COLOR2": "a3be8c",
    "TERMINAL_COLOR3": "ebcb8b", "TERMINAL_COLOR4": "81a1c1", "TERMINAL_COLOR5": "b48ead",
    "TERMINAL_COLOR6": "88c0d0", "TERMINAL_COLOR7": "e5e9f0", "TERMINAL_COLOR8": "222222",
    "TERMINAL_COLOR9": "ff0001", "TERMINAL_COLOR10": "00ff01", "TERMINAL_COLOR11": "ffff01",
    "TERMINAL_COLOR12": "0000ff", "TERMINAL_COLOR13": "ff00ff", "TERMINAL_COLOR14": "00ffff",
    "TERMINAL_COLOR15": "ffffff", "CINNAMON_OPACITY": 0.9,
}

FLAT_BASE16 = {
    "base00": "0d1117", "base01": "161b22", "base02": "21262d", "base03": "30363d",
    "base04": "484f58", "base05": "c9d1d9", "base06": "e6edf3", "base07": "f0f6fc",
    "base08": "ff7b72", "base09": "ffa657", "base0A": "f2cc60", "base0B": "7ee787",
    "base0C": "79c0ff", "base0D": "a5d6ff", "base0E": "d2a8ff", "base0F": "ff9ebb",
}


def _palette(payload: dict) -> dict[str, str]:
    return {k.lower(): v.lstrip("#").lower() for k, v in payload["base16"].items()}


def _diff(label: str, a: object, b: object, path: str = "") -> list[str]:
    if isinstance(a, dict) and isinstance(b, dict):
        out: list[str] = []
        for key in sorted(set(a) | set(b)):
            out += _diff(label, a.get(key), b.get(key), f"{path}.{key}" if path else key)
        return out
    return [] if a == b else [f"{label} {path}: {a!r} != {b!r}"]


def check_full_roundtrip() -> list[str]:
    payload1 = json.loads(export_mod.build_stylix_export(dict(FULL_COLORSCHEME), "Probe Theme"))
    imported = import_mod.convert_base16_to_oomox(_palette(payload1), payload=payload1)
    imported["NAME"] = payload1["name"]
    payload2 = json.loads(export_mod.build_stylix_export(imported, payload1["name"]))
    problems: list[str] = []
    for section in ("base16", "dark", "niri", "opacity"):
        problems += _diff(section, payload1[section], payload2[section])
    return problems


FLAT_DARK = {
    "mPrimary": "#100001", "mOnPrimary": "#100002", "mSecondary": "#100003",
    "mOnSecondary": "#100004", "mTertiary": "#100005", "mOnTertiary": "#100006",
    "mSurface": "#100007", "mOnSurface": "#100008", "mSurfaceVariant": "#100009",
    "mOnSurfaceVariant": "#10000a", "mOutline": "#10000b", "mShadow": "#10000c",
    "mError": "#10000d", "mOnError": "#10000e", "mHover": "#10000f", "mOnHover": "#100010",
}


def check_flat_roundtrip() -> list[str]:
    flat = {
        "name": "Flat Probe", "polarity": "dark",
        "base16": dict(FLAT_BASE16),
        "opacity": {"applications": 0.61, "desktop": 0.62, "popups": 0.63, "terminal": 0.64},
        "dark": dict(FLAT_DARK),
        "niri": {"focus-ring": {
            "active": {"from": "#112233", "to": "#445566"},
            # inactive.from == base03: import stores both in WM_BORDER_UNFOCUS.
            "inactive": {"from": "#30363d", "to": "#aabbcc"},
        }},
    }
    imported = import_mod.convert_base16_to_oomox({k.lower(): v for k, v in FLAT_BASE16.items()}, payload=flat)
    imported["NAME"] = flat["name"]
    exported = json.loads(export_mod.build_stylix_export(imported, flat["name"]))
    problems = _diff("base16", FLAT_BASE16, {k: exported["base16"][k] for k in FLAT_BASE16})
    problems += _diff("dark", FLAT_DARK, {k: exported["dark"][k] for k in FLAT_DARK})
    problems += _diff("opacity", flat["opacity"], exported["opacity"])
    gradient_from = (
        exported["niri"]["focus-ring"]["active"]["from"],
        exported["niri"]["focus-ring"]["inactive"]["from"],
    )
    if gradient_from != ("#112233", "#30363d"):
        problems.append(f"niri from: {gradient_from!r} != ('#112233', '#30363d')")
    # Unavoidable: "to" recomputed from SEL_BG (=base0D) / BG (=base00) on export.
    print(f"  note: niri active.to recomputed as {exported['niri']['focus-ring']['active']['to']!r} "
          f"(flat input '#445566' not stored on import)")
    return problems


def main() -> int:
    failed = False
    for label, check in (("full export->import->export", check_full_roundtrip),
                         ("flat import->export", check_flat_roundtrip)):
        problems = check()
        if problems:
            failed = True
            print(f"FAIL {label}:")
            for problem in problems:
                print(f"  {problem}")
        else:
            print(f"PASS {label}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
