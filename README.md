# public-toolbox-3 — other tools, apps, fonts, icons, schemas

Standalone tools and assets that are neither Python nor npm packages. Moved from the private shard `artifacts-5` on 2026-12-11.

| folder | what |
|---|---|
| `apps/` | 7-Zip 26.04 x64 installer (`7z2604-x64.exe`) |
| `cli/` | Go 1.27.2 linux-amd64 toolchain tarball, ripgrep Windows x64 zip, `rclone/` (Linux x86_64) |
| `fonts/<family>/` | font families, each with its licence file (see below) |
| `icons/<set>/` | SVG icon sets, one `.tar.xz` per set + `LICENSE` + `VERSION.txt`; `icons/SHA256SUMS` |
| `schemas/ecma-376/` | ECMA-376 Part 4 (5th ed.) Transitional XML Schema zip, unmodified, + `NOTICE-ECMA.txt` (Ecma copyright notice) + `SOURCE.txt` |
| `scripts/` | `Create-StoreParts*.ps1` — how the legacy `store/parts` were made |
| `store/parts/` | older large files split into <=950,000-byte parts (legacy 1 MB fetch limit); `store/MANIFEST.csv` has SHA-256s. Files added since 2026-12-11 are NOT split: read them whole with the MCP `read_file_padded` (16 MiB per call, files up to 100 MB) |
| `ADDED-2026-12-11.txt` | sha256 + bytes of every file added by the 2026-12-11 doc-assets request |

Sibling repos: `public-toolbox-1` (Python), `public-toolbox-2` (npm / Node), `public-toolbox-4` (Linux x86_64 Debian/Ubuntu package sets).
Upstream licences apply to each tool. Catalogue of all toolboxes: [public-toolbox-index](https://github.com/silicon-valley-mafia/public-toolbox-index).

## Fonts

Google Fonts families come from github.com/google/fonts: `variable/` = upstream variable files, `static/` =
Regular / Bold / Italic / BoldItalic made with fontTools (python-pptx, matplotlib, old Office) or the upstream
static files. Every family's licence file was checked (SIL OFL 1.1) before commit.

| folder | licence | use |
|---|---|---|
| `fonts/carlito/` | OFL 1.1 | **metric-compatible Calibri** replacement (Office decks render with the same line breaks) |
| `fonts/liberationsans/`, `liberationserif/`, `liberationmono/` | OFL 1.1 (Liberation 2.1.5) | metric-compatible Arial / Times New Roman / Courier New |
| `fonts/inter/`, `montserrat/`, `poppins/`, `roboto/`, `opensans/`, `spacegrotesk/`, `playfairdisplay/` | OFL 1.1 | deck headings / body |
| `fonts/notosans/`, `notoserif/`, `notosansmono/` | OFL 1.1 | body text, code |
| `fonts/notocoloremoji/` | OFL 1.1 | colour emoji (25 MB, CBDT bitmap; LibreOffice / browsers, not matplotlib) |
| `fonts/jetbrainsmono/` | OFL 1.1 | Verilog / Tcl code on slides |
| `fonts/stixtwotext/`, `stixtwomath/` | OFL 1.1 | equations |
| `fonts/lato/` | OFL 1.1 | Lato |

Add a family: put its Google Fonts folder (e.g. `ofl/inter`) in `fetch/fonts.txt` and push; the `fetch-fonts`
workflow checks the licence, fetches, makes static instances, render-tests and commits.

## Icons (`fetch-doc-assets` workflow)

| set | version | licence | SVGs | file |
|---|---|---|---|---|
| Lucide (`lucide-static`) | 1.90.0 | ISC (Feather-derived parts MIT) | 2,506 | `icons/lucide/lucide-1.90.0-svg.tar.xz` |
| Tabler (`@tabler/icons`) | 3.57.0 | MIT | 6,934 (outline + filled) | `icons/tabler/tabler-3.57.0-svg.tar.xz` |
| Feather (`feather-icons`) | 4.29.2 | MIT | 287 | `icons/feather/feather-4.29.2-svg.tar.xz` |
| Phosphor (`@phosphor-icons/core`) | 2.1.1 | MIT | 9,072 (6 weights) | `icons/phosphor/phosphor-2.1.1-svg.tar.xz` |

Unpack: `tar -xJf icons/lucide/lucide-1.90.0-svg.tar.xz` (Python: `tarfile.open(p, "r:xz")`).
