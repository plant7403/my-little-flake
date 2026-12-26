"""Palette -> mockup SVG/PNG previews for theme-lab. stdlib + ImageMagick (`magick`)."""
import base64
import re
import subprocess
from functools import lru_cache
from html import escape
from pathlib import Path

from color import *

W, H = 1200, 760
FONT = "JetBrains Mono, JetBrainsMono Nerd Font Mono, monospace"
FS, CW, LH = 12, 7.2, 15  # code font size, advance width (0.6em), line height

KEYWORDS = set("use pub struct impl fn let if return mut self as in for while match else mod const static enum trait where".split())
TYPES = set("u8 u16 u32 u64 usize i32 i64 f32 f64 bool str char".split())
TOKEN = re.compile(r'(?P<com>//.*)|(?P<str>"[^"]*")|(?P<num>0x[0-9A-Fa-f_]+|\d[\d_]*)|(?P<id>[A-Za-z_]\w*)'
                   r'|(?P<pun>::|[(){}\[\];,.:])|(?P<op>->|&&|[&|*+\-/=<>!?]+)|(?P<ws>\s+)')
CODE = """use std::collections::HashMap;

/// Resolve a palette slot to packed RGB.
pub struct Theme {
    name: String,
    slots: HashMap<u8, u32>,
}

impl Theme {
    pub fn pick(&self, id: u8) -> Option<u32> {
        let raw = self.slots.get(&id)?;
        if *raw > 0xFFFFFF {
            return None; // out of gamut
        }
        let count: usize = "16";
        Some(raw & 0x00FF_FFFF)
    }
}""".split("\n")
CUR_LINE, SEL, SQUIG = 10, (10, 18, 37), (14, 27, 31)  # current line; selection (line, col0, col1); squiggle


def mix(a, b, t):
    ra, rb = hex_to_rgb(a), hex_to_rgb(b)
    return rgb_to_hex(tuple(x + (y - x) * t for x, y in zip(ra, rb)))


