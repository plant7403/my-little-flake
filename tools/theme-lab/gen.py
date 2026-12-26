"""Gene -> base16 palette generator for theme-lab. stdlib only.

Gene semantics (see DEFAULT_GENES): dark, bg_L, bg_C, bg_h (base00), fg_ratio (WCAG of base05 on base00),
acc_h (hue of base0D), acc_L/acc_C (mean lightness/chroma target of base08..0E), spread (hue diversity 0..1).
"""
import math
import random

from color import *

DEFAULT_GENES = dict(dark=True, bg_L=0.20, bg_C=0.03, bg_h=265.0, fg_ratio=10.0,
                     acc_h=250.0, acc_L=0.75, acc_C=0.13, spread=0.85)
GENE_ORDER = ["dark", "bg_L", "bg_h", "bg_C", "acc_h", "acc_C", "spread", "acc_L", "fg_ratio"]
GENE_RANGES = dict(bg_L=(0.08, 0.99), bg_C=(0.0, 0.08), bg_h=(0.0, 360.0), fg_ratio=(4.5, 16.0),
                   acc_h=(0.0, 360.0), acc_L=(0.55, 0.90), acc_C=(0.03, 0.25), spread=(0.0, 1.0),
                   pop=(0.0, 1.0), pop_h=(0.0, 360.0))
BG_L_BY_POLARITY = {True: (0.08, 0.32), False: (0.90, 0.99)}  # GENE_RANGES["bg_L"] is the union
HUE_GENES = ("bg_h", "acc_h", "pop_h")

CONV_HUE = {"base08": 25, "base09": 55, "base0A": 95, "base0B": 145, "base0C": 195, "base0E": 320}
ACCENT_ORDER = ["base0D", "base08", "base09", "base0A", "base0B", "base0C", "base0E"]  # 0D first: others dodge it
_L_OFFSET = {"base08": -0.07, "base09": 0.02, "base0A": 0.06, "base0B": 0.02, "base0C": 0.02,
             "base0D": -0.03, "base0E": -0.03}
_MEAN_OFF = sum(_L_OFFSET.values()) / len(_L_OFFSET)
MIN_DELTA = 0.06
_CANDIDATES = sorted(((dl / 100, dh, cs) for dl in range(-20, 21, 3) for dh in range(-24, 25, 8) for cs in (1.0, 1.4, 0.65, 1.8)),
                     key=lambda c: abs(c[0]) / 0.02 + abs(c[1]) / 8 + abs(math.log(c[2])) * 6)


def _hdiff(a, b):
    return (b - a + 180) % 360 - 180


def _clamp(v, lo, hi):
    return min(hi, max(lo, v))


def _L_for_contrast(bg, C, h, target, dark):
    """OKLab L (on the far side of bg) whose color has contrast ~target on bg; extreme if unreachable."""
    lo, hi = hex_to_oklch(bg)[0], 1.0 if dark else 0.0
    if contrast(oklch_to_hex(hi, C, h), bg) <= target:
        return hi
    for _ in range(30):
        mid = (lo + hi) / 2
        if contrast(oklch_to_hex(mid, C, h), bg) < target:
            lo = mid
        else:
            hi = mid
    return hi


def generate(genes):
    g = {**DEFAULT_GENES, **genes}
    dark = g["dark"]
    sign = 1 if dark else -1
    p = {}
    p["base00"] = bg = oklch_to_hex(g["bg_L"], g["bg_C"], g["bg_h"])
    bg_L, bg_C, bg_h = hex_to_oklch(bg)[0], g["bg_C"], g["bg_h"]

    fgC = bg_C * 0.6
    fgL = _L_for_contrast(bg, fgC, bg_h, g["fg_ratio"], dark)
    p["base05"] = ensure_contrast(oklch_to_hex(fgL, fgC, bg_h), bg, min(g["fg_ratio"], 4.5))
    fgL = hex_to_oklch(p["base05"])[0]
    span = abs(fgL - bg_L)
    L01 = bg_L + sign * max(0.06 * span, 0.035)
    L02 = L01 + sign * max(0.10 * span, 0.045)
    p["base01"] = oklch_to_hex(L01, bg_C * 1.1, bg_h)
    p["base02"] = oklch_to_hex(L02, max(bg_C * 1.2, 0.025), bg_h + 0.35 * _hdiff(bg_h, g["acc_h"]))  # selection: faint accent tint

    c3 = bg_C * 0.8
    p["base03"] = ensure_contrast(oklch_to_hex(_L_for_contrast(bg, c3, bg_h, 3.4, dark), c3, bg_h), bg, 3.0)
    L3 = hex_to_oklch(p["base03"])[0]
    L7 = fgL + sign * 0.6 * (1 - fgL if dark else fgL)
    p["base07"] = oklch_to_hex(L7, bg_C * 0.4, bg_h)
    p["base04"] = oklch_to_hex((L3 + fgL) / 2, bg_C * 0.7, bg_h)
    p["base06"] = oklch_to_hex((fgL + L7) / 2, bg_C * 0.5, bg_h)

    k = 0.15 + 0.85 * g["spread"]  # even at spread 0, accents keep a ~+-20 degree fan so roles stay apart
    desired = {r: g["acc_h"] + k * _hdiff(g["acc_h"], g["acc_h"] if r == "base0D" else CONV_HUE[r]) for r in ACCENT_ORDER}
    pop_role = min((r for r in ACCENT_ORDER if r != "base0D"), key=lambda r: abs(_hdiff(desired[r], g.get("pop_h", 140)))) if g.get("pop", 0) > 0 else None
    order = ["base0D"] + ([pop_role] if pop_role else []) + [r for r in ACCENT_ORDER if r not in ("base0D", pop_role)]
    placed = [p["base05"]]
    for role in order:
        h0 = g.get("pop_h", 140) if role == pop_role else desired[role]
        L0 = g["acc_L"] + sign * (_L_OFFSET[role] - _MEAN_OFF) + (sign * 0.05 * g["pop"] if role == pop_role else 0)
        C0 = g["acc_C"] * (1 + 1.4 * g["pop"] if role == pop_role else 1)
        hexes = None
        best = (-1, None)
        for dl, dh, cs in ([(0, 0, 1.0)] if role == pop_role else [(0, 0, 1.0)] + _CANDIDATES):
            if role == "base0D" and dh:
                continue
            c = ensure_contrast(oklch_to_hex(L0 + dl, C0 * cs, h0 + dh), bg, 4.5)
            d = min(delta_eok(c, o) for o in placed)
            if d >= MIN_DELTA:
                best = (d, c)
                break
            if d > best[0]:
                best = (d, c)
        p[role] = best[1]
        placed.append(best[1])

    L9, C9, h9 = hex_to_oklch(p["base09"])
    p["base0F"] = ensure_contrast(oklch_to_hex(L9 - sign * 0.06, C9 * 0.55, h9 - 8), bg, 4.5)
    return {key: p[key] for key in BASE16_KEYS}


