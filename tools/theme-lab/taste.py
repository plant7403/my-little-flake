"""Preference model over the gene space: weighted likes profile + linear Bradley-Terry/logistic score. stdlib only."""
import math
import random

from corpus import GENE_NAMES, HUES, load, scheme_genes, vector

WEIGHT = {"love": 2.0, "like": 1.0, "dislike": 1.0, "hate": 2.0}  # sample weight; sign comes from the label
POSITIVE = ("love", "like")
# contract ranges, used by next_variants; bg_L depends on polarity
RANGE = {"bg_C": (0.0, 0.08), "fg_ratio": (4.5, 16.0), "acc_L": (0.55, 0.90), "acc_C": (0.03, 0.25),
         "spread": (0.0, 1.0), "bg_h": (0.0, 360.0), "acc_h": (0.0, 360.0)}
BG_L = {True: (0.08, 0.32), False: (0.90, 0.99)}
STRONG_NEG = -2.0
UNIFORM_STD = {"lin": 1 / math.sqrt(12), "circ": 2 * math.pi / math.sqrt(12)}  # prior std per gene kind


class Profile:
    def __init__(self, mean, spread, post, w, b, n_pos):
        self.mean, self.spread, self.post, self.w, self.b, self.n_pos = mean, spread, post, w, b, n_pos

    def score(self, genes):
        return self.b + sum(a * x for a, x in zip(self.w, vector(genes)))


def score(profile, genes):
    return profile.score(genes)


def _rel_range(gene, g):
    lo, hi = BG_L[g["dark"]] if gene == "bg_L" else RANGE[gene]
    return lo, hi


def _stats(gene, items):
    """(weighted mean, std relative to the uniform-prior std) for positive-weight (genes, w) items."""
    tw = sum(w for _, w in items)
    if gene == "dark":
        m = sum(w * g["dark"] for g, w in items) / tw
        return m, math.sqrt(m * (1 - m)) / 0.5
    if gene in HUES:
        c = sum(w * math.cos(math.radians(g[gene])) for g, w in items) / tw
        s = sum(w * math.sin(math.radians(g[gene])) for g, w in items) / tw
        R = max(math.hypot(c, s), 1e-3)
        return math.degrees(math.atan2(s, c)) % 360, math.sqrt(-2 * math.log(R)) / UNIFORM_STD["circ"]
    lo, hi = _rel_range(gene, items[0][0])
    m = sum(w * g[gene] for g, w in items) / tw
    sd = math.sqrt(sum(w * (g[gene] - m) ** 2 for g, w in items) / tw)
    return m, sd / (hi - lo) / UNIFORM_STD["lin"]


def _samples(observations):
    """-> (positives [(genes, w)], logistic points [(x, y, w)], pairs [(x_win - x_lose, w)])."""
    pos, pts, pairs = [], [], []
    for o in observations:
        if "label" in o:
            w, up = WEIGHT[o["label"]], o["label"] in POSITIVE
            pts.append((vector(o["genes"]), 1.0 if up else 0.0, w))
            if up:
                pos.append((o["genes"], w))
        else:
            xw, xl = vector(o["winner_genes"]), vector(o["loser_genes"])
            pairs.append(([a - b for a, b in zip(xw, xl)], 1.0))
            pos.append((o["winner_genes"], 1.0))
    return pos, pts, pairs


def _sig(z):
    return 1 / (1 + math.exp(-max(-30.0, min(30.0, z))))


def fit(observations, steps=400, lr=0.5, l2=0.01):
    pos, pts, pairs = _samples(observations)
    dim = len(pts[0][0]) if pts else len(pairs[0][0]) if pairs else 0
    w, b = [0.0] * dim, 0.0
    tot = sum(p[2] for p in pts) + sum(p[1] for p in pairs) or 1.0
    for _ in range(steps):
        gw, gb = [0.0] * dim, 0.0
        for x, y, sw in pts:
            e = sw * (_sig(b + sum(a * c for a, c in zip(w, x))) - y)
            gb += e
            gw = [g + e * c for g, c in zip(gw, x)]
        for d, sw in pairs:  # P(win beats lose) = sig(w . d); loss -log of that
            e = sw * (_sig(sum(a * c for a, c in zip(w, d))) - 1.0)
            gw = [g + e * c for g, c in zip(gw, d)]
        w = [a - lr * (g / tot + l2 * a) for a, g in zip(w, gw)]
        b -= lr * gb / tot
    mean, spread, post = {}, {}, {}
    n = sum(wt for _, wt in pos)
    for gene in GENE_NAMES:
        if pos:
            mean[gene], spread[gene] = _stats(gene, pos)
        else:
            mean[gene], spread[gene] = None, 1.0
        post[gene] = math.sqrt((n * spread[gene] ** 2 + 1.0) / (n + 1.0))  # shrink toward the uniform prior (std 1.0)
    return Profile(mean, spread, post, w, b, n)


