import json
import os
from pathlib import Path
from typing import TYPE_CHECKING

from gi.repository import Gtk

from oomox_gui.color import hex_darker, mix_theme_colors
from oomox_gui.config import DEFAULT_ENCODING, USER_CONFIG_DIR
from oomox_gui.export_common import DialogWithExportPath
from oomox_gui.i18n import translate
from oomox_gui.plugin_api import OomoxExportPlugin
from oomox_gui.terminal import get_lightness

if TYPE_CHECKING:
    from typing import Any

    from oomox_gui.theme_file import ThemeT


OOMOX_TO_BASE16_TRANSLATION = {
    "TERMINAL_BACKGROUND": "base00",
    "TERMINAL_FOREGROUND": "base05",
    "TERMINAL_COLOR0": "base01",
    "TERMINAL_COLOR1": "base08",
    "TERMINAL_COLOR2": "base0B",
    "TERMINAL_COLOR3": "base09",
    "TERMINAL_COLOR4": "base0D",
    "TERMINAL_COLOR5": "base0E",
    "TERMINAL_COLOR6": "base0C",
    "TERMINAL_COLOR7": "base06",
    "TERMINAL_COLOR8": "base02",
    "TERMINAL_COLOR9": "base08",
    "TERMINAL_COLOR10": "base0B",
    "TERMINAL_COLOR11": "base0A",
    "TERMINAL_COLOR12": "base0D",
    "TERMINAL_COLOR13": "base0E",
    "TERMINAL_COLOR14": "base0C",
    "TERMINAL_COLOR15": "base07",
}

OOMOX_GUI_TO_BASE16 = {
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
}


def _hex(value: "Any") -> str | None:
    if value is None:
        return None
    text = str(value).strip().lstrip("#")
    if len(text) != 6:
        return None
    try:
        int(text, 16)
    except ValueError:
        return None
    return text.lower()


def convert_oomox_to_base16(colorscheme: "ThemeT") -> dict[str, str]:
    base16_theme: dict[str, str] = {}
    for oomox_key, base16_key in OOMOX_TO_BASE16_TRANSLATION.items():
        value = _hex(colorscheme.get(oomox_key))
        if value is not None:
            base16_theme[base16_key] = value
    for oomox_key, base16_key in OOMOX_GUI_TO_BASE16.items():
        value = _hex(colorscheme.get(oomox_key))
        if value is not None:
            base16_theme.setdefault(base16_key, value)

    base00 = base16_theme.get("base00", "000000")
    base05 = base16_theme.get("base05", "ffffff")
    base16_theme.setdefault("base03", mix_theme_colors(base00, base05, 0.5))
    stored_base04 = _hex(colorscheme.get("STYLIX_BASE04"))
    if stored_base04 is not None:
        base16_theme["base04"] = stored_base04
    elif get_lightness(base16_theme.get("base01", base00)) > get_lightness(base00):
        base16_theme.setdefault("base04", hex_darker(base00, 20))
    else:
        base16_theme.setdefault("base04", hex_darker(base00, -20))
    base08 = base16_theme.get("base08", base05)
    base09 = base16_theme.get("base09", base05)
    stored_base0f = _hex(colorscheme.get("STYLIX_BASE0F"))
    if stored_base0f is not None:
        base16_theme["base0F"] = stored_base0f
    else:
        base16_theme.setdefault("base0F", hex_darker(mix_theme_colors(base08, base09, 0.5), 20))
    return base16_theme


def _serializable_oomox_theme(colorscheme: "ThemeT") -> dict[str, "Any"]:
    out: dict[str, Any] = {}
    for key, value in colorscheme.items():
        if key.startswith("_") or key == "NOGUI":
            continue
        if isinstance(value, Exception):
            continue
        if isinstance(value, (str, int, float, bool)) or value is None:
            out[key] = value
    return out


def _material_dark(oomox: dict[str, "Any"], base16: dict[str, str]) -> dict[str, "Any"]:
    def color(key: str, fallback: str) -> str:
        return _hex(oomox.get(key)) or base16.get(fallback, "000000")

    def tint(hex_color: str) -> str:
        return "#" + hex_color

    _preserve_dark = oomox.get("STYLIX_PRESERVE_DARK_MATERIAL", True)

    def stored(field: str, fallback_value: str) -> str:
        if _preserve_dark is False or (isinstance(_preserve_dark, str) and _preserve_dark.lower() in {"false", "no", "0"}):
            return fallback_value
        value = _hex(oomox.get("STYLIX_M" + field.upper()))
        return ("#" + value) if value is not None else fallback_value

    accent = color("SEL_BG", "base0d")
    return {
        "mPrimary": stored("Primary", tint(accent)),
        "mOnPrimary": stored("OnPrimary", tint(color("SEL_FG", "base00"))),
        "mSecondary": stored("Secondary", tint(color("ICONS_LIGHT", "base0c"))),
        "mOnSecondary": stored("OnSecondary", tint(color("SEL_FG", "base00"))),
        "mTertiary": stored("Tertiary", tint(base16.get("base0e", accent))),
        "mOnTertiary": stored("OnTertiary", tint(color("SEL_FG", "base00"))),
        "mSurface": stored("Surface", tint(color("BG", "base00"))),
        "mOnSurface": stored("OnSurface", tint(color("FG", "base05"))),
        "mSurfaceVariant": stored("SurfaceVariant", tint(color("HDR_BG", "base01"))),
        "mOnSurfaceVariant": stored("OnSurfaceVariant", tint(base16.get("base04", base16.get("base05", "ffffff")))),
        "mOutline": stored("Outline", tint(color("WM_BORDER_UNFOCUS", "base03"))),
        "mShadow": stored("Shadow", tint(color("BG", "base00"))),
        "mError": stored("Error", tint(base16.get("base08", accent))),
        "mOnError": stored("OnError", tint(color("SEL_FG", "base00"))),
        "mHover": stored("Hover", tint(base16.get("base0c", accent))),
        "mOnHover": stored("OnHover", tint(color("SEL_FG", "base00"))),
        "terminal": {
            "background": tint(color("TERMINAL_BACKGROUND", "base00")),
            "foreground": tint(color("TERMINAL_FOREGROUND", "base05")),
            "cursor": tint(color("TERMINAL_CURSOR", "base0d")),
            "cursorText": tint(color("TERMINAL_BACKGROUND", "base00")),
            "selectionBg": tint(color("SEL_BG", "base0d")),
            "selectionFg": tint(color("SEL_FG", "base00")),
            "normal": {f"color{i}": tint(base16.get(f"base0{i:x}", base16["base05"])) for i in range(8)},
            "bright": {f"color{i}": tint(base16.get(f"base0{i + 8:x}", base16["base07"])) for i in range(8)},
        },
    }


