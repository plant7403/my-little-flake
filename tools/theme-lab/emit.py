"""Emit a base16 palette to omp/Tern theme JSON and a Stylix-compatible stylix.json. stdlib only.

python emit.py <palette.json|scheme.yaml> [--name N] [--omp out/N.omp.json] [--stylix out/N.stylix.json] [--install-omp]
"""
import argparse
import json
import re
import sys
from pathlib import Path

from color import *
from color import _gam

HERE = Path(__file__).resolve().parent
LIVE_STYLIX = HERE.parent.parent / "home-manager" / "config" / "stylix.json"  # read-only: opacity source
OMP_THEMES_DIR = Path.home() / ".omp" / "agent" / "themes"
DEFAULT_OPACITY = {"applications": 0.5, "desktop": 0.5, "popups": 0.5, "terminal": 0.75}


def blend(a, b, t):
    """OKLab mix: t=0 -> a, t=1 -> b."""
    la, lb = rgb_to_oklab(hex_to_rgb(a)), rgb_to_oklab(hex_to_rgb(b))
    lab = tuple(x + (y - x) * t for x, y in zip(la, lb))
    return rgb_to_hex(tuple(_gam(v) for v in oklab_to_rgb_unclipped(lab)))


def slugify(name):
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "theme"


def load_palette(path):
    """-> (base16, name, polarity) from a palette/stylix .json or a tinted-schemes .yaml."""
    path = Path(path)
    text = path.read_text()
    name, variant = path.stem, None
    if path.suffix in (".yaml", ".yml"):
        # shortcut: line regex, not a YAML parser; fine for tinted-schemes' flat layout
        pal = {"base" + m[1].upper(): m[2].lower() for m in re.finditer(r"^\s+base([0-9a-fA-F]{2}):\s*[\"']?#?([0-9a-fA-F]{6})", text, re.M)}
        if m := re.search(r"^name:\s*[\"']?(.+?)[\"']?\s*$", text, re.M):
            name = m[1]
        if m := re.search(r"^variant:\s*[\"']?(\w+)", text, re.M):
            variant = m[1]
    else:
        data = json.loads(text)
        raw = data.get("base16", data)
        pal = {"base" + k[4:].upper(): v.lstrip("#").lower() for k, v in raw.items() if re.fullmatch(r"base[0-9a-fA-F]{2}", k)}
        name = data.get("name", name)
        variant = data.get("polarity") or data.get("variant")
    missing = [k for k in BASE16_KEYS if k not in pal]
    if missing:
        sys.exit(f"{path}: missing {missing}")
    pal = {k: pal[k] for k in BASE16_KEYS}
    if variant not in ("dark", "light"):
        variant = "dark" if luminance(pal["base00"]) < luminance(pal["base05"]) else "light"
    return pal, name, variant


def to_omp(b, name):
    """Complete omp custom theme (all required color tokens) + Tern terminal block."""
    h = {k: "#" + v for k, v in b.items()}
    bg = b["base00"]
    tint = lambda c, t: "#" + blend(bg, b[c], t)
    vars_ = dict(h)
    vars_.update(
        borderMuted="#" + blend(bg, b["base03"], 0.5),
        userBg=tint("base0D", 0.10),
        customBg=tint("base0E", 0.10),
        pendingBg=tint("base0D", 0.07),
        successBg=tint("base0B", 0.12),
        errorBg=tint("base08", 0.14),
    )
    c = dict(
        accent="base0D", border="base03", borderAccent="base0D", borderMuted="borderMuted",
        success="base0B", error="base08", warning="base0A", muted="base03", dim="base04",
        text="base05", thinkingText="base04",
        selectedBg="base02", userMessageBg="userBg", customMessageBg="customBg",
        toolPendingBg="pendingBg", toolSuccessBg="successBg", toolErrorBg="errorBg", statusLineBg="base01",
        userMessageText="base05", customMessageText="base05", customMessageLabel="base0E",
        toolTitle="base05", toolOutput="base04", assistantMessageText="base05",
        mdHeading="base0D", mdLink="base0D", mdLinkUrl="base04", mdCode="base0C", mdCodeBlock="base05",
        mdCodeBlockBorder="base03", mdQuote="base04", mdQuoteBorder="base03", mdHr="base03", mdListBullet="base0D",
        toolDiffAdded="base0B", toolDiffRemoved="base08", toolDiffContext="base04",
        syntaxComment="base03", syntaxKeyword="base0E", syntaxFunction="base0D", syntaxVariable="base08",
        syntaxString="base0B", syntaxNumber="base09", syntaxType="base0A", syntaxOperator="base0C", syntaxPunctuation="base04",
        thinkingOff="base03", thinkingMinimal="base04", thinkingLow="base0D", thinkingMedium="base0C",
        thinkingHigh="base0A", thinkingXhigh="base09", thinkingMax="base08",
        bashMode="base0C", pythonMode="base0E", btwMode="base0D",
        statusLineSep="base03", statusLineModel="base0E", statusLinePath="base0D", statusLineGitClean="base0B",
        statusLineGitDirty="base0A", statusLineContext="base0C", statusLineSpend="base0F", statusLineStaged="base0B",
        statusLineDirty="base0A", statusLineUntracked="base08", statusLineOutput="base05", statusLineCost="base09",
        statusLineSubagents="base0E",
        subagent1="base0D", subagent2="base0B", subagent3="base0A", subagent4="base0E", subagent5="base0C", subagent6="base09",
    )
    ansi = [b[k] for k in ("base00", "base08", "base0B", "base0A", "base0D", "base0E", "base0C", "base05",
                           "base03", "base08", "base0B", "base0A", "base0D", "base0E", "base0C", "base07")]
    return {
        "$schema": "https://raw.githubusercontent.com/can1357/oh-my-pi/main/packages/coding-agent/theme-schema.json",
        "name": name,
        "vars": vars_,
        "colors": c,
        "export": {"pageBg": "base00", "cardBg": "base01", "infoBg": "#" + blend(bg, b["base0A"], 0.12)},
        "terminal": {
            "background": h["base00"], "foreground": h["base05"], "chrome": h["base01"],
            "widget": "#" + blend(b["base01"], b["base02"], 0.5), "cursor": h["base05"],
            "ansi": ["#" + x for x in ansi],
        },
    }


