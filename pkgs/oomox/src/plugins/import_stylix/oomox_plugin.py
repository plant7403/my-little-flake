import json
import os
from pathlib import Path
from typing import TYPE_CHECKING

from oomox_gui.terminal import get_lightness
from oomox_gui.config import DEFAULT_ENCODING
from oomox_gui.i18n import translate
from oomox_gui.plugin_api import OomoxImportPlugin

if TYPE_CHECKING:
    from typing import Any, Final

    from oomox_gui.theme_file import ThemeT


PLUGIN_DIR: "Final" = os.path.dirname(os.path.realpath(__file__))
STYLIX_CANDIDATES: "Final[tuple[str, ...]]" = (
    "/etc/stylix/palette.json",
    os.path.expanduser("~/.config/stylix/palette.json"),
)


COMMON_OOMOX_TO_BASE16: "Final[dict[str, str]]" = {
    "BG": "base00",
    "FG": "base05",
    "HDR_BG": "base01",
    "HDR_FG": "base05",
    "SEL_BG": "base0D",
    "SEL_FG": "base00",
    "TXT_BG": "base00",
    "TXT_FG": "base05",
    "BTN_BG": "base01",
    "BTN_FG": "base05",
    "ACCENT_BG": "base0D",
    "WM_BORDER_FOCUS": "base0D",
    "WM_BORDER_UNFOCUS": "base03",
    "CARET1_FG": "base05",
    "CARET2_FG": "base05",
    "ICONS_LIGHT_FOLDER": "base0D",
    "ICONS_LIGHT": "base0C",
    "ICONS_MEDIUM": "base0D",
    "ICONS_DARK": "base03",
}

DARK_OOMOX_TO_BASE16: "Final[dict[str, str]]" = {
    "MENU_BG": "base00",
    "MENU_FG": "base05",
    "HDR_BTN_BG": "base02",
    "HDR_BTN_FG": "base05",
    "TXT_SEL_BG": "base0D",
    "TXT_SEL_FG": "base00",
    "MENU_SEL_BG": "base0D",
    "MENU_SEL_FG": "base00",
    "ICONS_SYMBOLIC_ACTION": "base04",
    "ICONS_SYMBOLIC_PANEL": "base05",
}

LIGHT_OOMOX_TO_BASE16: "Final[dict[str, str]]" = {
    "MENU_BG": "base01",
    "MENU_FG": "base04",
    "HDR_BTN_BG": "base00",
    "HDR_BTN_FG": "base05",
    "TXT_SEL_BG": "base0D",
    "TXT_SEL_FG": "base00",
    "MENU_SEL_BG": "base0D",
    "MENU_SEL_FG": "base00",
    "ICONS_SYMBOLIC_ACTION": "base05",
    "ICONS_SYMBOLIC_PANEL": "base04",
}

TERM_MAP: "Final[dict[str, str]]" = {
    "TERMINAL_BACKGROUND": "base00",
    "TERMINAL_FOREGROUND": "base05",
    "TERMINAL_COLOR0": "base01",
    "TERMINAL_COLOR1": "base08",
    "TERMINAL_COLOR2": "base0b",
    "TERMINAL_COLOR3": "base09",
    "TERMINAL_COLOR4": "base0d",
    "TERMINAL_COLOR5": "base0e",
    "TERMINAL_COLOR6": "base0c",
    "TERMINAL_COLOR7": "base06",
    "TERMINAL_COLOR8": "base02",
    "TERMINAL_COLOR9": "base08",
    "TERMINAL_COLOR10": "base0b",
    "TERMINAL_COLOR11": "base0a",
    "TERMINAL_COLOR12": "base0d",
    "TERMINAL_COLOR13": "base0e",
    "TERMINAL_COLOR14": "base0c",
    "TERMINAL_COLOR15": "base07",
}


def _normalize_hex(value: "Any") -> str | None:
    if not isinstance(value, str):
        return None
    value = value.strip()
    if value.startswith("#"):
        value = value[1:]
    if len(value) != 6:
        return None
    try:
        int(value, 16)
    except ValueError:
        return None
    return value.lower()


