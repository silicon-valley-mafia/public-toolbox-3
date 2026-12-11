# Create-StoreParts-7Zip.ps1
# Creates uncompressed ZIP archives for tracked files larger than 1,000,000 bytes,
# splits each archive into <= 950,000-byte parts, writes a manifest/README, and
# optionally commits and pushes the result to origin/main.
# Designed for Windows PowerShell 5.1+; Git must already be in PATH.

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Read-YesNo([string]$Prompt, [bool]$DefaultYes = $true) {
    $suffix = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    while ($true) {
        $answer = Read-Host "$Prompt $suffix"
        if ([string]::IsNullOrWhiteSpace($answer)) { return $DefaultYes }
        if ($answer -match '^(y|yes)$') { return $true }
        if ($answer -match '^(n|no)$') { return $false }
        Write-Host 'Enter Y or N.' -ForegroundColor Yellow
    }
}

function Get-Sha256([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Split-File([string]$Source, [string]$DestinationDirectory, [string]$BaseName, [long]$MaxBytes) {
    $bufferSize = 1024 * 1024
    $buffer = New-Object byte[] $bufferSize
    $inputStream = [System.IO.File]::OpenRead($Source)
    $parts = New-Object System.Collections.Generic.List[object]
    try {
        $partIndex = 1
        while (($read = $inputStream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $offset = 0
            while ($offset -lt $read) {
                $partName = '{0}.part{1:D4}' -f $BaseName, $partIndex
                $partPath = Join-Path $DestinationDirectory $partName
                $remaining = [int][Math]::Min($MaxBytes, $read - $offset)
                # Fill the part to the limit across source-buffer boundaries.
                $outStream = [System.IO.File]::Open($partPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                try {
                    $written = 0
                    while ($written -lt $MaxBytes -and ($offset -lt $read -or $written -eq 0)) {
                        if ($offset -lt $read) {
                            $take = [int][Math]::Min($MaxBytes - $written, $read - $offset)
                            $outStream.Write($buffer, $offset, $take)
                            $offset += $take
                            $written += $take
                        } else {
                            $nextRead = $inputStream.Read($buffer, 0, [int][Math]::Min($buffer.Length, $MaxBytes - $written))
                            if ($nextRead -le 0) { break }
                            $take = [int][Math]::Min($nextRead, $MaxBytes - $written)
                            $outStream.Write($buffer, 0, $take)
                            $written += $take
                            if ($take -lt $nextRead) {
                                # This branch is not expected because read size is bounded above.
                                throw 'Internal split logic error.'
                            }
                        }
                    }
                } finally { $outStream.Dispose() }
                $parts.Add([pscustomobject]@{
                    Name = $partName
                    Bytes = (Get-Item -LiteralPath $partPath).Length
                    SHA256 = Get-Sha256 $partPath
                })
                $partIndex++
            }
        }
    } finally { $inputStream.Dispose() }
    return $parts
}

Write-Host '=== STORE ZIP Parts Builder (7-Zip) ===' -ForegroundColor Cyan

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git was not found in PATH. Install Git or add git.exe to PATH, then rerun.'
}

$sevenZip = $null
# Check the standard 64-bit 7-Zip installation path first.
$default7z = 'C:\Program Files\7-Zip\7z.exe'
if (Test-Path -LiteralPath $default7z -PathType Leaf) {
    Write-Host "7-Zip found at the default path: $default7z" -ForegroundColor Green
    if (Read-YesNo 'Use this 7-Zip installation?' $true) {
        $sevenZip = $default7z
    }
} else {
    Write-Host "7-Zip was not found at the default path: $default7z" -ForegroundColor Yellow
}

# If the default path is unavailable or declined, ask for a directory to search.
# Only an explicit NOT INSTALLED response selects the previous .NET-based script.
if (-not $sevenZip) {
    while (-not $sevenZip) {
        $searchPath = (Read-Host 'Enter a folder path to search recursively for 7z.exe, or type NOT INSTALLED to run Create-StoreParts.ps1').Trim().Trim('"')
        if ($searchPath -match '^(?i:not installed|none|n/a)$') {
            $previousScript = Join-Path $PSScriptRoot 'Create-StoreParts.ps1'
            if (-not (Test-Path -LiteralPath $previousScript -PathType Leaf)) {
                $previousScript = Join-Path (Get-Location).Path 'Create-StoreParts.ps1'
            }
            while (-not (Test-Path -LiteralPath $previousScript -PathType Leaf)) {
                $previousCandidate = (Read-Host 'Create-StoreParts.ps1 was not found automatically. Enter its full path (or press Enter to cancel)').Trim().Trim('"')
                if ([string]::IsNullOrWhiteSpace($previousCandidate)) {
                    Write-Host 'Cancelled. No script was run.' -ForegroundColor Yellow
                    exit 0
                }
                if ((Test-Path -LiteralPath $previousCandidate -PathType Leaf) -and ((Split-Path -Leaf $previousCandidate) -ieq 'Create-StoreParts.ps1')) {
                    $previousScript = (Resolve-Path -LiteralPath $previousCandidate).Path
                } else {
                    Write-Host 'That file was not found or is not named Create-StoreParts.ps1. Try again.' -ForegroundColor Red
                }
            }
            Write-Host "7-Zip reported as not installed. Launching previous script: $previousScript" -ForegroundColor Cyan
            & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $previousScript
            exit $LASTEXITCODE
        }
        if ([string]::IsNullOrWhiteSpace($searchPath)) {
            Write-Host 'Enter a folder to search, or type NOT INSTALLED if 7-Zip is not installed.' -ForegroundColor Yellow
            continue
        }
        if (-not (Test-Path -LiteralPath $searchPath -PathType Container)) {
            Write-Host 'That folder does not exist. Enter a valid folder to search, or type NOT INSTALLED.' -ForegroundColor Red
            continue
        }
        Write-Host "Searching recursively for 7z.exe under: $searchPath" -ForegroundColor Cyan
        try {
            $found7z = Get-ChildItem -LiteralPath $searchPath -Filter '7z.exe' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        } catch {
            $found7z = $null
        }
        if ($found7z) {
            $candidate = $found7z.FullName
            Write-Host "Found 7-Zip: $candidate" -ForegroundColor Green
            if (Read-YesNo 'Use this 7-Zip executable?' $true) {
                $sevenZip = $candidate
            } else {
                Write-Host 'Okay. Enter another folder to search, or type NOT INSTALLED to run Create-StoreParts.ps1.' -ForegroundColor Yellow
            }
        } else {
            Write-Host "No 7z.exe was found under '$searchPath'. Enter another folder to search, or type NOT INSTALLED if 7-Zip is not installed." -ForegroundColor Yellow
        }
    }
}

$versionOutput = & $sevenZip i 2>&1
if ($LASTEXITCODE -ne 0) { throw "7-Zip executable did not run successfully: $sevenZip" }
Write-Host "Using 7-Zip: $sevenZip" -ForegroundColor Green

$repoInput = Read-Host 'Path to the local Git repository (press Enter for current directory)'
if ([string]::IsNullOrWhiteSpace($repoInput)) { $repoInput = (Get-Location).Path }
$repo = (Resolve-Path -LiteralPath $repoInput).Path
$insideRepo = (& git -C $repo rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($insideRepo)) { throw "Not a Git repository: $repo" }
$repo = $insideRepo.Trim()
$branch = (& git -C $repo branch --show-current).Trim()
if ($branch -ne 'main') {
    Write-Host "Current branch is '$branch', not 'main'." -ForegroundColor Yellow
    if (-not (Read-YesNo 'Continue anyway?')) { exit 0 }
}

$threshold = 1000000L
$maxPartBytes = 950000L
$storeRoot = Join-Path $repo 'store'
$partsRoot = Join-Path $storeRoot 'parts'
$tempRoot = Join-Path $env:TEMP ('storeparts-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $partsRoot -Force | Out-Null
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

try {
    # Use the Git index to identify tracked files, then read their current working-tree contents.
    $tracked = @(& git -C $repo -c core.quotepath=false ls-files)
    if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed.' }
    $files = New-Object System.Collections.Generic.List[object]
    foreach ($rel in $tracked) {
        if ([string]::IsNullOrWhiteSpace($rel)) { continue }
        $full = Join-Path $repo $rel
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            $item = Get-Item -LiteralPath $full
            if ($item.Length -gt $threshold -and -not $rel.StartsWith('store/')) {
                $files.Add([pscustomobject]@{ RelativePath = $rel.Replace('\','/'); FullPath = $full; Bytes = [long]$item.Length })
            }
        }
    }
    if ($files.Count -eq 0) {
        Write-Host "No tracked working-tree files larger than $threshold bytes were found." -ForegroundColor Yellow
        exit 0
    }
    Write-Host "Found $($files.Count) tracked file(s) larger than $threshold bytes." -ForegroundColor Cyan
    $files | Sort-Object Bytes -Descending | ForEach-Object { '{0,12:N0} bytes  {1}' -f $_.Bytes, $_.RelativePath | Write-Host }
    if (-not (Read-YesNo 'Create/replace store parts for these files?')) { exit 0 }

    # Clean only generated part files; leave unrelated files under store untouched.
    Get-ChildItem -LiteralPath $partsRoot -File -ErrorAction SilentlyContinue | Remove-Item -Force
    $manifestRows = New-Object System.Collections.Generic.List[object]
    $totalParts = 0
    $totalPartBytes = 0L

    foreach ($file in $files) {
        Write-Host "`nProcessing: $($file.RelativePath)" -ForegroundColor Cyan
        $safeName = [regex]::Replace($file.RelativePath, '[^A-Za-z0-9._-]+', '_').Trim('_')
        if ([string]::IsNullOrWhiteSpace($safeName)) { $safeName = 'file' }
        $archiveName = $safeName + '.zip'
        $archivePath = Join-Path $tempRoot $archiveName
        $sourceDirectory = Split-Path -Parent $file.FullPath
        $sourceLeaf = Split-Path -Leaf $file.FullPath

        # -tzip creates ZIP; -mm=Copy explicitly selects the STORE method (no compression).
        # -mx=0 is retained as an additional no-compression setting.
        Write-Host 'Creating ZIP in STORE mode (no compression)...' -ForegroundColor DarkCyan
        & $sevenZip a -tzip -mm=Copy -mx=0 -y $archivePath (Join-Path $sourceDirectory $sourceLeaf) | Out-Host
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $archivePath -PathType Leaf)) {
            throw "7-Zip failed to create archive for '$($file.RelativePath)'."
        }
        & $sevenZip t $archivePath | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "Archive integrity test failed for '$archiveName'." }

        $base = [IO.Path]::GetFileNameWithoutExtension($archiveName)
        $parts = Split-File -Source $archivePath -DestinationDirectory $partsRoot -BaseName $base -MaxBytes $maxPartBytes
        if ($parts.Count -eq 0) { throw "No parts were generated for '$archiveName'." }
        foreach ($part in $parts) {
            if ($part.Bytes -gt $maxPartBytes) { throw "Part exceeds $maxPartBytes bytes: $($part.Name)" }
            $manifestRows.Add([pscustomobject]@{
                OriginalPath = $file.RelativePath
                OriginalBytes = $file.Bytes
                OriginalSHA256 = Get-Sha256 $file.FullPath
                ArchiveName = $archiveName
                ArchiveBytes = (Get-Item -LiteralPath $archivePath).Length
                ArchiveSHA256 = Get-Sha256 $archivePath
                PartName = $part.Name
                PartBytes = $part.Bytes
                PartSHA256 = $part.SHA256
                PartCount = $parts.Count
                PartNumber = [int]([regex]::Match($part.Name, '\.part(\d+)$').Groups[1].Value)
            })
            $totalParts++
            $totalPartBytes += $part.Bytes
        }
        Write-Host "  Archive: $((Get-Item -LiteralPath $archivePath).Length) bytes; parts: $($parts.Count)" -ForegroundColor Green
    }

    $manifestPath = Join-Path $storeRoot 'MANIFEST.csv'
    $manifestRows | Sort-Object OriginalPath, PartNumber | Export-Csv -LiteralPath $manifestPath -NoTypeInformation -Encoding UTF8

    $readme = @"
# STORE ZIP Parts

This directory contains ZIP archives split into binary parts for transport through systems with a 1 MB file-fetch limit.

- Each source file was archived as ZIP with 7-Zip's explicit Copy/STORE method (`-mm=Copy -mx=0`); no compression is performed.
- Each part is at most $maxPartBytes bytes.
- `MANIFEST.csv` records original paths and sizes, original SHA-256, archive SHA-256, and each part's size and SHA-256.
- Part names are ordered as `.part0001`, `.part0002`, and so on.
- To reconstruct an archive, concatenate its part files in ascending part-number order, then test/extract the resulting ZIP with 7-Zip.
- The source files in the repository are not deleted or modified by this script.

Generated on: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')
Source repository: $repo
Files processed: $($files.Count)
Parts generated: $totalParts
Total part data: $([Math]::Round($totalPartBytes / 1MB, 2)) MiB
"@
    Set-Content -LiteralPath (Join-Path $storeRoot 'README.md') -Value $readme -Encoding UTF8

    Write-Host "`nGenerated $($files.Count) archives in $totalParts parts; part data total $([Math]::Round($totalPartBytes / 1MB, 2)) MiB." -ForegroundColor Green
    Write-Host "Manifest: $manifestPath"
    Write-Host "Parts:    $partsRoot"

    & git -C $repo add -- store
    if ($LASTEXITCODE -ne 0) { throw 'git add failed.' }
    & git -C $repo status --short -- store | Out-Host
    if (-not (Read-YesNo "Commit these STORE changes?")) {
        Write-Host 'Generated files remain in the working tree, staged for review; no commit or push was made.' -ForegroundColor Yellow
        exit 0
    }
    $commitMessage = Read-Host 'Commit message (press Enter for default)'
    if ([string]::IsNullOrWhiteSpace($commitMessage)) { $commitMessage = 'Update STORE ZIP parts for files over 1 MB' }
    & git -C $repo commit -m $commitMessage
    if ($LASTEXITCODE -ne 0) { throw 'git commit failed.' }
    if (Read-YesNo 'Push the commit to origin/main now?') {
        & git -C $repo push origin HEAD:main
        if ($LASTEXITCODE -ne 0) { throw 'git push failed.' }
        Write-Host "SUCCESS: STORE parts and manifest pushed to GitHub." -ForegroundColor Green
        Write-Host 'Review: https://github.com/silicon-valley-mafia/artifacts-5/tree/main/store'
    } else {
        Write-Host 'Commit created locally; push was skipped.' -ForegroundColor Yellow
    }
} finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