def _niri_section(oomox: dict[str, "Any"], base16: dict[str, str]) -> dict[str, "Any"]:
    def color(key: str, fallback: str) -> str:
        return _hex(oomox.get(key)) or base16.get(fallback, "000000")

    def tint(hex_color: str) -> str:
        return "#" + hex_color

    active = color("WM_BORDER_FOCUS", "base0d")
    accent = color("SEL_BG", "base0d")
    inactive = color("WM_BORDER_UNFOCUS", "base03")
    urgent = base16.get("base08", active)
    return {
        "focus-ring": {
            "enable": True,
            "width": 4,
            "active": {"from": tint(active), "to": tint(accent), "angle": 180},
            "inactive": {"from": tint(inactive), "to": tint(color("BG", "base00")), "angle": 180},
        },
        "border": {
            "enable": False,
            "width": 3,
            "active": {"from": tint(active), "to": tint(accent), "angle": 45},
            "inactive": {"from": tint(inactive), "to": tint(color("BG", "base00")), "angle": 45},
            "urgent": tint(urgent),
        },
        "tab-indicator": {
            "active": {"color": tint(active)},
            "inactive": {"color": tint(inactive)},
        },
        "insert-hint": {"color": tint(active) + "80"},
        "recent-windows": {"highlight": {"active": tint(active), "urgent": tint(urgent)}},
    }


def build_stylix_export(colorscheme: "ThemeT", theme_name: str) -> str:
    base16 = convert_oomox_to_base16(colorscheme)
    normalized = {}
    for idx in range(16):
        k = f"base{idx:02X}"
        normalized[k.lower()] = (base16.get(k) or base16.get(k.lower()) or "000000").lstrip("#").lower()
    slug = "".join(ch.lower() if ch.isalnum() else "-" for ch in theme_name).strip("-") or "themix-theme"
    oomox_payload = _serializable_oomox_theme(colorscheme)
    oomox_payload.setdefault("NAME", theme_name)
    opacity = {
        "applications": float(oomox_payload.get("STYLIX_OPACITY_APPLICATIONS", 1.0)),
        "desktop": float(oomox_payload.get("STYLIX_OPACITY_DESKTOP", 1.0)),
        "popups": float(oomox_payload.get("STYLIX_OPACITY_POPUPS", 1.0)),
        "terminal": float(oomox_payload.get("STYLIX_OPACITY_TERMINAL", 1.0)),
    }
    payload: dict[str, Any] = {
        "name": theme_name,
        "author": "themix/oomox",
        "slug": slug,
        "source": "oomox",
        "polarity": "light" if get_lightness(normalized["base00"]) / 3 >= 128 else "dark",
        "opacity": opacity,
        "base16": normalized,
        "dark": _material_dark(oomox_payload, normalized),
        "niri": _niri_section(oomox_payload, normalized),
        "oomox": oomox_payload,
    }
    return json.dumps(payload, indent=2, ensure_ascii=False) + "\n"


class StylixExportDialog(DialogWithExportPath):

    config_name = "stylix"
    default_export_dir = os.path.join(USER_CONFIG_DIR, "stylix")

    def __init__(self, *args: "Any", **kwargs: "Any") -> None:
        super().__init__(
            *args,
            headline=translate("Stylix / Base16 JSON"),
            height=500,
            **kwargs,
        )
        self.label.set_text(translate("Copy or export Stylix-friendly Base16 JSON:"))
        self.show_text()
        self.scrolled_window.show_all()
        self.export_text_content = ""
        try:
            self.export_text_content = build_stylix_export(self.colorscheme, self.theme_name)
        except Exception as exc:
            self.set_text(str(exc))
            self.show_error()
        else:
            self.set_text(self.export_text_content)
        default_path = os.path.join(os.path.expanduser("~/.config/oomox"), "stylix-base16.json")
        self.option_widgets[self.OPTIONS.DEFAULT_PATH].set_text(default_path)

    def do_export(self) -> None:
        export_path = self.get_export_path()
        parent_dir = os.path.dirname(export_path)
        if parent_dir and not os.path.exists(parent_dir):
            os.makedirs(parent_dir)
        Path(export_path).write_text(self.export_text_content, encoding=DEFAULT_ENCODING)
        self.remove_preset_name_from_path_config()
        self.export_config.save()
        self.dialog_done()


class Plugin(OomoxExportPlugin):
    name = "export_stylix"
    display_name = "Stylix (NixOS)"
    export_text = translate("Export _Stylix / Base16 JSON…")
    shortcut = "<Primary>Y"
    export_dialog = StylixExportDialog
