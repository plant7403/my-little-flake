"""Shared color math for theme-lab. stdlib only. Hex is always 'rrggbb' (no '#', lowercase)."""
import math

BASE16_KEYS = [f"base{i:02X}" for i in range(16)]  # base00..base0F, uppercase A-F (Stylix needs this)


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _gam(c):
    c = max(0.0, c)
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def rgb_to_hex(rgb):
    return "".join(f"{round(min(1.0, max(0.0, c)) * 255):02x}" for c in rgb)


def rgb_to_oklab(rgb):
    r, g, b = (_lin(c) for c in rgb)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    )


def oklab_to_rgb_unclipped(lab):
    L, a, b = lab
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return (
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    )  # linear sRGB


def hex_to_oklch(h):
    L, a, b = rgb_to_oklab(hex_to_rgb(h))
    return L, math.hypot(a, b), math.degrees(math.atan2(b, a)) % 360


def oklch_to_hex(L, C, h):
    """Gamut-map by reducing chroma (lightness and hue held)."""
    L = min(1.0, max(0.0, L))
    hr = math.radians(h)

    def lin(c):
        return oklab_to_rgb_unclipped((L, c * math.cos(hr), c * math.sin(hr)))

    def ok(rgb):
        return all(-1e-4 <= v <= 1 + 1e-4 for v in rgb)

    if not ok(lin(C)):
        lo, hi = 0.0, C
        for _ in range(24):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if ok(lin(mid)) else (lo, mid)
        C = lo
    return rgb_to_hex(tuple(_gam(v) for v in lin(C)))


def luminance(h):
    r, g, b = (_lin(c) for c in hex_to_rgb(h))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def delta_eok(a, b):
    return math.dist(rgb_to_oklab(hex_to_rgb(a)), rgb_to_oklab(hex_to_rgb(b)))


def ensure_contrast(fg, bg, minimum):
    """Keep fg hue/chroma; move lightness away from bg until `minimum` is met."""
    L, C, h = hex_to_oklch(fg)
    step = 0.005 if hex_to_oklch(bg)[0] < 0.5 else -0.005
    for _ in range(200):
        out = oklch_to_hex(L, C, h)
        if contrast(out, bg) >= minimum or not 0 <= L <= 1:
            return out
        L += step
    return out