def _load_palette(path: str) -> dict[str, str]:
    data = json.loads(Path(path).read_text(encoding=DEFAULT_ENCODING))
    raw: dict[str, Any]
    if isinstance(data, dict) and isinstance(data.get("base16"), dict):
        raw = data["base16"]
    elif isinstance(data, dict):
        raw = data
    else:
        return {}
    palette: dict[str, str] = {}
    for key, value in raw.items():
        if not isinstance(key, str):
            continue
        hex_value = _normalize_hex(value)
        if hex_value:
            palette[key.lower()] = hex_value
    return palette


def _load_payload(path: str) -> dict[str, Any]:
    data = json.loads(Path(path).read_text(encoding=DEFAULT_ENCODING))
    return data if isinstance(data, dict) else {}


def _resolve_current_system(preset_path: str) -> str:
    name = os.path.basename(preset_path).lower()
    if name in {"current-system", "current-system.json"}:
        for candidate in STYLIX_CANDIDATES:
            if os.path.exists(candidate):
                return candidate
        raise FileNotFoundError(
            "No Stylix palette found. Expected one of: " + ", ".join(STYLIX_CANDIDATES),
        )
    try:
        data = _load_payload(preset_path)
    except Exception:
        return preset_path
    if str(data.get("stylix", "")).lower() == "current-system":
        return _resolve_current_system("current-system")
    return preset_path


def _is_light(base00_hex: str) -> bool:
    return get_lightness(base00_hex) / 3 >= 128


def _is_oomox_payload(payload: dict[str, Any]) -> bool:
    oomox = payload.get("oomox")
    return isinstance(oomox, dict) and bool(oomox)


def _normalize_theme_value(value: "Any") -> "Any":
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return value
    if isinstance(value, str):
        v = value.strip()
        if v.lower() in {"true", "false"}:
            return v.lower() == "true"
        return v
    return value


def _apply_oomox_payload(theme: "ThemeT", payload: dict[str, Any]) -> "ThemeT":
    oomox = payload.get("oomox")
    if not isinstance(oomox, dict):
        return theme
    for key, value in oomox.items():
        if not isinstance(key, str) or key.startswith("_") or key == "NOGUI":
            continue
        normalized = _normalize_theme_value(value)
        if normalized is None:
            continue
        if isinstance(normalized, str):
            hex_value = _normalize_hex(normalized)
            if hex_value and (key.endswith(("_BG", "_FG")) or "COLOR" in key or key.startswith("BASE")):
                theme[key] = hex_value
                continue
        theme[key] = normalized
    return theme


