<#
.SYNOPSIS
    Builds the distributable asset pack (and optionally the full ready-to-play zip)
    from the current working tree.

.DESCRIPTION
    Two outputs, both written to -OutDir (default: ..\dist relative to the repo):

      colosseum-assets-<Version>.zip
          Only the untracked binaries listed in assets/assets.sha256.
          For a teammate who has already cloned the repo.

      colosseum-<Version>-full.zip
          The whole project, ready to unzip and open in Godot: every tracked file
          plus the assets, minus .godot/, .git/ and generated textures.
          For a teammate who just wants to play, or for a submission upload.

    Regenerates assets/assets.sha256 from what is actually on disk, so the
    manifest and the pack can never drift apart.

.EXAMPLE
    .\tools\dev\make_asset_pack.ps1 -Version v1
.EXAMPLE
    .\tools\dev\make_asset_pack.ps1 -Version v1 -AssetsOnly
#>
[CmdletBinding()]
param(
    [string] $Version = 'v1',
    [string] $OutDir,
    [switch] $AssetsOnly,
    [switch] $SkipManifest
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $OutDir) { $OutDir = Join-Path (Split-Path -Parent $root) 'dist' }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
$OutDir = (Resolve-Path $OutDir).Path

Write-Host "Colosseum - build distribution" -ForegroundColor Cyan
Write-Host "Repo:   $root"
Write-Host "Output: $OutDir"

# --- the binaries, found on disk (same rule as .gitignore) ------------------
$assetFiles = Get-ChildItem -Path (Join-Path $root 'assets') -Recurse -File |
    Where-Object { $_.Extension -in '.fbx', '.glb', '.gltf' } |
    Sort-Object FullName

if (-not $assetFiles) { throw "No binary assets found under assets/. Nothing to pack." }

$totalMb = [math]::Round((($assetFiles | Measure-Object Length -Sum).Sum) / 1MB, 1)
Write-Host "Found $($assetFiles.Count) binary assets, $totalMb MB" -ForegroundColor Green

# Sort byte-wise, not by culture: `sha256sum | sort` on Linux orders "Standing"
# before "draw" (uppercase first), while PowerShell's default sort does not.
# Matching it keeps the manifest from churning depending on who rebuilt the pack.
$relPaths = [string[]]@(
    foreach ($f in $assetFiles) { $f.FullName.Substring($root.Length + 1).Replace('\', '/') }
)
[Array]::Sort($relPaths, [StringComparer]::Ordinal)

# --- refresh the checksum manifest -----------------------------------------
if (-not $SkipManifest) {
    $lines = foreach ($rel in $relPaths) {
        $full = Join-Path $root ($rel.Replace('/', '\'))
        $hash = (Get-FileHash -Algorithm SHA256 -Path $full).Hash.ToLower()
        "$hash *$rel"
    }
    # LF endings, no BOM: the bash script reads this file too.
    $manifestPath = Join-Path $root 'assets\assets.sha256'
    [System.IO.File]::WriteAllText($manifestPath, (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
    Write-Host "Rewrote assets/assets.sha256 ($($lines.Count) entries)" -ForegroundColor Green
}

# Built entry by entry rather than with Compress-Archive on purpose:
# Compress-Archive on Windows PowerShell 5.1 writes BACKSLASH path separators,
# which the zip spec forbids. Windows opens such a file fine, but `unzip` on
# macOS and Linux produces a flat heap of files with backslashes in their names.
# Since the point of these zips is handing them to other people, entry names are
# written here explicitly with forward slashes.
function New-Zip {
    param([string] $StageDir, [string] $ZipPath)

    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }

    $base = (Resolve-Path $StageDir).Path.TrimEnd('\')
    # -Force: dotfiles such as .editorconfig carry the Hidden attribute on Windows
    # and are silently skipped without it.
    $files = Get-ChildItem -Path $StageDir -Recurse -File -Force | Sort-Object FullName

    $zip = [System.IO.Compression.ZipFile]::Open($ZipPath, 'Create')
    try {
        foreach ($f in $files) {
            $entry = $f.FullName.Substring($base.Length + 1).Replace('\', '/')
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip, $f.FullName, $entry, [System.IO.Compression.CompressionLevel]::Optimal)
        }
    } finally {
        $zip.Dispose()
    }

    $mb = [math]::Round((Get-Item $ZipPath).Length / 1MB, 1)
    Write-Host "  -> $(Split-Path -Leaf $ZipPath)  ($($files.Count) files, $mb MB)" -ForegroundColor Green
}

$stageRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("colosseum-pack-" + [guid]::NewGuid().ToString('N'))

try {
    # ---------------- assets-only pack --------------------------------------
    Write-Host "Building asset pack..." -ForegroundColor Cyan
    $stage = Join-Path $stageRoot 'assets-only'
    foreach ($rel in $relPaths) {
        $src  = Join-Path $root ($rel.Replace('/', '\'))
        $dest = Join-Path $stage ($rel.Replace('/', '\'))
        New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
        Copy-Item $src $dest
    }
    New-Zip -StageDir $stage -ZipPath (Join-Path $OutDir "colosseum-assets-$Version.zip")
    # Clear the stage: the full zip below packs everything left under $stageRoot.
    Remove-Item -Recurse -Force $stage

    if ($AssetsOnly) { return }

    # ---------------- full ready-to-play zip --------------------------------
    Write-Host "Building full project zip..." -ForegroundColor Cyan
    $full = Join-Path $stageRoot "colosseum-$Version"
    New-Item -ItemType Directory -Path $full -Force | Out-Null

    $excludeDirs  = @('.git', '.godot', 'build', 'dist', '.vscode', '.idea')
    $excludeFiles = @('knight_knight_basecolor.png', 'knight_knight_metalrough.png', 'knight_knight_normal.png')

    Get-ChildItem -Path $root -Recurse -File -Force | ForEach-Object {
        $rel   = $_.FullName.Substring($root.Length + 1)
        $parts = $rel.Split('\')
        if ($parts | Where-Object { $excludeDirs -contains $_ }) { return }
        if ($excludeFiles -contains $_.Name) { return }
        if ($_.Extension -eq '.zip') { return }
        $dest = Join-Path $full $rel
        New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
        Copy-Item $_.FullName $dest
    }
    New-Zip -StageDir $stageRoot -ZipPath (Join-Path $OutDir "colosseum-$Version-full.zip")
} finally {
    Remove-Item -Recurse -Force $stageRoot -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "Done. Upload colosseum-assets-$Version.zip as a GitHub Release asset," -ForegroundColor Cyan
Write-Host "then put its download URL in tools/dev/assets_source.txt." -ForegroundColor Cyan
