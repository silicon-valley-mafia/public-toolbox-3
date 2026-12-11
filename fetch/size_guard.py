#!/usr/bin/env python3
"""public-toolbox rule: EVERY file must be smaller than 100 MB (100,000,000 bytes).

  size_guard.py --check [DIR]       exit 1 if any file under DIR (default .) is >= 100 MB
  size_guard.py --fix PATH [...]    split every file >= 100 MB under PATH into <file>.part01,
                                    <file>.part02, ... (95,000,000 bytes each) + <file>.parts.sha256,
                                    then delete the original
Rebuild a split file:  cat <file>.part?? > <file> && sha256sum -c <file>.parts.sha256
"""
import hashlib, os, sys

LIMIT = 100_000_000
PART = 95_000_000


def files(root):
    if os.path.isfile(root):
        yield root
        return
    for d, dirs, names in os.walk(root):
        dirs[:] = [x for x in dirs if x != ".git"]
        for n in names:
            p = os.path.join(d, n)
            if not os.path.islink(p):
                yield p


def split(p):
    h = hashlib.sha256()
    n = 0
    with open(p, "rb") as f:
        while True:
            chunk = f.read(PART)
            if not chunk:
                break
            n += 1
            h.update(chunk)
            with open(f"{p}.part{n:02d}", "wb") as o:
                o.write(chunk)
    with open(p + ".parts.sha256", "w") as o:
        o.write(f"{h.hexdigest()}  {os.path.basename(p)}\n")
    os.remove(p)
    print(f"split {p}: {n} parts (rebuild: cat {os.path.basename(p)}.part?? > {os.path.basename(p)})")


def main(a):
    if a[:1] == ["--fix"] and len(a) > 1:
        for root in a[1:]:
            for p in list(files(root)):
                if os.path.getsize(p) >= LIMIT:
                    split(p)
        return 0
    if a[:1] == ["--check"]:
        bad = [(os.path.getsize(p), p) for p in files(a[1] if len(a) > 1 else ".") if os.path.getsize(p) >= LIMIT]
        for s, p in sorted(bad, reverse=True):
            print(f"TOO BIG ({s:,} bytes >= 100 MB): {p}")
        print(f"size rule: {'FAIL' if bad else 'OK'} ({len(bad)} file(s) >= 100,000,000 bytes)")
        return 1 if bad else 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
