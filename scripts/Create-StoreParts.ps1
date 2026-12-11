$ErrorActionPreference = "Stop"

$Owner = "silicon-valley-mafia"
$Repo = "artifacts-5"
$Branch = "main"
$Limit = 950000
$HelperName = "Create-StoreParts.ps1"

# Verify the current directory is exactly the local repository root.
$RepoRootRaw = git rev-parse --show-toplevel 2>$null
if ($LASTEXITCODE -ne 0 -or -not $RepoRootRaw) {
    throw "This folder is not inside a Git repository. Open PowerShell in your artifacts-5 clone."
}

$Root = [System.IO.Path]::GetFullPath(($RepoRootRaw | Out-String).Trim())
$Current = [System.IO.Path]::GetFullPath((Get-Location).Path)
if (-not ($Current.TrimEnd('\', '/') -ieq $Root.TrimEnd('\', '/'))) {
    throw "Run this script from the repository root: $Root"
}

$Store = Join-Path $Root "store"
if (Test-Path -LiteralPath $Store) {
    throw "store already exists. Inspect it before rerunning. If it is an empty directory you created, remove it first."
}

# Permit only this helper script to be untracked/modified; reject other changes.
$Changes = @(git status --porcelain)
$UnexpectedChanges = @(
    $Changes | Where-Object {
        $Line = $_
        if ($Line.Length -lt 4) {
            $true
        } else {
            $PathText = $Line.Substring(3).Trim('"')
            -not ($PathText -eq $HelperName -and
                ($Line.StartsWith("??") -or $Line.StartsWith(" M") -or
                 $Line.StartsWith("M ") -or $Line.StartsWith("A ") -or
                 $Line.StartsWith("AM") -or $Line.StartsWith("MM")))
        }
    }
)
if ($UnexpectedChanges.Count -gt 0) {
    Write-Host "Unexpected Git working-tree changes:"
    $UnexpectedChanges | ForEach-Object { Write-Host $_ }
    throw "Other working-tree changes exist. Stop and inspect them first."
}

# Sync using Git's configured credentials.
git pull --rebase origin $Branch
if ($LASTEXITCODE -ne 0) {
    throw "Pull/rebase failed; stopping."
}

# Use local Git metadata, not the GitHub REST API.
$TreeLines = @(git -c core.quotepath=false ls-tree -r -l --full-tree HEAD)
if ($LASTEXITCODE -ne 0) {
    throw "Could not list tracked files from local HEAD."
}

$FilesList = [System.Collections.Generic.List[object]]::new()
foreach ($Line in $TreeLines) {
    $TabIndex = $Line.IndexOf("`t")
    if ($TabIndex -lt 0) { continue }

    $Metadata = $Line.Substring(0, $TabIndex)
    $PathText = $Line.Substring($TabIndex + 1)
    if ($Metadata -match '^\d+\s+blob\s+[0-9a-f]+\s+(\d+)$') {
        $Size = [int64]$Matches[1]
        if ($Size -gt 1000000 -and $PathText -notlike "store/*") {
            $FilesList.Add([pscustomobject]@{ path = $PathText; size = $Size })
        }
    }
}
$Files = @($FilesList | Sort-Object path)
if ($Files.Count -eq 0) {
    throw "No tracked files over 1,000,000 bytes were found in local HEAD."
}
Write-Host "Found $($Files.Count) tracked files over 1,000,000 bytes in local HEAD." -ForegroundColor Green

# ZipArchive is used directly so this script does not depend on ZipFile.
Add-Type -AssemblyName System.IO.Compression

$Work = Join-Path $env:TEMP ("artifacts5-store-" + [guid]::NewGuid())
$BuildStore = Join-Path $Work "store"
$PartsDir = Join-Path $BuildStore "parts"
New-Item -ItemType Directory -Force -Path $PartsDir | Out-Null

try {
    $Manifest = [System.Collections.Generic.List[object]]::new()
    $Id = 0

    foreach ($File in $Files) {
        $Id++
        $Prefix = "{0:D3}" -f $Id
        $OriginalName = [System.IO.Path]::GetFileName($File.path)
        $SafeName = $OriginalName -replace '[^\w.\-]', '_'
        $ArchiveName = "$Prefix-$SafeName.zip"
        $SourcePath = Join-Path $Root ($File.path -replace '/', '\')
        $ZipPath = Join-Path $Work $ArchiveName

        Write-Host "[$Prefix/$($Files.Count)] Reading $($File.path)"

        if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
            throw "Tracked source file is missing from the working tree: $($File.path). Ensure this is a complete, non-sparse clone."
        }

        $ActualSize = (Get-Item -LiteralPath $SourcePath).Length
        if ($ActualSize -ne $File.size) {
            throw "Local file size mismatch for $($File.path): Git HEAD has $($File.size) bytes, working tree has $ActualSize. Check for Git LFS, filters, or local modifications."
        }
        $OriginalHash = (Get-FileHash -LiteralPath $SourcePath -Algorithm SHA256).Hash

        $ZipFileStream = [System.IO.File]::Open(
            $ZipPath,
            [System.IO.FileMode]::CreateNew,
            [System.IO.FileAccess]::ReadWrite,
            [System.IO.FileShare]::None
        )
        try {
            $Zip = [System.IO.Compression.ZipArchive]::new(
                $ZipFileStream,
                [System.IO.Compression.ZipArchiveMode]::Create,
                $false
            )
            try {
                $Entry = $Zip.CreateEntry(
                    $OriginalName,
                    [System.IO.Compression.CompressionLevel]::NoCompression
                )
                $InputStream = [System.IO.File]::OpenRead($SourcePath)
                try {
                    $OutputStream = $Entry.Open()
                    try { $InputStream.CopyTo($OutputStream) }
                    finally { $OutputStream.Dispose() }
                }
                finally { $InputStream.Dispose() }
            }
            finally {
                $Zip.Dispose()
            }
        }
        finally {
            $ZipFileStream.Dispose()
        }

        $ArchiveHash = (Get-FileHash -LiteralPath $ZipPath -Algorithm SHA256).Hash
        $ArchiveSize = (Get-Item -LiteralPath $ZipPath).Length
        $PartNames = [System.Collections.Generic.List[string]]::new()

        $InputStream = [System.IO.File]::OpenRead($ZipPath)
        try {
            $Buffer = New-Object byte[] $Limit
            $PartNumber = 0
            while (($Read = $InputStream.Read($Buffer, 0, $Buffer.Length)) -gt 0) {
                $PartNumber++
                $PartName = "{0}.part{1:D3}" -f $ArchiveName, $PartNumber
                $PartPath = Join-Path $PartsDir $PartName
                $OutputStream = [System.IO.File]::Create($PartPath)
                try { $OutputStream.Write($Buffer, 0, $Read) }
                finally { $OutputStream.Dispose() }

                $PartNames.Add("parts/$PartName")
            }
        }
        finally {
            $InputStream.Dispose()
        }

        foreach ($Part in $PartNames) {
            $PartPath = Join-Path $BuildStore ($Part -replace '/', '\')
            if ((Get-Item -LiteralPath $PartPath).Length -gt $Limit) {
                throw "Part exceeds limit: $Part"
            }
        }

        $Manifest.Add([pscustomobject]@{
            ID                = $Prefix
            OriginalPath      = $File.path
            OriginalSizeBytes = $ActualSize
            OriginalSHA256    = $OriginalHash
            ArchiveName       = $ArchiveName
            ArchiveSizeBytes  = $ArchiveSize
            ArchiveSHA256     = $ArchiveHash
            PartCount         = $PartNames.Count
            PartFiles         = $PartNames -join ";"
        })

        Write-Host "  $($PartNames.Count) part(s); archive SHA256 $ArchiveHash"
        Remove-Item -LiteralPath $ZipPath
    }

    $Manifest | Export-Csv (Join-Path $BuildStore "MANIFEST.csv") -NoTypeInformation -Encoding UTF8

    @'
# STORE ZIP archive parts

Each original file has its own ZIP archive, using ZIP STORE (no compression).
Archives are split into binary chunks no larger than 950,000 bytes.

- MANIFEST.csv maps each original repository path to its archive, SHA-256
  checksums, and ordered part filenames.
- parts/ contains the chunks in the exact order listed in PartFiles.
- Original repository files are not modified.

## Reconstruct

Concatenate each row's listed parts in order to reconstruct ArchiveName.
Verify ArchiveSHA256, extract the ZIP, then verify OriginalSHA256 against
the extracted original file.

The chunks are not standalone ZIP files. Do not unzip individual parts.
'@ | Set-Content (Join-Path $BuildStore "README.md") -Encoding UTF8

    $Oversized = Get-ChildItem -LiteralPath $PartsDir -File | Where-Object { $_.Length -gt $Limit }
    if ($Oversized) {
        throw "At least one part exceeds $Limit bytes."
    }

    $PartFiles = @(Get-ChildItem -LiteralPath $PartsDir -File)
    $PartCount = $PartFiles.Count
    $TotalBytes = ($PartFiles | Measure-Object Length -Sum).Sum

    Write-Host "`nGenerated $($Manifest.Count) archives in $PartCount parts."
    Write-Host ("Part data total: {0:N2} MiB" -f ($TotalBytes / 1MB))
    Write-Host "Moving the completed store into the repository for review."

    Move-Item -LiteralPath $BuildStore -Destination $Store

    git add -- store
    if ($LASTEXITCODE -ne 0) {
        throw "git add failed."
    }

    git diff --cached --stat
    git diff --cached --name-only

    $Confirm = Read-Host "Type PUSH to commit and push these new store files"
    if ($Confirm -cne "PUSH") {
        git reset -- store
        Write-Host "Staged store files were unstaged. Generated files remain in store/ for inspection."
        return
    }

    git commit -m "Add STORE ZIP parts for files over 1 MB"
    if ($LASTEXITCODE -ne 0) {
        throw "Commit failed. Inspect Git status before retrying."
    }

    git push origin $Branch
    if ($LASTEXITCODE -ne 0) {
        throw "Push failed. The commit remains local; do not force-push."
    }

    Write-Host "`nSUCCESS: STORE parts and manifest pushed to GitHub."
    Write-Host "https://github.com/$Owner/$Repo/tree/$Branch/store"
}
finally {
    Remove-Item $Work -Recurse -Force -ErrorAction SilentlyContinue
}
