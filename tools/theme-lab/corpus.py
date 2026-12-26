"""Scheme corpus (tinted-theming YAML), gene extraction, gene-space vectors and anchor picking. stdlib only."""
import json
import math
import os
import random
import re
import statistics
from glob import glob

from color import *

HERE = os.path.dirname(os.path.abspath(__file__))
NUMERIC = ("bg_L", "bg_C", "fg_ratio", "acc_L", "acc_C", "spread")
HUES = ("bg_h", "acc_h")
GENE_NAMES = ("dark", "bg_L", "bg_C", "bg_h", "fg_ratio", "acc_h", "acc_L", "acc_C", "spread")
# vector() scaling ranges; replaced by corpus min/max in set_ranges() (load() does it).
RANGES = {"bg_L": (0.08, 0.99), "bg_C": (0.0, 0.08), "fg_ratio": (4.5, 16.0),
          "acc_L": (0.55, 0.90), "acc_C": (0.03, 0.25), "spread": (0.0, 1.0)}
POPULAR = ("catppuccin", "gruvbox", "nord", "tokyo", "rose-pine", "kanagawa", "everforest", "dracula",
           "solarized", "one", "github", "ayu", "material", "monokai", "tomorrow", "oceanic", "zenburn")

_KV = re.compile(r'^(system|name|variant):\s*"?(.*?)"?\s*(?:#.*)?$')
_PAL = re.compile(r'^\s+(base[0-9A-Fa-f]{2}):\s*"?#?([0-9A-Fa-f]{6})"?\s*(?:#.*)?$')


def parse_scheme(text, system):
    """Tiny line regex parser; None if any of base00..base0F is missing or malformed."""
    meta, pal = {}, {}
    for line in text.splitlines():
        if m := _PAL.match(line):
            pal[m[1][:4] + m[1][4:].upper()] = m[2].lower()
        elif m := _KV.match(line):
            meta.setdefault(m[1], m[2])
    if not all(k in pal for k in BASE16_KEYS):
        return None
    return {"system": meta.get("system", system), "name": meta.get("name", ""),
            "variant": meta.get("variant", ""), "base16": {k: pal[k] for k in BASE16_KEYS}}


def load(paths=("/tmp/tinted-schemes/base16", "/tmp/tinted-schemes/base24"), cache="out/corpus.json"):
    cache = cache if os.path.isabs(cache) else os.path.join(HERE, cache)
    if os.path.exists(cache):
        with open(cache) as f:
            recs = json.load(f)
    else:
        recs = []
        for d in paths:
            system = os.path.basename(d.rstrip("/"))
            for p in sorted(glob(os.path.join(d, "*.yaml"))):
                with open(p, encoding="utf-8") as f:
                    r = parse_scheme(f.read(), system)
                if r:
                    r["id"] = f"{system}/{os.path.basename(p)[:-5]}"
                    r["variant"] = r["variant"] or ("dark" if scheme_genes(r["base16"])["dark"] else "light")
                    recs.append({"id": r.pop("id"), **r})
        out = os.path.dirname(cache)
        os.makedirs(out, exist_ok=True)
        gi = os.path.join(out, ".gitignore")
        if not os.path.exists(gi):
            with open(gi, "w") as f:
                f.write("*\n!.gitignore\n")
        with open(cache, "w") as f:
            json.dump(recs, f)
    set_ranges(recs)
    return recs


def _accents(base16):
    return [hex_to_oklch(base16[f"base0{c}"]) for c in "89ABCDE"]


def scheme_genes(base16):
    bg_L, bg_C, bg_h = hex_to_oklch(base16["base00"])
    acc = _accents(base16)
    hs = [math.radians(a[2]) for a in acc]
    R = math.hypot(sum(map(math.cos, hs)), sum(map(math.sin, hs))) / len(hs)
    return {
        "dark": bg_L < hex_to_oklch(base16["base05"])[0],
        "bg_L": bg_L, "bg_C": bg_C, "bg_h": bg_h,
        "fg_ratio": contrast(base16["base05"], base16["base00"]),
        "acc_h": hex_to_oklch(base16["base0D"])[2],
        "acc_L": sum(a[0] for a in acc) / 7, "acc_C": sum(a[1] for a in acc) / 7,
        "spread": 1 - R,
    }


