#!/usr/bin/env bash
# Icon sets (one .tar.xz of SVGs per set + its licence) and the ECMA-376 Part 4 Transitional schema zip.
# Coach request 2026-12-11 (RFAST doc/PPTX render stack). Licences are checked; a set that fails the
# check is skipped and reported, never committed. Writes fetch-report.txt.
set -uo pipefail
report=fetch-report.txt; : > "$report"
say() { echo "$*" | tee -a "$report"; }
work=$(mktemp -d)
mkdir -p icons

# set-name  npm-package  svg-dir-inside-package  allowed-licences
while read -r set pkg dir allow; do
  [ -z "$set" ] && continue
  if ls icons/"$set"/*.tar.xz >/dev/null 2>&1; then say "$set: already present, skipped"; continue; fi
  rm -rf "$work/p"; mkdir -p "$work/p"
  tgz=$(cd "$work/p" && npm pack --silent "$pkg" 2>/dev/null | tail -1)
  if [ -z "$tgz" ] || ! tar -xzf "$work/p/$tgz" -C "$work/p"; then say "$set: SKIPPED - npm pack $pkg failed"; continue; fi
  ver=$(node -p "require('$work/p/package/package.json').version")
  lic=$(node -p "require('$work/p/package/package.json').license || ''")
  licfile=$(ls "$work/p/package" | grep -iE '^licen[cs]e' | head -1)
  if ! echo " $allow " | grep -q " $lic " || [ -z "$licfile" ]; then
    say "$set: SKIPPED - licence '$lic' (file: ${licfile:-none}) not in [$allow]"; continue
  fi
  if ! grep -qiE 'Permission to use, copy, modify|Permission is hereby granted, free of charge' "$work/p/package/$licfile"; then
    say "$set: SKIPPED - $licfile text is not an MIT/ISC permission notice"; continue
  fi
  n=$(find "$work/p/package/$dir" -name '*.svg' | wc -l)
  if [ "$n" -eq 0 ]; then say "$set: SKIPPED - no SVGs under $dir"; continue; fi
  mkdir -p "icons/$set"
  out="icons/$set/$set-$ver-svg.tar.xz"
  (cd "$work/p/package" && find "$dir" -name '*.svg' -print0 | LC_ALL=C sort -z |
     tar --null -T - --mtime=@315532800 --owner=0 --group=0 --numeric-owner -cf - | xz -9e -T1 > "$OLDPWD/$out")
  cp "$work/p/package/$licfile" "icons/$set/LICENSE"
  printf '%s %s (npm %s, %s)\n%s SVG files under %s/\n' "$set" "$ver" "$pkg" "$lic" "$n" "$dir" > "icons/$set/VERSION.txt"
  say "$set: $out ($n SVGs, $lic) $(stat -c %s "$out") bytes"
done <<'EOF'
lucide   lucide-static         icons          ISC MIT
tabler   @tabler/icons         icons          MIT
feather  feather-icons         dist/icons     MIT
phosphor @phosphor-icons/core  assets         MIT
EOF
(cd icons && find . -name '*.tar.xz' | LC_ALL=C sort | while read -r f; do
   printf '%s  %10s  %s\n' "$(sha256sum "$f" | cut -d' ' -f1)" "$(stat -c %s "$f")" "${f#./}"; done) > icons/SHA256SUMS

# ECMA-376 Part 4 (5th edition) Transitional schemas: Ecma's default copyright notice allows copying and
# distributing the document unmodified with the notice, so the zip is kept byte-for-byte + NOTICE.
dest=schemas/ecma-376
if ls "$dest"/*.zip >/dev/null 2>&1; then say "ecma-376: already present, skipped"; else
  page=$(curl -fsSL https://ecma-international.org/publications-and-standards/standards/ecma-376/ || true)
  url=$(printf '%s' "$page" | grep -oE 'https://[^"'"'"' ]*ECMA-376-4[^"'"'"' ]*\.zip' | head -1)
  [ -z "$url" ] && url=https://ecma-international.org/wp-content/uploads/ECMA-376-4_5th_edition_december_2016.zip
  if curl -fsSL --retry 3 -o "$work/p4.zip" "$url"; then
    inner=$(unzip -Z1 "$work/p4.zip" | grep -iE 'xmlschema.*transitional.*\.zip$' | head -1)
    [ -z "$inner" ] && inner=$(unzip -Z1 "$work/p4.zip" | grep -iE 'transitional.*\.zip$' | grep -vi relaxng | head -1)
    say "ecma-376: zip members: $(unzip -Z1 "$work/p4.zip" | tr '\n' ' ')"
    if [ -n "$inner" ]; then
      mkdir -p "$dest"; unzip -q -o -j "$work/p4.zip" "$inner" -d "$dest"
      f="$dest/$(basename "$inner")"
      if unzip -Z1 "$f" | grep -qE '\.xsd$'; then
        cp fetch/NOTICE-ECMA.txt "$dest/NOTICE-ECMA.txt"
        printf 'Source: %s (inner file %s), fetched %s\nsha256 %s  %s\n' "$url" "$inner" "$(date -u +%F)" \
          "$(sha256sum "$f" | cut -d' ' -f1)" "$(basename "$f")" > "$dest/SOURCE.txt"
        say "ecma-376: $f ($(unzip -Z1 "$f" | grep -c '\.xsd$') xsd) $(stat -c %s "$f") bytes"
      else rm -rf "$dest"; say "ecma-376: SKIPPED - $inner has no .xsd files"; fi
    else say "ecma-376: SKIPPED - no *Transitional*.zip inside $url"; fi
  else say "ecma-376: SKIPPED - download failed: $url"; fi
fi
cat "$report"
