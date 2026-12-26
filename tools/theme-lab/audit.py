"""Universality audit of a base16 palette across app surfaces.

python audit.py <palette.json|scheme.yaml> [-v]   (exit 1 on any FAIL)
"""
import itertools
import sys

from color import *
from color import _gam, _lin
from emit import blend, load_palette, to_omp

ACCENTS = [f"base0{c}" for c in "89ABCDE"]
RANK = {"PASS": 0, "WARN": 1, "FAIL": 2}
# Machado et al. 2009, severity 1.0, applied in linear sRGB
DEUTAN = ((0.367322, 0.860646, -0.227968), (0.280085, 0.672501, 0.047413), (-0.011820, 0.042940, 0.968881))


def deutan(h):
    lin = [_lin(c) for c in hex_to_rgb(h)]
    return rgb_to_hex(tuple(_gam(sum(m * v for m, v in zip(row, lin))) for row in DEUTAN))


def audit(b):
    """-> [(severity, message)]; one entry per check group, worst severity of its members."""
    out = []

    def group(label, items, warn_min, fail_min, fmt="{:.2f}"):
        """items: [(name, value)]; value < warn_min WARN, < fail_min FAIL."""
        bad = [(n, v) for n, v in items if v < warn_min]
        if not bad:
            out.append(("PASS", f"{label}: min {fmt.format(min(v for _, v in items))}"))
            return
        sev = "FAIL" if any(v < fail_min for _, v in bad) else "WARN"
        out.append((sev, f"{label} (need >= {warn_min}): " + ", ".join(f"{n} {fmt.format(v)}" for n, v in bad)))

    bg, b1, b2 = b["base00"], b["base01"], b["base02"]
    group("fg text on base00 (05/06/07)", [(k, contrast(b[k], bg)) for k in ("base05", "base06", "base07")], 7, 4.5)
    group("base04 on base00", [("base04", contrast(b["base04"], bg))], 4.5, 3)
    group("base03 (comments) on base00", [("base03", contrast(b["base03"], bg))], 3, 2)
    group("accents on base00", [(k, contrast(b[k], bg)) for k in ACCENTS], 4.5, 3)
    group("accents on base01", [(k, contrast(b[k], b1)) for k in ACCENTS], 4.0, 3)
    group("accents on base02", [(k, contrast(b[k], b2)) for k in ACCENTS], 3.0, 2)
    group("base05 on base02 (selection)", [("base05", contrast(b["base05"], b2))], 4.5, 3)
    group("base02 vs base00 deltaEOK", [("base02", delta_eok(b2, bg))], 0.04, 0.02, "{:.3f}")
    group("base01 vs base00 deltaEOK", [("base01", delta_eok(b1, bg))], 0.02, 0.01, "{:.3f}")
    group("accent pairs deltaEOK (ANSI distinguishable)",
          [(f"{x[4:]}/{y[4:]}", delta_eok(b[x], b[y])) for x, y in itertools.combinations(ACCENTS, 2)], 0.05, 0.02, "{:.3f}")
    group("accents vs base05 deltaEOK", [(k, delta_eok(b[k], b["base05"])) for k in ACCENTS], 0.05, 0.02, "{:.3f}")

    d = delta_eok(deutan(b["base08"]), deutan(b["base0B"]))
    out.append(("PASS" if d >= 0.05 else "WARN",
                f"red/green under deuteranopia deltaEOK {d:.3f}" + ("" if d >= 0.05 else " (< 0.05): diff +/- need non-color cues")))

    group("base05 on diff tints (base00 + 15% base08/base0B)",
          [(k, contrast(b["base05"], blend(bg, b[k], 0.15))) for k in ("base08", "base0B")], 7, 4.5)

    ansi = [x.lstrip("#") for x in to_omp(b, "audit")["terminal"]["ansi"]]
    # Tern lifts ANSI to >= 3:1 (black/white fills 0 and 15 exempt there); 7/15 are fg-like so held to 4.5
    group("omp terminal.ansi on background (Tern floor 3:1)",
          [(f"ansi{i}", contrast(c, bg)) for i, c in enumerate(ansi) if i not in (0, 7, 15)], 3, 2)
    group("omp terminal.ansi white (7/15) on background", [(f"ansi{i}", contrast(ansi[i], bg)) for i in (7, 15)], 4.5, 3)
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    if not args:
        sys.exit(__doc__)
    b, name, polarity = load_palette(args[0])
    res = audit(b)
    print(f"{name} ({polarity})")
    for sev, msg in res:
        if sev != "PASS" or "-v" in sys.argv:
            print(f"  {sev:4}  {msg}")
    worst = max((RANK[s] for s, _ in res), default=0)
    counts = {s: sum(1 for x, _ in res if x == s) for s in RANK}
    print(f"{('PASS', 'WARN', 'FAIL')[worst]}: {counts['PASS']} pass, {counts['WARN']} warn, {counts['FAIL']} fail")
    sys.exit(1 if worst == 2 else 0)


if __name__ == "__main__":
    main()
