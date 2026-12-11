#!/usr/bin/env python3
"""Split big files into STORE-zip parts (<= 950,000 bytes) for 1 MB fetch limits.

Usage: store_parts.py FILE [FILE ...]
Same format as the existing store/: each FILE is put alone in an uncompressed
(ZIP_STORED) zip, the zip is cut into store/parts/<name>.partNNNN and one row
per part is appended to store/MANIFEST.csv. Files at or below the limit, and
files already listed with the same SHA-256, are skipped.
Rebuild: cat the parts in order > x.zip ; python -m zipfile -e x.zip out/
"""
import csv, hashlib, io, os, sys, zipfile

LIMIT = 950_000
STORE = "store"
PARTS = os.path.join(STORE, "parts")
MAN = os.path.join(STORE, "MANIFEST.csv")
HEAD = ["OriginalPath", "OriginalBytes", "OriginalSHA256", "ArchiveName", "ArchiveBytes",
        "ArchiveSHA256", "PartName", "PartBytes", "PartSHA256", "PartCount", "PartNumber"]


def sha(b):
    return hashlib.sha256(b).hexdigest()


def known():
    if not os.path.exists(MAN):
        return set()
    with open(MAN, encoding="utf-8-sig", newline="") as f:
        return {(r["OriginalPath"], r["OriginalSHA256"]) for r in csv.DictReader(f)}


def main(paths):
    os.makedirs(PARTS, exist_ok=True)
    have = known()
    new = not os.path.exists(MAN)
    rows = []
    for p in paths:
        p = os.path.normpath(p).replace(os.sep, "/")
        data = open(p, "rb").read()
        if len(data) <= LIMIT or (p, sha(data)) in have:
            continue
        stem = p.replace("/", "_").replace("@", "").replace("[", "").replace("]", "").replace(",", "-")
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_STORED) as z:
            z.writestr(zipfile.ZipInfo(os.path.basename(p), (2026, 1, 1, 0, 0, 0)), data)
        arc = buf.getvalue()
        chunks = [arc[i:i + LIMIT] for i in range(0, len(arc), LIMIT)]
        for n, c in enumerate(chunks, 1):
            name = f"{stem}.part{n:04d}"
            open(os.path.join(PARTS, name), "wb").write(c)
            rows.append([p, len(data), sha(data), stem + ".zip", len(arc), sha(arc),
                         name, len(c), sha(c), len(chunks), n])
        print(f"split {p}: {len(chunks)} parts")
    if rows:
        if not new and open(MAN, "rb").read()[-1:] not in (b"\n", b""):
            open(MAN, "ab").write(b"\n")
        with open(MAN, "a", encoding="utf-8-sig" if new else "utf-8", newline="") as f:
            w = csv.writer(f, quoting=csv.QUOTE_ALL, lineterminator="\n")
            if new:
                w.writerow(HEAD)
            w.writerows(rows)


if __name__ == "__main__":
    main(sys.argv[1:])
