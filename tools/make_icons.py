#!/usr/bin/env python3
"""Builds fonts/AppIcons.ttf and ui/icons.gd from fonts/AppIcons.txt (run from app/).
Uses ~/.config/plasmallm/tools/nerd-icon-subset.py (fails on a name the font lacks).
SOURCE: a Propo Nerd Font, so icons keep their own widths."""
import os, re, subprocess, sys
SRC = os.environ.get("NERD_FONT", "/usr/share/fonts/TTF/MesloLGLNerdFontPropo-Regular.ttf")
TOOL = os.path.expanduser("~/.config/plasmallm/tools/nerd-icon-subset.py")
rows = [l.split() for l in open("fonts/AppIcons.txt") if l.strip() and not l.startswith("#")]
out = subprocess.run([sys.executable, "-I", TOOL, SRC, "fonts/AppIcons.ttf"] + [r[1] for r in rows], capture_output=True, text=True)
if out.returncode != 0:
    sys.exit(out.stderr)
ink = {}
for line in out.stdout.splitlines():
    m = re.match(r"(\S+)\s+U\+([0-9A-F]+)\s+ink x ([-\d.]+)\.\.([-\d.]+) y ([-\d.]+)\.\.([-\d.]+) em", line)
    if m:
        ink[m.group(1)] = (int(m.group(2), 16),) + tuple(float(m.group(i)) for i in range(3, 7))
lines = ["# Made by tools/make_icons.py from fonts/AppIcons.txt: don't edit by hand.",
         "# key: [codepoint, ink x min, x max, y min, y max] (em; y up from the baseline), to centre each icon.",
         "extends RefCounted", "", "const ICONS := {"]
for key, name in rows:
    cp, x0, x1, y0, y1 = ink[name]
    lines.append('\t"%s": [0x%X, %.3f, %.3f, %.3f, %.3f],' % (key, cp, x0, x1, y0, y1))
lines.append("}")
open("ui/icons.gd", "w").write("\n".join(lines) + "\n")
print(out.stdout.splitlines()[-1], "+ ui/icons.gd")