def _on(color):
    return "#000000" if contrast(color, "000000") >= contrast(color, "ffffff") else "#ffffff"


def to_stylix_json(b, name, polarity, extra=None):
    """Same key layout as home-manager/config/stylix.json minus the `oomox` block (no repo reader).

    `extra`: the current stylix.json dict; only its `opacity` is carried over.
    """
    h = {k: "#" + v for k, v in b.items()}
    base16 = dict(b)
    base16.update(base10=b["base00"], base11=b["base00"], base12=b["base08"], base13=b["base0A"],
                  base14=b["base0B"], base15=b["base0C"], base16=b["base0D"], base17=b["base0E"])
    slug = slugify(name)
    pairs = {"mPrimary": "base0D", "mSecondary": "base0C", "mTertiary": "base0E"}
    tok = {}
    for m, k in pairs.items():
        tok[m] = h[k]
        tok["mOn" + m[1:]] = _on(b[k])
    tok.update(mSurface=h["base00"], mOnSurface=h["base05"], mSurfaceVariant=h["base01"],
               mOnSurfaceVariant=h["base04"], mOutline=h["base03"], mShadow=h["base00"],
               mError=h["base08"], mOnError=_on(b["base08"]), mHover=h["base0C"], mOnHover=_on(b["base0C"]))
    tok["terminal"] = {
        "background": h["base00"], "foreground": h["base05"], "cursor": h["base05"], "cursorText": h["base00"],
        "selectionBg": h["base02"], "selectionFg": h["base05"],
        "normal": {"black": h["base00"], "red": h["base08"], "green": h["base0B"], "yellow": h["base0A"],
                   "blue": h["base0D"], "magenta": h["base0E"], "cyan": h["base0C"], "white": h["base05"]},
        "bright": {"black": h["base03"], "red": h["base08"], "green": h["base0B"], "yellow": h["base0A"],
                   "blue": h["base0D"], "magenta": h["base0E"], "cyan": h["base0C"], "white": h["base07"]},
    }

    def ring(angle):
        return {"active": {"from": h["base0D"], "to": h["base0D"], "angle": angle},
                "inactive": {"from": h["base03"], "to": h["base00"], "angle": angle}}

    out = {
        "name": name, "author": "theme-lab", "slug": slug, "scheme": name, "description": name,
        "system": "base16", "variant": polarity, "source": "theme-lab", "polarity": polarity,
        "opacity": dict((extra or {}).get("opacity", DEFAULT_OPACITY)),
        "base16": base16,
        "dark": tok,
        "niri": {
            "focus-ring": {"enable": True, "width": 4, **ring(180)},
            "border": {"enable": False, "width": 3, **ring(45), "urgent": h["base08"]},
            "tab-indicator": {"active": {"color": h["base0D"]}, "inactive": {"color": h["base03"]}},
            "insert-hint": {"color": h["base0D"] + "80"},
            "recent-windows": {"highlight": {"active": h["base0D"], "urgent": h["base08"]}},
        },
    }
    if polarity == "light":
        # niri.nix reads only `.dark.*`; Noctalia reads whichever matches its mode.
        out["light"] = tok
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("palette")
    ap.add_argument("--name", help="theme name (default: from file)")
    ap.add_argument("--omp", help="write omp theme JSON here")
    ap.add_argument("--stylix", help="write stylix.json here")
    ap.add_argument("--install-omp", action="store_true", help=f"also copy omp theme to {OMP_THEMES_DIR}/<slug>.json")
    a = ap.parse_args()
    b, name, polarity = load_palette(a.palette)
    name = a.name or name
    slug = slugify(name)
    omp = to_omp(b, slug)
    if a.omp:
        Path(a.omp).parent.mkdir(parents=True, exist_ok=True)
        Path(a.omp).write_text(json.dumps(omp, indent=2) + "\n")
    if a.stylix:
        extra = json.loads(LIVE_STYLIX.read_text()) if LIVE_STYLIX.exists() else None
        Path(a.stylix).parent.mkdir(parents=True, exist_ok=True)
        Path(a.stylix).write_text(json.dumps(to_stylix_json(b, name, polarity, extra), indent=2) + "\n")
    if a.install_omp:
        OMP_THEMES_DIR.mkdir(parents=True, exist_ok=True)
        (OMP_THEMES_DIR / f"{slug}.json").write_text(json.dumps(omp, indent=2) + "\n")
        print(f"installed {OMP_THEMES_DIR / (slug + '.json')}")


if __name__ == "__main__":
    main()