def perturb(genes, name, step):
    """Move one gene by `step` x its range width (hue: x360; dark: toggles). Clamped; hue wraps."""
    g = dict(genes)
    if name == "dark":
        lo, hi = BG_L_BY_POLARITY[g["dark"]]
        frac = (g["bg_L"] - lo) / (hi - lo)
        g["dark"] = not g["dark"]
        lo, hi = BG_L_BY_POLARITY[g["dark"]]
        g["bg_L"] = lo + frac * (hi - lo)
        return g
    lo, hi = BG_L_BY_POLARITY[g["dark"]] if name == "bg_L" else GENE_RANGES[name]
    v = g[name] + step * (hi - lo)
    g[name] = v % 360 if name in HUE_GENES else _clamp(v, lo, hi)
    return g


_HUE_NAMES = [(20, "rose"), (45, "red"), (70, "orange"), (105, "yellow"), (135, "lime"), (165, "green"),
              (195, "teal"), (225, "cyan"), (265, "blue"), (295, "indigo"), (335, "violet"), (350, "magenta")]


def _hue_name(h):
    h %= 360
    return next((n for top, n in _HUE_NAMES if h < top), "rose")


def describe(genes):
    g = {**DEFAULT_GENES, **genes}
    parts = ["dark" if g["dark"] else "light"]
    parts.append("neutral" if g["bg_C"] < 0.012 else f"{_hue_name(g['bg_h'])}-tinted")
    parts.append("muted" if g["acc_C"] < 0.07 else "vivid" if g["acc_C"] >= 0.16 else "balanced")
    parts.append("cool accents" if 150 <= g["acc_h"] % 360 < 300 else "warm accents")
    s = g["spread"]
    parts.append("monochrome" if s < 0.2 else "analogous" if s < 0.5 else "varied" if s < 0.8 else "rainbow")
    if g.get("pop", 0) > 0.3:
        parts.append(f"with toxic {_hue_name(g.get('pop_h', 140))} pop")
    if g["fg_ratio"] >= 12:
        parts.append("high contrast")
    elif g["fg_ratio"] < 7:
        parts.append("soft contrast")
    return ", ".join(parts)


def random_genes(rng):
    dark = rng.random() < 0.65
    lo, hi = BG_L_BY_POLARITY[dark]
    g = {n: rng.uniform(*GENE_RANGES[n]) for n in GENE_RANGES if n not in ("pop", "pop_h")}
    return {**g, "dark": dark, "bg_L": rng.uniform(lo, hi)}


def check(p):
    bg = p["base00"]
    assert contrast(p["base05"], bg) >= 4.5, ("base05", contrast(p["base05"], bg))
    assert contrast(p["base03"], bg) >= 3.0, ("base03", contrast(p["base03"], bg))
    for k in ["base08", "base09", "base0A", "base0B", "base0C", "base0D", "base0E", "base0F"]:
        assert contrast(p[k], bg) >= 4.5, (k, contrast(p[k], bg))
    assert delta_eok(p["base00"], p["base01"]) > 0.02 and delta_eok(p["base01"], p["base02"]) > 0.02
    assert delta_eok(p["base08"], p["base0B"]) > 0.03


if __name__ == "__main__":
    rng = random.Random(7)
    sets = [DEFAULT_GENES] + [random_genes(rng) for _ in range(5)]
    sets.append(perturb(DEFAULT_GENES, "dark", 0))
    for g in sets:
        p = generate(g)
        check(p)
        print(describe(g))
        print("  " + " ".join(p[k] for k in BASE16_KEYS))
        print(f"  fg_ratio want {g['fg_ratio']:.1f} got {contrast(p['base05'], p['base00']):.1f};"
              f" min accent delta {min(delta_eok(p[a], p[b]) for a in BASE16_KEYS[8:15] for b in BASE16_KEYS[8:15] if a < b):.3f}")
    print("ok")