def features(base16):
    acc = _accents(base16)
    tot = sum(a[1] for a in acc) or 1e-9
    return {
        "warm_cool": sum(a[1] for a in acc if 20 <= a[2] <= 110) / tot,
        "chroma_contrast_spread": statistics.pstdev(a[1] for a in acc),  # std of accent chroma
        "comment_contrast": contrast(base16["base03"], base16["base00"]),
        "selection_step": delta_eok(base16["base00"], base16["base02"]),
    }


def set_ranges(recs):
    gs = [scheme_genes(r["base16"]) for r in recs]
    for k in NUMERIC:
        RANGES[k] = (min(g[k] for g in gs), max(g[k] for g in gs))


def vector(genes):
    v = [1.0 if genes["dark"] else 0.0]
    for k in ("bg_L", "bg_C"):
        lo, hi = RANGES[k]
        v.append((genes[k] - lo) / (hi - lo))
    w = min(1.0, genes["bg_C"] / 0.02)  # a neutral background has no meaningful hue
    v += [w * math.sin(math.radians(genes["bg_h"])), w * math.cos(math.radians(genes["bg_h"]))]
    for k in ("fg_ratio",):
        lo, hi = RANGES[k]
        v.append((genes[k] - lo) / (hi - lo))
    v += [math.sin(math.radians(genes["acc_h"])), math.cos(math.radians(genes["acc_h"]))]
    for k in ("acc_L", "acc_C", "spread"):
        lo, hi = RANGES[k]
        v.append((genes[k] - lo) / (hi - lo))
    return v


def distance(g1, g2):
    return math.dist(vector(g1), vector(g2))


def _popular(rec):
    slug = rec["id"].split("/")[1]
    return any(slug.startswith(f) or (len(f) > 4 and f in slug) for f in POPULAR)


def _sane(rec):
    b = rec["base16"]
    acc = [contrast(b[f"base0{c}"], b["base00"]) for c in "89ABCDE"]
    L = hex_to_oklch(b["base00"])[0]  # also outside the generator's bg_L range => base00 is not a real background
    return contrast(b["base05"], b["base00"]) >= 4.5 and sum(acc) / 7 >= 3 and (0.08 <= L <= 0.32 or 0.90 <= L <= 0.99)


def anchors(corpus, k=8, seed=0):
    """Farthest-point sampling from the medoid; popular families get +0.15, at least 2 light."""
    rng = random.Random(seed)
    pool = [r for r in corpus if _sane(r)]
    genes = [scheme_genes(r["base16"]) for r in pool]
    vecs = [vector(g) for g in genes]
    n = len(pool)
    bonus = [0.15 if _popular(r) else 0.0 for r in pool]
    jitter = [rng.random() * 1e-9 for _ in range(n)]
    first = min(range(n), key=lambda i: sum(math.dist(vecs[i], v) for v in vecs))
    chosen = [first]
    mind = [math.dist(vecs[first], v) for v in vecs]
    while len(chosen) < min(k, n):
        light_need = 2 - sum(not genes[i]["dark"] for i in chosen)
        need_light = light_need >= k - len(chosen)
        cand = [i for i in range(n) if i not in chosen and (not need_light or not genes[i]["dark"])]
        best = max(cand, key=lambda i: mind[i] + bonus[i] + jitter[i])
        chosen.append(best)
        mind = [min(m, math.dist(vecs[best], v)) for m, v in zip(mind, vecs)]
    return [pool[i] for i in chosen]


def _fmt(g):
    return " ".join(f"{k}={v if isinstance(v, bool) else round(v, 3)}" for k, v in g.items())


if __name__ == "__main__":
    c = load()
    print(f"corpus: {len(c)} schemes ({sum(r['system'] == 'base16' for r in c)} base16, "
          f"{sum(r['system'] == 'base24' for r in c)} base24)")
    cur = json.load(open("/home/inti/my-little-flake/home-manager/config/stylix.json"))["base16"]
    cur = {k: cur[k] for k in BASE16_KEYS}
    by = {r["id"]: r["base16"] for r in c}
    for name, p in (("gruvbox-dark-hard", by["base16/gruvbox-dark-hard"]),
                    ("catppuccin-mocha", by["base16/catppuccin-mocha"]), ("current stylix.json", cur)):
        print(f"{name}:\n  {_fmt(scheme_genes(p))}\n  {_fmt(features(p))}")
    print("anchors:")
    for r in anchors(c):
        print(f"  {r['id']:40} {_fmt(scheme_genes(r['base16']))}")
