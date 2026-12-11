#!/usr/bin/env python3
"""Fetch font families listed in fetch/fonts.txt.

Line formats:
  ofl/<family>        a folder of github.com/google/fonts
  liberation          Liberation Sans / Serif / Mono, latest release of github.com/liberationfonts/liberation-fonts

fonts/<family>/variable/  the upstream files as published (Google Fonts)
fonts/<family>/static/    Regular / Bold (and Italic / BoldItalic) made from the
                          variable font with fontTools (python-pptx, matplotlib, old Office);
                          static upstream files are copied as they are
fonts/<family>/OFL.txt    the licence; a family is SKIPPED unless its licence file is
                          there and really is the SIL Open Font License or Apache 2.0

A family whose folder already has its licence file is skipped (no re-download, no
churn); delete the folder to refetch it.
"""
import io, json, os, pathlib, re, tarfile, urllib.request
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOKEN = os.environ.get("GITHUB_TOKEN", "")
OFL = "SIL OPEN FONT LICENSE"
APACHE = "APACHE LICENSE"


def get(url):
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {TOKEN}"} if TOKEN and "api.github.com" in url else {})
    return urllib.request.urlopen(req, timeout=120).read()


def licence_kind(text):
    t = text.upper()
    return "OFL-1.1" if OFL in t else "Apache-2.0" if APACHE in t else None


report = []


def google(src):
    fam = src.split("/")[-1]
    out = ROOT / "fonts" / fam
    if (out / "OFL.txt").exists() or (out / "LICENSE.txt").exists():
        report.append(f"{fam}: already present, skipped")
        return
    items = json.loads(get(f"https://api.github.com/repos/google/fonts/contents/{src}"))
    names = {i["name"]: i for i in items}
    lic_name = next((n for n in ("OFL.txt", "LICENSE.txt") if n in names), None)
    if not lic_name:
        report.append(f"{fam}: SKIPPED - no licence file in google/fonts/{src}")
        return
    lic = get(names[lic_name]["download_url"])
    kind = licence_kind(lic.decode("utf-8", "replace"))
    if not kind:
        report.append(f"{fam}: SKIPPED - {lic_name} is neither OFL nor Apache-2.0")
        return
    (out / "variable").mkdir(parents=True, exist_ok=True)
    (out / "static").mkdir(parents=True, exist_ok=True)
    (out / lic_name).write_bytes(lic)
    for n, item in names.items():
        if n.endswith((".ttf", ".otf")):
            (out / "variable" / n).write_bytes(get(item["download_url"]))
        elif n == "METADATA.pb":
            (out / n).write_bytes(get(item["download_url"]))
    for vf in sorted((out / "variable").glob("*.[ot]tf")):
        f = TTFont(vf)
        base = vf.name.split("[")[0].split(".")[0]
        italic = "Italic" in base
        family = base.replace("-Italic", "")
        if "fvar" not in f:
            (out / "static" / vf.name).write_bytes(vf.read_bytes())
            vf.unlink()  # static upstream file: keep one copy only
            report.append(f"{fam}: {vf.name} is static, kept in static/ ({kind})")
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
            report.append(f"{fam}: {dest.name} ({kind})")
    if not any((out / "variable").iterdir()):
        (out / "variable").rmdir()


def liberation():
    fams = {"Sans": "liberationsans", "Serif": "liberationserif", "Mono": "liberationmono"}
    if all((ROOT / "fonts" / d / "OFL.txt").exists() for d in fams.values()):
        report.append("liberation: already present, skipped")
        return
    rel = json.loads(get("https://api.github.com/repos/liberationfonts/liberation-fonts/releases/latest"))
    asset = next((a for a in rel["assets"] if a["name"].startswith("liberation-fonts-ttf-") and a["name"].endswith(".tar.gz")), None)
    if asset:
        url = asset["browser_download_url"]
    else:  # 2.1.x releases link the tarball from the release notes instead of attaching it
        m = re.search(r"https://github\.com/[^\s)\]\"']*liberation-fonts-ttf-[\d.]+\.tar\.gz", rel.get("body") or "")
        if not m:
            report.append(f"liberation: SKIPPED - no liberation-fonts-ttf-*.tar.gz in release {rel.get('tag_name')}")
            return
        url = m.group(0)
        asset = {"name": url.rsplit("/", 1)[-1]}
    tf = tarfile.open(fileobj=io.BytesIO(get(url)))
    members = {pathlib.PurePosixPath(m.name).name: m for m in tf.getmembers() if m.isfile()}
    lic = tf.extractfile(members["LICENSE"]).read() if "LICENSE" in members else b""
    if licence_kind(lic.decode("utf-8", "replace")) != "OFL-1.1":
        report.append("liberation: SKIPPED - LICENSE in the release tarball is not the SIL OFL")
        return
    for key, d in fams.items():
        out = ROOT / "fonts" / d / "static"
        out.mkdir(parents=True, exist_ok=True)
        (out.parent / "OFL.txt").write_bytes(lic)
        for n, m in sorted(members.items()):
            if n.startswith(f"Liberation{key}-") and n.endswith(".ttf"):
                (out / n).write_bytes(tf.extractfile(m).read())
                report.append(f"{d}: {n} (OFL-1.1, {asset['name']})")


for line in (ROOT / "fetch/fonts.txt").read_text().splitlines():
    src = line.split("#")[0].strip()
    if not src:
        continue
    try:
        liberation() if src == "liberation" else google(src)
    except Exception as e:  # one bad family must not stop the others
        report.append(f"{src}: SKIPPED - {type(e).__name__}: {e}")
print("\n".join(report))
pathlib.Path("fetch-report.txt").write_text("\n".join(report) + "\n")
