"""Round 5: A+E hybrid, then three clearly separated depths of the same relationship."""
import os
import subprocess
from pathlib import Path

import audit
import gen
import preview
import session as S
from color import hex_to_oklch
from gradient_round import crop

VARIANTS = [
    ("A · Hybrid (A+E midpoint)", {}),
    ("B · Deeper — darker, more saturated violet glass", {"bg_L": 0.10, "bg_C": 0.06, "acc_C": 0.19}),
    ("C · Lighter veil — airier background, paler text ramp", {"bg_L": 0.27, "bg_C": 0.025, "fg_ratio": 10}),
    ("D · Purer black-violet — achromatic ground", {"bg_L": 0.13, "bg_C": 0.005}),
]
ACCENTS = [f"base0{c}" for c in "89ABCDE"]


def main():
    s = S.load()
    base = dict(s["base"])
    s["round"] += 1
    d = S.os.path.join(S.HERE, "out", f"r{s['round']}")
    os.makedirs(d, exist_ok=True)
    cands = []
    for label, ov in VARIANTS:
        genes = S.clamp({**base, **ov})
        pal = gen.generate(genes)
        png = preview.render_glass_png(pal, label, os.path.join(d, f"{label[0]}.png"), width=1600, alpha=0.6)
        final = crop(Path(png))
        hues = " ".join(f"{k[-2:]}:{round(hex_to_oklch(pal[k])[2])}" for k in ACCENTS)
        bad = [m for sev, m in audit.audit(pal) if sev != "PASS"]
        print(label, "\n  hues", hues, "\n  audit", bad or "all pass")
        cands.append({"genes": genes, "base16": pal, "label": label,
                      "png": os.path.join("tools/theme-lab", "out", f"r{s['round']}", final.name)})
    s["kind"], s["cands"] = "depth", cands
    S.save(s)


if __name__ == "__main__":
    main()
