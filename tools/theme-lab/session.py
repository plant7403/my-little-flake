"""Taste-elicitation loop. State lives in out/session.json; every command prints what to show next.

  python session.py anchors              round 0: render well-known schemes + your current palette
  python session.py rate '{"1":"like","2":"dislike"}'   label the last round's candidates (love|like|dislike|hate); seeds `base` from your likes
  python session.py vary GENE [N]        N variants of `base` differing ONLY in GENE (default: most uncertain gene)
  python session.py try '[{...overrides}, ...]'  explicit variants over base (rendered on blurred glass)
  python session.py pick N               variant N of the last round becomes `base` (the others count as losses)
  python session.py nudge GENE STEP      move base along one gene (STEP = fraction of range, signed)
  python session.py set GENE VALUE       hard-set one gene of base (dark takes true/false)
  python session.py show                 render base alone + taste profile + nearest corpus schemes
  python session.py final NAME           audit + emit omp/stylix JSON for base into out/
"""
import json, os, sys

import audit, corpus, emit, gen, preview, taste
from color import hex_to_rgb  # noqa: F401  (keeps path check honest)

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
STATE = os.path.join(OUT, "session.json")
CURRENT = os.path.join(HERE, "..", "..", "home-manager", "config", "stylix.json")
ANCHORS = ["base16/catppuccin-mocha", "base16/gruvbox-dark-hard", "base16/nord", "base16/rose-pine",
           "base16/kanagawa", "base16/everforest-dark-hard", "base16/dracula", "base16/black-metal",
           "base16/catppuccin-latte"]


def load():
    if os.path.exists(STATE):
        return json.load(open(STATE))
    return {"obs": [], "base": dict(gen.DEFAULT_GENES), "round": 0, "cands": [], "kind": None}


def save(s):
    os.makedirs(OUT, exist_ok=True)
    json.dump(s, open(STATE, "w"), indent=1)


def clamp(genes):
    g = dict(genes)
    g["dark"] = bool(g["dark"] >= 0.5) if not isinstance(g["dark"], bool) else g["dark"]
    lo, hi = gen.BG_L_BY_POLARITY[g["dark"]]
    g["bg_L"] = min(hi, max(lo, g["bg_L"]))
    for k, (a, b) in gen.GENE_RANGES.items():
        if k not in ("bg_L", "dark"):
            g[k] = min(b, max(a, g[k]))
    return g


def render_round(s, kind, cands):
    s["round"] += 1
    s["kind"], s["cands"] = kind, cands
    d = os.path.join("out", f"r{s['round']}")
    os.makedirs(os.path.join(HERE, d), exist_ok=True)
    for i, c in enumerate(cands, 1):
        c["png"] = os.path.join("tools/theme-lab", d, f"{i}.png")
        preview.render_glass_png(c["base16"], c["label"], os.path.join(HERE, d, f"{i}.png"), width=720, alpha=0.6)
        print(i, c["label"], "->", c["png"])
    save(s)


def cand(genes, label=None, base16=None):
    p = base16 or gen.generate(genes)
    return {"genes": genes, "base16": p, "label": label or gen.describe(genes)}


def cmd_anchors(s):
    c = {r["id"]: r for r in corpus.load()}
    cur = json.load(open(CURRENT)).get("base16")  # absent while another lane rewrites stylix.json
    items = [cand(corpus.scheme_genes(cur), "current", {k: v.lower() for k, v in cur.items()})] if cur else []
    items += [cand(corpus.scheme_genes(c[i]["base16"]), c[i]["name"], c[i]["base16"]) for i in ANCHORS]
    render_round(s, "anchors", items)


def cmd_rate(s, labels):
    for k, lab in json.loads(labels).items():
        s["obs"].append({"genes": s["cands"][int(k) - 1]["genes"], "label": lab})
    p = taste.fit(s["obs"])
    s["base"] = clamp(p.mean)
    save(s)
    print("base ->", gen.describe(s["base"]), s["base"])
    print("most uncertain gene:", taste.uncertainty_dimension(p))


def cmd_vary(s, gene=None, n=4):
    p = taste.fit(s["obs"]) if s["obs"] else None
    gene = gene or taste.uncertainty_dimension(p)
    vs = taste.next_variants(p, s["base"], gene, n) if p else [gen.perturb(s["base"], gene, (i - n / 2) / n) for i in range(n)]
    render_round(s, f"vary:{gene}", [cand(s["base"], "base · " + gen.describe(s["base"]))] + [cand(clamp(v)) for v in vs])


def cmd_try(s, overrides, labels=None):
    """Round of explicit variants: JSON list of gene overrides applied over base."""
    ov = json.loads(overrides)
    render_round(s, "try", [cand(clamp({**s["base"], **o}), (labels or {}).get(str(i)) or None) for i, o in enumerate(ov, 1)])


def cmd_pick(s, n):
    n = int(n)
    win = s["cands"][n - 1]["genes"]
    s["obs"] += [{"winner_genes": win, "loser_genes": c["genes"]} for i, c in enumerate(s["cands"], 1) if i != n]
    s["base"] = win
    save(s)
    print("base ->", gen.describe(win), win)


def cmd_show(s):
    pal = gen.generate(s["base"])
    d = os.path.join(OUT, "base.png")
    preview.render_png(preview.render_svg(pal, gen.describe(s["base"])), d, width=1100)
    print("base:", gen.describe(s["base"]), s["base"], "\npng:", d, "\npalette:", pal)
    for sev, m in audit.audit(pal):
        print(sev, m)
    if s["obs"]:
        p = taste.fit(s["obs"])
        c = corpus.load()
        print("nearest schemes:", [r["id"] for r in taste.nearest(c, p, 8)])


def cmd_final(s, name):
    pal = gen.generate(s["base"])
    issues = audit.audit(pal)
    for sev, m in issues:
        print(sev, m)
    json.dump(pal, open(os.path.join(OUT, f"{name}.base16.json"), "w"), indent=1)
    json.dump(emit.to_omp(pal, name), open(os.path.join(OUT, f"{name}.omp.json"), "w"), indent=1)
    json.dump(emit.to_stylix_json(pal, name, "dark" if s["base"]["dark"] else "light"),
              open(os.path.join(OUT, f"{name}.stylix.json"), "w"), indent=1)
    print("wrote", [f for f in os.listdir(OUT) if f.startswith(name)])


if __name__ == "__main__":
    a, st = sys.argv[1:], load()
    c = a[0]
    if c == "anchors": cmd_anchors(st)
    elif c == "rate": cmd_rate(st, a[1])
    elif c == "vary": cmd_vary(st, *(a[1:2] or [None]), *(int(x) for x in a[2:3]))
    elif c == "try": cmd_try(st, a[1])
    elif c == "pick": cmd_pick(st, a[1])
    elif c == "nudge":
        st["base"] = clamp(gen.perturb(st["base"], a[1], float(a[2]))); save(st); print(st["base"])
    elif c == "set":
        v = a[2] in ("true", "True") if a[1] == "dark" else float(a[2])
        st["base"] = clamp({**st["base"], a[1]: v}); save(st); print(st["base"])
    elif c == "show": cmd_show(st)
    elif c == "final": cmd_final(st, a[1])
    else: print(__doc__)
