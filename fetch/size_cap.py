#!/usr/bin/env python3
"""Repository size cap (owner rule 2026-12-12 02:18 IST): every public toolbox repo stays under 5 GB.

  size_cap.py [BYTES_TO_ADD]

Reads the repository size GitHub reports (the packed .git, so it INCLUDES history: deleted or replaced files still
count) and adds BYTES_TO_ADD (what this run is about to push). >= 4 GB: warning. >= 5 GB: error, exit 1 - nothing
may be pushed; new sets go to an OVERFLOW repo of the same type = the next free public-toolbox-N (owner rule
2026-12-12: names are always public-toolbox-<number>), listed in public-toolbox-index. If GitHub cannot be asked (rate limit, no network) it warns and exits 0 so a fetch is never lost for that.
Needs only python3 (no curl): works in the Azure Linux / Fedora / Debian fetch containers.
"""
import json, os, sys, urllib.request

WARN, CAP = 4_000_000_000, 5_000_000_000
GB = lambda b: "%.2f GB" % (b / 1e9)


def repo_bytes(repo):
    req = urllib.request.Request("https://api.github.com/repos/" + repo, headers={"Accept": "application/vnd.github+json"})
    tok = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if tok:
        req.add_header("Authorization", "Bearer " + tok)
    with urllib.request.urlopen(req, timeout=20) as r:
        return int(json.load(r)["size"]) * 1024  # GitHub reports KB


def main():
    add = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    repo = os.environ.get("GITHUB_REPOSITORY", "")
    try:
        now = repo_bytes(repo)
    except Exception as e:  # never lose a fetch because the API was unreachable
        print("::warning::size cap: could not read the size of %s (%s) - not checked" % (repo or "?", e))
        return 0
    total = now + add
    line = "%s: %s now + %s to push = %s (warn at 4 GB, cap 5 GB)" % (repo, GB(now), GB(add), GB(total))
    out = os.environ.get("GITHUB_STEP_SUMMARY")
    if out:
        with open(out, "a") as f:
            f.write("Repository size: " + line + "\n\n")
    if total >= CAP:
        print("::error::5 GB cap: " + line + ". Nothing pushed. Put new sets in the overflow repo of this type "
              "(next free public-toolbox-N) - see the public-toolbox-index README.")
        return 1
    if total >= WARN:
        print("::warning::over 4 GB: " + line + ". Plan the overflow repo (next free public-toolbox-N) before the 5 GB cap.")
    else:
        print("size ok: " + line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
