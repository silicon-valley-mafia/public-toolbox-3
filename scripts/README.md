# Scripts

`Create-StoreParts.ps1` / `Create-StoreParts-7Zip.ps1` (PowerShell): put each large file in a STORE (no compression)
ZIP and split it into <=950,000-byte parts plus `MANIFEST.csv` (original, archive and part SHA-256), for systems that
can only fetch about 1 MB per file. Rebuild: concatenate the parts in order, then test/extract the ZIP.