def nearest(corpus, profile, n=10, exclude=()):
    skip = set(exclude)
    ranked = sorted(((profile.score(scheme_genes(r["base16"])), r) for r in corpus if r["id"] not in skip),
                    key=lambda t: -t[0])
    return [r for _, r in ranked[:n]]


def uncertainty_dimension(profile):
    return max(GENE_NAMES, key=lambda g: profile.post[g])


def next_variants(profile, base_genes, gene, n=4):
    """n gene sets differing from base_genes only in `gene` (a dark flip also remaps bg_L into the other polarity's range)."""
    if gene == "dark":
        g = dict(base_genes, dark=not base_genes["dark"])
        (a, b), (c, d) = BG_L[base_genes["dark"]], BG_L[g["dark"]]
        g["bg_L"] = c + (base_genes["bg_L"] - a) / (b - a) * (d - c)
        return [g]
    if gene in HUES:
        vals = [(base_genes[gene] + 360 * i / (n + 1)) % 360 for i in range(1, n + 1)]
        cand = [dict(base_genes, **{gene: v}) for v in vals]
        keep = [g for g in cand if profile.score(g) > STRONG_NEG]
        return keep
    lo, hi = _rel_range(gene, base_genes)
    m = 3 * n
    grid = [lo + (hi - lo) * (i + 0.5) / m for i in range(m)]
    keep = [dict(base_genes, **{gene: v}) for v in grid if abs(v - base_genes[gene]) > 0.1 * (hi - lo)]
    keep = [g for g in keep if profile.score(g) > STRONG_NEG]
    if len(keep) <= n:
        return keep
    return [keep[round(i * (len(keep) - 1) / (n - 1))] for i in range(n)] if n > 1 else keep[:1]


def _selfcheck():
    corpus = load()
    gs = {r["id"]: scheme_genes(r["base16"]) for r in corpus}

    def fake_likes(g):  # warm-tinted, dark, low-chroma
        return g["dark"] and g["bg_C"] >= 0.005 and 20 <= g["bg_h"] <= 110 and g["acc_C"] <= 0.15

    yes = [r for r in corpus if fake_likes(gs[r["id"]])]
    no = [r for r in corpus if not fake_likes(gs[r["id"]])]
    rng = random.Random(1)
    liked, disliked = rng.sample(yes, 6), rng.sample(no, 6)
    obs = [{"genes": gs[r["id"]], "label": "like"} for r in liked]
    obs += [{"genes": gs[r["id"]], "label": "dislike"} for r in disliked]
    p = fit(obs)
    seen = {r["id"] for r in liked + disliked}
    top = nearest(corpus, p, n=10, exclude=seen)
    hits = sum(fake_likes(gs[r["id"]]) for r in top)
    base_rate = len(yes) / len(corpus)
    avg = lambda rs: sum(p.score(gs[r["id"]]) for r in rs) / len(rs)
    held_yes = [r for r in yes if r["id"] not in seen]
    held_no = [r for r in no if r["id"] not in seen]
    print(f"fake user: {len(yes)}/{len(corpus)} match (base rate {base_rate:.2f}); top-10 hits {hits}")
    print(f"mean score match {avg(held_yes):.2f} vs other {avg(held_no):.2f}")
    assert hits >= 5 and avg(held_yes) > avg(held_no) + 0.5, "model does not prefer the liked cluster"
    assert 20 <= p.mean["bg_h"] <= 110 and p.mean["dark"] > 0.99, p.mean
    dim = uncertainty_dimension(p)
    print("uncertain about:", dim, {k: round(v, 2) for k, v in p.post.items()})
    base = gs[liked[0]["id"]]
    for gene in ("acc_h", "bg_L", "dark", "spread"):
        vs = next_variants(p, base, gene)
        assert all(all(v[k] == base[k] for k in base if k != gene and not (gene == "dark" and k == "bg_L")) for v in vs)
        print(f"variants {gene}:", [round(v[gene], 2) if not isinstance(v[gene], bool) else v[gene] for v in vs])
    pair = fit([{"winner_genes": gs[liked[0]["id"]], "loser_genes": gs[disliked[0]["id"]]}])
    assert pair.score(gs[liked[0]["id"]]) > pair.score(gs[disliked[0]["id"]])
    print("taste self-check OK")


if __name__ == "__main__":
    _selfcheck()
