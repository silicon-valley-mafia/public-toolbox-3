#!/usr/bin/env python3
"""Fetch font families listed in fetch/fonts.txt from github.com/google/fonts.

fonts/<family>/variable/  the upstream files as published (+ OFL.txt licence)
fonts/<family>/static/    Regular / Bold (and Italic / BoldItalic) made from the
                          variable font with fontTools, for tools that ignore
                          variable axes (python-pptx, matplotlib, old Office).
"""
import json, os, pathlib, urllib.request
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOKEN = os.environ.get("GITHUB_TOKEN", "")


def get(url):
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {TOKEN}"} if TOKEN and "api.github.com" in url else {})
    return urllib.request.urlopen(req, timeout=60).read()


report = []
for line in (ROOT / "fetch/fonts.txt").read_text().splitlines():
    src = line.split("#")[0].strip()
    if not src:
        continue
    fam = src.split("/")[-1]
    out = ROOT / "fonts" / fam
    (out / "variable").mkdir(parents=True, exist_ok=True)
    (out / "static").mkdir(parents=True, exist_ok=True)
    for item in json.loads(get(f"https://api.github.com/repos/google/fonts/contents/{src}")):
        n = item["name"]
        if n.endswith((".ttf", ".otf")) or n in ("OFL.txt", "METADATA.pb"):
            dest = (out / n) if n in ("OFL.txt", "METADATA.pb") else (out / "variable" / n)
            dest.write_bytes(get(item["download_url"]))
    for vf in sorted((out / "variable").glob("*.[ot]tf")):
        f = TTFont(vf)
        base = vf.name.split("[")[0].split(".")[0]
        italic = "Italic" in base
        family = base.replace("-Italic", "")
        if "fvar" not in f:
            (out / "static" / vf.name).write_bytes(vf.read_bytes())
            report.append(f"{fam}: {vf.name} is static, copied")
            continue
        axes = {a.axisTag: a for a in f["fvar"].axes}
        for wname, w in (("Regular", 400), ("Bold", 700)):
            loc = {t: a.defaultValue for t, a in axes.items()}
            if "wght" in axes:
                loc["wght"] = max(axes["wght"].minValue, min(axes["wght"].maxValue, w))
            if "wdth" in axes:
                loc["wdth"] = 100
            style = ("Italic" if wname == "Regular" else "BoldItalic") if italic else wname
            try:
                s = instancer.instantiateVariableFont(TTFont(vf), loc, updateFontNames=True)
            except Exception:
                s = instancer.instantiateVariableFont(TTFont(vf), loc)
            dest = out / "static" / f"{family}-{style}.ttf"
            s.save(dest)
            report.append(f"{fam}: {dest.name}")
print("\n".join(report))
pathlib.Path("fetch-report.txt").write_text("\n".join(report) + "\n")