def render_svg(base16, title="", alpha=None):
    P = base16
    c = lambda n: "#" + P[f"base{n}"]
    bg, bg1, bg2 = c("00"), c("01"), c("02")
    glassy = {bg, bg1}  # fills that turn translucent in glass mode

    def tint(color, t):
        v = "#" + mix(P["base00"], color.lstrip("#"), t)
        glassy.add(v)
        return v

    on = lambda color: max((c("00"), c("07")), key=lambda x: contrast(x.lstrip("#"), color.lstrip("#")))
    out = []
    add = out.append

    def T(x, y, s, fill, size=FS, bold=False, anchor="start", extra=""):
        w = ' font-weight="bold"' if bold else ""
        a = f' text-anchor="{anchor}"' if anchor != "start" else ""
        add(f'<text x="{x:.1f}" y="{y:.1f}" fill="{fill}" font-size="{size}"{w}{a}{extra} xml:space="preserve">{escape(s, quote=False)}</text>')

    def R(x, y, w, h, fill, rx=0, stroke=None, sw=1, extra="", solid=False):
        s = f' stroke="{stroke}" stroke-width="{sw}"' if stroke else ""
        o = f' fill-opacity="{alpha}"' if alpha is not None and not solid and fill in glassy else ""
        add(f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}"{o}{s}{extra}/>')

    def segs(x, y, parts, size=FS):  # parts: [(text, color)], monospace advance
        for s, col in parts:
            if s.strip():
                T(x, y, s, col, size)
            x += len(s) * size * 0.6

    def pill(x, y, label, fill, h=16):
        w = len(label) * 6.6 + 12
        R(x, y, w, h, fill, rx=h / 2)
        T(x + 6, y + 11.5, label, on(fill), 11, bold=True)
        return w

    def panel(i, x, y, w, h, header=None):
        add(f'<clipPath id="p{i}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8"/></clipPath>')
        R(x, y, w, h, bg, rx=8, stroke=bg2)
        add(f'<g clip-path="url(#p{i})">')
        if header:
            R(x, y, w, 24, bg1)
            for k, d in enumerate(("08", "0A", "0B")):
                add(f'<circle cx="{x + 14 + k * 14}" cy="{y + 12}" r="4" fill="{c(d)}"/>')
            T(x + w / 2, y + 16, header, c("04"), 11, anchor="middle")

    add(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="{FONT}" font-size="{FS}">')
    if alpha is None:
        R(0, 0, W, H, bg1)
    else:
        add(f'<image x="0" y="0" width="{W}" height="{H}" href="data:image/png;base64,{_wallpaper_b64()}"/>')
    T(24, 24, title, c("05"), 14, bold=True)
    T(W - 24, 24, "palette preview", c("03"), 11, anchor="end")

    # (1) editor ---------------------------------------------------------------
    x0, y0, pw, ph = 20, 38, 570, 340
    panel(1, x0, y0, pw, ph)
    R(x0, y0, pw, 26, bg1)
    for i, (name, active, w) in enumerate([("theme.rs", 1, 104), ("main.rs", 0, 92), ("Cargo.toml", 0, 108)]):
        tx = x0 + [0, 104, 196][i]
        if active:
            R(tx, y0, w, 26, bg)
            R(tx, y0, w, 2, c("0D"))
        T(tx + 12, y0 + 17, name, c("05") if active else c("03"), 12)
        T(tx + w - 16, y0 + 17, "x", c("03"), 11)
    gut, top = 40, y0 + 26 + 6
    for i, line in enumerate(CODE):
        by = top + i * LH + 11  # baseline
        if i == CUR_LINE:
            R(x0, by - 11.5, pw, LH, bg1)
        if i == SEL[0]:
            R(x0 + gut + SEL[1] * CW, by - 11.5, (SEL[2] - SEL[1]) * CW, LH, bg2)
        T(x0 + gut - 10, by, str(i + 1), c("05") if i == CUR_LINE else c("03"), 11, anchor="end")
        if i in (14, 15):
            R(x0 + gut - 4, by - 11, 2, LH - 1, c("0A") if i == 14 else c("0B"))
        for m in TOKEN.finditer(line):
            k, s = m.lastgroup, m.group()
            if k == "ws":
                continue
            nxt = line[m.end():m.end() + 1]
            col = {"com": "03", "str": "0B", "num": "09", "pun": "04", "op": "05"}.get(k)
            if k == "id":
                col = "0E" if s in KEYWORDS else "0A" if s in TYPES or s[0].isupper() else "0D" if nxt == "(" else "05"
            T(x0 + gut + m.start() * CW, by, s, c(col))
        if i == SQUIG[0]:
            sx, sy = x0 + gut + SQUIG[1] * CW, by + 3
            pts = " ".join(f"{sx + k * 2:.0f},{sy + (1.5 if k % 2 else 0)}" for k in range(int((SQUIG[2] - SQUIG[1]) * CW / 2) + 1))
            add(f'<polyline points="{pts}" fill="none" stroke="{c("08")}" stroke-width="1.2"/>')
    px, py = x0 + 330, top + 14 * LH - 6
    R(px, py, 225, 50, bg1, rx=4, stroke=bg2)
    R(px, py, 3, 50, c("08"))
    T(px + 12, py + 17, "error[E0308]", c("08"), 11, bold=True)
    T(px + 12, py + 31, "mismatched types", c("05"), 11)
    T(px + 12, py + 44, "expected `usize`, found `&str`", c("04"), 11)
    sy = y0 + ph - 20
    R(x0, sy, pw, 20, bg1)
    T(x0 + 10, sy + 14, "main", c("0D"), 11, bold=True)
    wx = x0 + 60
    wx += pill(wx, sy + 2, "1 error", c("08"), 16) + 6
    pill(wx, sy + 2, "1 warning", c("0A"), 16)
    T(x0 + pw - 10, sy + 14, "Rust   Ln 11, Col 38   UTF-8", c("04"), 11, anchor="end")
    add("</g>")

    # (2) terminal -------------------------------------------------------------
    x0 = 610
    panel(2, x0, y0, pw, ph, "inti@stellar: ~/my-little-flake")
    prompt = lambda cmd: [("inti@stellar ", c("0B")), ("~/my-little-flake ", c("0D")), ("$ ", c("05")), (cmd, c("05"))]
    rows = [
        (prompt("ls -l"), None),
        ([("drwxr-xr-x  4 inti users 4.0K ", c("04")), ("hosts/", c("0D"))], None),
        ([("-rwxr-xr-x  1 inti users  812 ", c("04")), ("rebuild.sh", c("0B"))], None),
        ([("lrwxrwxrwx  1 inti users   48 ", c("04")), ("result", c("0C")), (" -> /nix/store/x7f2k-system", c("05"))], None),
        ([("-rw-r--r--  1 inti users  14K ", c("04")), ("flake.nix", c("05"))], None),
        (prompt("git status -s"), None),
        ([(" M ", c("08")), ("home-manager/niri.nix", c("05"))], None),
        ([("A  ", c("0B")), ("tools/theme-lab/gen.py", c("05"))], None),
        ([("?? ", c("08")), ("tools/theme-lab/out/", c("05"))], None),
        (prompt("git diff"), None),
        ([("@@ -12,4 +12,5 @@ layout {", c("0C"))], None),
        ([("     center-focused-column ", c("04")), ('"never"', c("0B")), (";", c("04"))], None),
        ([("-    gaps ", c("08")), ("8", c("08")), (";", c("08"))], c("08")),
        ([("+    gaps ", c("0B")), ("12", c("0B")), (";", c("0B"))], c("0B")),
        ([("+    focus-ring { on; }", c("0B"))], c("0B")),
    ]
    ty = y0 + 24 + 6
    for i, (parts, hl) in enumerate(rows):
        if hl:
            R(x0, ty + i * LH, pw, LH, tint(hl, 0.16))
        segs(x0 + 12, ty + i * LH + 11, parts)
    by = ty + len(rows) * LH + 4
    for k, (lab, pct) in enumerate([("CPU", 42), ("MEM", 71), ("GPU", 93)]):
        yy = by + k * LH
        col = c("0B") if pct < 60 else c("0A") if pct < 85 else c("08")
        T(x0 + 12, yy + 11, lab, c("04"))
        n, bx = 40, x0 + 12 + 4 * CW
        for b in range(n):
            f = b / n
            fill = c("0B") if f < 0.6 else c("0A") if f < 0.85 else c("08")
            R(bx + b * 7, yy + 3, 5, 9, fill if b < pct * n / 100 else bg2, rx=1)
        T(bx + n * 7 + 8, yy + 11, f"{pct}%", col, bold=True)
    segs(x0 + 12, by + 3 * LH + 15, prompt(""))
    R(x0 + 12 + 34 * CW, by + 3 * LH + 4, CW, 14, c("05"))
    add("</g>")

    # (3) UI chrome -------------------------------------------------------------
    x0, y1 = 20, 390
    panel(3, x0, y1, pw, ph, "Settings")
    R(x0, y1 + 24, 140, ph - 24, bg1)
    for i, name in enumerate(["Files", "Search", "Source", "Themes", "Network"]):
        ry = y1 + 36 + i * 30
        if i == 3:
            R(x0 + 6, ry, 128, 26, bg2, rx=5)
            R(x0 + 6, ry + 5, 3, 16, c("0D"), rx=1.5)
        R(x0 + 18, ry + 7, 12, 12, "none", rx=3, stroke=c("06") if i == 3 else c("04"), sw=1.5)
        T(x0 + 40, ry + 17, name, c("06") if i == 3 else c("04"), 12, bold=i == 3)
    mx = x0 + 160
    T(mx, y1 + 52, "Themes", c("07"), 18, bold=True)
    T(mx, y1 + 70, "Pick a palette and apply it everywhere.", c("04"), 11)
    T(mx, y1 + 98, "Palette file", c("04"), 11)
    R(mx - 2, y1 + 104, 344, 32, "none", rx=7, stroke=c("0D"), sw=1, extra=' stroke-opacity="0.35"')
    R(mx, y1 + 106, 340, 28, bg1, rx=6, stroke=c("0D"), sw=2)
    T(mx + 10, y1 + 124, "stylix.json", c("05"))
    R(mx + 10 + 11 * CW + 1, y1 + 112, 1.5, 16, c("05"))
    R(mx, y1 + 150, 96, 30, c("0D"), rx=6)
    T(mx + 48, y1 + 169, "Apply", on(c("0D")), 12, bold=True, anchor="middle")
    R(mx + 108, y1 + 150, 96, 30, bg1, rx=6, stroke=c("03"))
    T(mx + 156, y1 + 169, "Cancel", c("05"), 12, anchor="middle")
    T(mx + 222, y1 + 169, "View documentation", c("0D"), 12)
    add(f'<rect x="{mx + 222}" y="{y1 + 172}" width="{18 * CW:.1f}" height="1" fill="{c("0D")}"/>')
    for i, (lab, d, msg) in enumerate([("OK", "0B", "Palette applied to 6 apps"),
                                       ("WARN", "0A", "Low contrast on base03"),
                                       ("ERR", "08", "Failed to reload niri")]):
        ty2 = y1 + 200 + i * 42
        R(mx, ty2, 396, 34, tint(c(d), 0.14), rx=6, stroke=tint(c(d), 0.4))
        R(mx, ty2 + 5, 3, 24, c(d), rx=1.5)
        pill(mx + 14, ty2 + 9, lab, c(d))
        T(mx + 14 + len(lab) * 6.6 + 24, ty2 + 21, msg, c("05"))
    add("</g>")

    # (4) agent TUI ------------------------------------------------------------
    x0 = 610
    panel(4, x0, y1, pw, ph, "agent")
    iy = y1 + 34
    R(x0 + 10, iy, pw - 20, 46, bg1)
    R(x0 + 10, iy, 3, 46, c("0E"))
    T(x0 + 24, iy + 18, "make the sidebar contrast higher and fix the lint", c("06"))
    T(x0 + 24, iy + 34, "errors in the settings panel.", c("06"))
    iy += 46 + 22
    T(x0 + 14, iy, "Plan", c("0D"), 14, bold=True)
    iy += 20
    R(x0 + 14 + 13 * CW - 2, iy - 11, 6 * CW + 4, 15, tint(c("0B"), 0.14), rx=3)
    segs(x0 + 14, iy, [("I will raise ", c("05")), ("base02", c("0B")), (" and re-run the ", c("05")), ("self-check", c("0D")), (".", c("05"))])
    add(f'<rect x="{x0 + 14 + 35 * CW:.1f}" y="{iy + 3}" width="{10 * CW:.1f}" height="1" fill="{c("0D")}"/>')
    iy += LH + 2
    for item in ("selection steps toward the foreground", "comments keep 3:1 contrast"):
        T(x0 + 20, iy, "\u2022", c("0E"))
        T(x0 + 36, iy, item, c("05"))
        iy += LH
    iy += 8
    for d, lab, cmd, res in [("0B", "ok", "bash  python gen.py", "6 palettes, all bars met"),
                             ("0A", "...", "edit  preview.py", "writing 214 lines"),
                             ("08", "err", "read  missing.rs", "ENOENT: no such file or directory")]:
        R(x0 + 10, iy, pw - 20, 36, tint(c(d), 0.13), rx=4)
        R(x0 + 10, iy, 3, 36, c(d))
        T(x0 + 24, iy + 15, lab, c(d), 12, bold=True)
        T(x0 + 24 + 5 * CW, iy + 15, cmd, c("05"))
        T(x0 + 24, iy + 30, res, c("04"), 11)
        iy += 42
    R(x0 + 10, y1 + ph - 34, pw - 20, 24, bg1, rx=4, stroke=c("0D"))
    T(x0 + 20, y1 + ph - 18, "ask anything...", c("03"))
    add("</g>")

    # palette strip ---------------------------------------------------------------
    sw = (W - 40) / 16
    for i in range(16):
        R(20 + i * sw, 738, sw - 3, 14, c(f"{i:02X}"), rx=2, solid=True)
    add("</svg>")
    return "\n".join(out)


def render_png(svg_text, path, width=1200):
    png = Path(path)
    svg = png.with_suffix(".svg")
    svg.write_text(svg_text)
    subprocess.run(["magick", "-density", f"{96 * width / W:.1f}", "-background", "none", str(svg), str(png)], check=True)
    return str(png)


def contact_sheet(items, path, cols=2):
    """items: [(label, base16)]. Renders each at 600px wide, tiles with labels via montage."""
    path = Path(path)
    args = ["magick", "montage", "-background", "#1b1b1b", "-fill", "#e0e0e0", "-pointsize", "16"]
    for i, (label, pal) in enumerate(items):
        png = render_png(render_svg(pal, label), path.with_name(f"{path.stem}-{i}.png"), 600)
        args += ["-label", label, png]
    subprocess.run(args + ["-tile", f"{cols}x", "-geometry", "+8+8", str(path)], check=True)
    return str(path)


@lru_cache(maxsize=1)
def _wallpaper_b64():
    """Deterministic dark blurred wallpaper (violet/blue/teal/magenta blobs), independent of the palette."""
    blobs = [("#4a24b0", 250, 200, 330), ("#14609e", 900, 150, 300), ("#0f8f86", 350, 650, 320),
             ("#a02a7c", 950, 620, 330), ("#2f3aa8", 620, 390, 240)]
    cmd = ["magick", "-size", f"{W}x{H}", "xc:#07050e"]
    for col, x, y, r in blobs:
        cmd += ["-fill", col, "-draw", f"circle {x},{y} {x + r},{y}"]
    png = subprocess.run(cmd + ["-blur", "0x80", "png:-"], check=True, capture_output=True).stdout
    return base64.b64encode(png).decode()


def render_glass_png(base16, title, path, width=720, alpha=0.6):
    """Mockup over a blurred wallpaper; base00/base01 (and tinted) fills at `alpha`, text/accents opaque."""
    return render_png(render_svg(base16, title, alpha=alpha), path, width)


if __name__ == "__main__":
    from gen import DEFAULT_GENES, describe, generate
    Path("out").mkdir(exist_ok=True)
    print(render_glass_png(generate(DEFAULT_GENES), "glass: " + describe(DEFAULT_GENES), "out/glass.png", 1200))