def convert_base16_to_oomox(base16_theme: dict[str, str], *, payload: dict[str, Any] | None = None) -> "ThemeT":
    payload = payload or {}
    oomox_theme: "ThemeT" = {}

    if _is_oomox_payload(payload):
        oomox_theme = _apply_oomox_payload(oomox_theme, payload)

    base00 = base16_theme.get("base00")
    is_light = _is_light(base00) if base00 else str(payload.get("polarity", "")).lower() == "light"
    if is_light:
        oomox_theme.setdefault("THEME_STYLE", "oomox")
        mapping = {**COMMON_OOMOX_TO_BASE16, **LIGHT_OOMOX_TO_BASE16}
    else:
        oomox_theme.setdefault("THEME_STYLE", "materia")
        mapping = {**COMMON_OOMOX_TO_BASE16, **DARK_OOMOX_TO_BASE16}
    for oomox_key, base16_key in mapping.items():
        value = base16_theme.get(base16_key.lower())
        if value:
            oomox_theme.setdefault(oomox_key, value)

    for oomox_key, base16_key in TERM_MAP.items():
        value = base16_theme.get(base16_key)
        if value:
            oomox_theme.setdefault(oomox_key, value)
    oomox_theme.setdefault("TERMINAL_THEME_MODE", "manual")

    oomox_theme.setdefault("ACCENT_BG", oomox_theme.get("SEL_BG", base16_theme.get("base0d", "5e81ac")))
    oomox_theme.setdefault("TXT_SEL_BG", oomox_theme.get("SEL_BG", base16_theme.get("base0d", "5e81ac")))
    oomox_theme.setdefault("TXT_SEL_FG", oomox_theme.get("SEL_FG", base16_theme.get("base00", "000000")))
    oomox_theme.setdefault("MENU_SEL_BG", oomox_theme.get("SEL_BG", base16_theme.get("base0d", "5e81ac")))
    oomox_theme.setdefault("MENU_SEL_FG", oomox_theme.get("SEL_FG", base16_theme.get("base00", "000000")))
    oomox_theme.setdefault("BTN_OUTLINE_OFFSET", -3)
    oomox_theme.setdefault("BTN_OUTLINE_WIDTH", 1)
    oomox_theme.setdefault("OUTLINE_WIDTH", 1)
    oomox_theme.setdefault("ROUNDNESS", 4)
    oomox_theme.setdefault("GRADIENT", 0.0)
    oomox_theme.setdefault("CINNAMON_OPACITY", 1.0)
    oomox_theme.setdefault("CARET_SIZE", 0.04)
    oomox_theme.setdefault("ICON_THEME", "oomox-current")
    oomox_theme.setdefault("ICONS_STYLE", "gnome_colors")
    oomox_theme.setdefault("GTK3_GENERATE_DARK", not is_light)

    opacity = payload.get("opacity")
    if isinstance(opacity, dict):
        for k in ("applications", "desktop", "popups", "terminal"):
            v = opacity.get(k)
            if isinstance(v, (int, float)):
                oomox_theme.setdefault(f"STYLIX_OPACITY_{k.upper()}", float(v))
    dark = payload.get("dark")
    if isinstance(dark, dict):
        for mk, mv in dark.items():
            if isinstance(mk, str) and mk.startswith("m") and isinstance(mv, str):
                oomox_theme.setdefault(f"STYLIX_{mk.upper()}", _normalize_hex(mv) or mv.lstrip("#").lower())
    niri = payload.get("niri")
    if isinstance(niri, dict):
        fr = niri.get("focus-ring")
        if isinstance(fr, dict):
            act = fr.get("active")
            if isinstance(act, dict):
                v = _normalize_hex(act.get("from"))
                if v:
                    oomox_theme["WM_BORDER_FOCUS"] = v
            ina = fr.get("inactive")
            if isinstance(ina, dict):
                v = _normalize_hex(ina.get("from"))
                if v:
                    oomox_theme["WM_BORDER_UNFOCUS"] = v
        rw = niri.get("recent-windows")
        if isinstance(rw, dict):
            hl = rw.get("highlight")
            if isinstance(hl, dict):
                v = _normalize_hex(hl.get("urgent"))
                if v:
                    oomox_theme.setdefault("TERMINAL_COLOR1", v)
    for stored_key, palette_key in (("STYLIX_BASE04", "base04"), ("STYLIX_BASE0F", "base0f")):
        stored = base16_theme.get(palette_key)
        if stored:
            oomox_theme.setdefault(stored_key, stored)

    if str(payload.get("polarity", "")).lower() in {"dark", "light"}:
        oomox_theme.setdefault("THEME_STYLE", "oomox" if payload["polarity"].lower() == "light" else "materia")
    return oomox_theme


class Plugin(OomoxImportPlugin):
    name = "import_stylix"
    display_name = "Stylix (NixOS)"
    import_text = translate("Stylix / Base16 JSON (NixOS)…")
    user_presets_display_name = translate("Stylix")
    file_extensions = (".json",)
    plugin_theme_dir = os.path.abspath(os.path.join(PLUGIN_DIR, "colors"))

    def read_colorscheme_from_path(self, preset_path: str) -> "ThemeT":
        resolved = _resolve_current_system(preset_path)
        payload = _load_payload(resolved)
        palette = _load_palette(resolved)
        if not palette and not _is_oomox_payload(payload):
            raise ValueError(f"No base16 palette found in {resolved}")
        theme = convert_base16_to_oomox(palette, payload=payload)
        theme["NAME"] = payload.get("name") or Path(resolved).stem
        return theme
