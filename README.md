# public-toolbox-3 — other tools, apps, fonts

Standalone tools that are neither Python nor npm packages. Moved from the private shard `artifacts-5` on 2026-12-11.

| folder | what |
|---|---|
| `apps/` | 7-Zip 26.04 x64 installer (`7z2604-x64.exe`) |
| `cli/` | Go 1.27.2 linux-amd64 toolchain tarball, ripgrep Windows x64 zip |
| `fonts/lato/` | Lato font family (SIL OFL) |
| `scripts/` | `Create-StoreParts*.ps1` — split large files into ≤950,000-byte STORE-zip parts (how `store/parts` is made) |
| `store/parts/` | the larger files here split into parts for 1 MB fetch limits; `store/MANIFEST.csv` (shared manifest, lists the parts of all three toolboxes); join parts in order |

Sibling repos: `public-toolbox-1` (Python), `public-toolbox-2` (npm / Node).
Upstream licences apply to each tool.

## Fonts added 2026-12-11 (Coach request)

All SIL OFL 1.1, from github.com/google/fonts. Each family folder has `variable/` (upstream files),
`static/` (Regular / Bold / Italic / BoldItalic made with fontTools, for python-pptx, matplotlib, old
Office) and `OFL.txt`.

| folder | use |
|---|---|
| `fonts/notosans/` | deck / report body text |
| `fonts/notosansmono/` | code |
| `fonts/jetbrainsmono/` | Verilog / Tcl code on slides |
| `fonts/stixtwotext/`, `fonts/stixtwomath/` | equations (Boolean algebra, STA formulas) |

Add a family: put its Google Fonts folder (e.g. `ofl/inter`) in `fetch/fonts.txt` and push; the
`fetch-fonts` workflow fetches, makes static instances, render-tests every font and commits.
Catalogue of all toolboxes: [public-toolbox-index](https://github.com/silicon-valley-mafia/public-toolbox-index).
