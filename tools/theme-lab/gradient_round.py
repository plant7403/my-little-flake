"""Round 4: exaggerated relationship models (tight gradient / smooth arc / rainbow),
rendered as enlarged crops of the editor+terminal panels with the swatch strip.
Updates out/session.json so `session.py pick N` still works afterwards.
"""
import os
import subprocess

import audit
import gen
import preview
import session as S
from color import hex_to_oklch

VARIANTS = [
    ("A · E fixed — violet primary + toxic green pop", {"pop": 1.0, "pop_h": 150}),
    ("B · Tight gradient — all accents stay in the violet/blue family", {"spread": 0.12, "pop": 0, "acc_C": 0.16}),
    ("C · Smooth arc — violet → blue → cyan → toxic green", {"spread": 0.38, "pop": 0.85, "pop_h": 150, "acc_C": 0.17}),
    ("D · Full rainbow — conventional hues, no pop", {"spread": 1.0, "pop": 0, "acc_C": 0.15}),
    ("E · Neon gradient ramp — brighter, more chromatic arc", {"spread": 0.62, "pop": 1.0, "pop_h": 128, "acc_C": 0.21, "acc_L": 0.84}),
]
ACCENTS = [f"base0{c}" for c in "89ABCDE"]


def crop(png):
    top = png.with_suffix(".top.png")
    strip = png.with_suffix(".strip.png")
    out = png.with_suffix(".crop.png")
    subprocess.run(["magick", str(png), "-crop", "1600x470+0+45", "+repage", str(top)], check=True)
    subprocess.run(["magick", str(png), "-crop", "1600x20+0+982", "+repage", "-resize", "1600x36!", str(strip)], check=True)
    subprocess.run(["magick", str(top), str(strip), "-append", str(out)], check=True)
    top.unlink(missing_ok=True)
    strip.unlink(missing_ok=True)
    return out


def main():
    s = S.load()
    base = {**s["base"], "pop": 0, "pop_h": 150}
    s["round"] += 1
    d = S.os.path.join(S.HERE, "out", f"r{s['round']}")
    os.makedirs(d, exist_ok=True)
    cands = []
    for label, ov in VARIANTS:
        genes = S.clamp({**base, **ov})
        pal = gen.generate(genes)
        png = preview.render_glass_png(pal, label, os.path.join(d, f"{label[0]}.png"), width=1600, alpha=0.6)
        final = crop(__import__("pathlib").Path(png))
        hues = " ".join(f"{k[-2:]}:{round(hex_to_oklch(pal[k])[2])}" for k in ACCENTS)
        bad = [m for sev, m in audit.audit(pal) if sev != "PASS"]
        print(label, "\n  hues", hues, "\n  audit", bad or "all pass")
        cands.append({"genes": genes, "base16": pal, "label": label,
                      "png": os.path.join("tools/theme-lab", "out", f"r{s['round']}", final.name)})
    s["kind"], s["cands"] = "gradient", cands
    S.save(s)


if __name__ == "__main__":
    main()
