"""Nix postPatch helper: insert argparse fast-path before `import gi` in deskmat.

Upstream deskmat imports Gtk/Typelibs at module top level, so even
`deskmat --help` pays the full GTK import (~2s in the Nix wrapper).
The inserted block answers -h/--help/-v/--version with an identical
ArgumentParser and exits before any `gi` import. Normal launches are
unaffected (no help/version flag -> falls through to `import gi`).
"""

import sys

path = sys.argv[1]
with open(path) as f:
    src = f.read()

anchor = "import gi\n"
assert src.count(anchor) == 1, "expected exactly one 'import gi' line"

fast_path = '''# Nix postPatch: answer --help/--version without importing GTK.
if any(a in ("-h", "--help", "-v", "--version") for a in sys.argv[1:]):
    import argparse as _deskmat_ap
    _deskmat_parser = _deskmat_ap.ArgumentParser(
        prog="deskmat",
        description="Wayland cheat sheet overlay with tldr integration",
    )
    _deskmat_parser.add_argument(
        "-c", "--config",
        help="Path to config YAML file (default: ~/.config/deskmat/config.yaml)",
    )
    _deskmat_parser.add_argument(
        "-v", "--version",
        action="version",
        version=f"deskmat {__version__}",
    )
    _deskmat_parser.parse_args()
    sys.exit(0)

'''

src = src.replace(anchor, fast_path + anchor)
with open(path, "w") as f:
    f.write(src)
print("fast-help fast path inserted")
