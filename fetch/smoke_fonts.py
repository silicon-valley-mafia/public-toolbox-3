#!/usr/bin/env python3
"""Render a line with every static font in fonts/*/static (matplotlib) - fails on a broken font."""
import pathlib, sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties

files = sorted(pathlib.Path("fonts").glob("*/static/*.ttf"))
if not files:
    sys.exit("no static fonts")
fig = plt.figure(figsize=(8, 0.4 * len(files)))
for i, f in enumerate(files):
    fig.text(0.01, 1 - (i + 0.7) / len(files), f"{f.name}: assign y = s ? b : a;  A+B=C", fontproperties=FontProperties(fname=str(f)))
fig.savefig("/tmp/fonts.png", dpi=80)
print(f"rendered {len(files)} fonts OK")
