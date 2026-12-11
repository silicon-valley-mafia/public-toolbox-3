# Runtimes from the ChatGPT sandbox inventory (2026-12-11)

Owner rule 2026-12-12: only files under 100 MB are stored here.

| File | Version | Source | Bytes | SHA-256 |
|---|---|---|---|---|
| `cli/go/go1.23.2.linux-amd64.tar.gz` | Go 1.23.2 | https://go.dev/dl/go1.23.2.linux-amd64.tar.gz | 73,611,540 | `542d3c1705f1c6a1c5a80d5dc62e2e45171af291e755d591c5e6531ef63b454e` |
| `cli/kotlin/kotlin-compiler-1.9.0.zip` | Kotlin 1.9.0 (kotlinc-jvm, needs Java 17+) | https://github.com/JetBrains/kotlin/releases/tag/v1.9.0 | 80,024,303 | `1fc50d805f9809e92de43e91f089cc8618567c1a350faebdabf8a40c5048bee8` |

Use: `tar -C ~/opt -xzf cli/go/go1.23.2.linux-amd64.tar.gz && export PATH=~/opt/go/bin:$PATH`;
`unzip -q cli/kotlin/kotlin-compiler-1.9.0.zip -d ~/opt && export PATH=~/opt/kotlinc/bin:$PATH`.

Not stored (over 100 MB): Swift 6.2.1 toolchain (upstream tarball is several hundred MB).
Elsewhere by type: Python 3.13 wheels -> public-toolbox-1 `wheelhouse/wheels/chatgpt-py313*`; Node 22 + global npm
packages -> public-toolbox-2 `chatgpt-node22/`; Debian 13 packages (Java 21, Ruby 3.3, PHP 8.4, GCC 14, CMake,
LibreOffice, Chromium, ...) -> public-toolbox-4 `debs/chatgpt-*-trixie/`; their RPM equivalents for Azure Linux 3.0 ->
public-toolbox-5 `rpms/{azl3,f39}/chatgpt-*/`.

Status 2026-12-12: Python 497 of 507 wheels (skipped >= 100 MB: torch 188,942,509 B, vtk 146,027,814 B,
xgboost 115,926,894 B, nvidia-nccl-cu12 300,164,158 B; not on PyPI / no portable wheel: artifact_tool_v2,
caas_jupyter_tools, pycairo, pygraphviz, pyswisseph, thrift); Node 20/20 load; Debian 13 sets smoke 20/20 PASS,
nothing over 100 MB.
