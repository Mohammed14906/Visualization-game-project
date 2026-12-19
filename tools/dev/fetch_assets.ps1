<#
.SYNOPSIS
    Restores the binary assets (knight.glb, coloso.glb, the Mixamo FBX) that are
    deliberately not tracked in git, then verifies them against assets/assets.sha256.

.DESCRIPTION
    The repo tracks code, scenes, resources and every *.import file, but not the
    ~64 MB of models and animation clips. This script puts them back.

    Source, in order of precedence:
      1. -From <path-or-url>
      2. $env:COLOSSEUM_ASSETS_URL
      3. the url written in tools/dev/assets_source.txt

    The pack is a zip whose entries start with "assets/", so it unpacks straight
    over the project root. Unzipping it by hand into the project folder does the
    same job -- this script just adds checksum verification.

.EXAMPLE
    .\tools\dev\fetch_assets.ps1 -From D:\Downloads\colosseum-assets-v1.zip
.EXAMPLE
    .\tools\dev\fetch_assets.ps1 -From https://github.com/<you>/<repo>/releases/download/assets-v1/colosseum-assets-v1.zip
.EXAMPLE
    .\tools\dev\fetch_assets.ps1 -VerifyOnly
#>
[CmdletBinding()]
param(
    [string] $From,
    [switch] $VerifyOnly,
    [switch] $Force
)

$ErrorActionPreference = 'Stop'

# Project root = two levels up from tools/dev.
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$manifest = Join-Path $root 'assets\assets.sha256'

if (-not (Test-Path $manifest)) {
    throw "Manifest not found: $manifest. Are you running this from inside the repo?"
}

function Read-Manifest {
    $entries = @()
    foreach ($line in Get-Content $manifest) {
        if ($line -match '^\s*$' -or $line -match '^\s*#') { continue }
        # Format: "<sha256> *<relative/path>" (sha256sum binary-mode output).
        $hash = $line.Substring(0, 64)
        $path = $line.Substring(65).TrimStart('*').Trim()
        $entries += [pscustomobject]@{ Hash = $hash.ToLower(); Path = $path }
    }
    return $entries
}

function Test-Assets {
    param([switch] $Quiet)
    $entries  = Read-Manifest
    $missing  = @()
    $bad      = @()
    foreach ($e in $entries) {
        $full = Join-Path $root $e.Path
        if (-not (Test-Path $full)) {
            $missing += $e.Path
            continue
        }
        $actual = (Get-FileHash -Algorithm SHA256 -Path $full).Hash.ToLower()
        if ($actual -ne $e.Hash) { $bad += $e.Path }
    }
    if (-not $Quiet) {
        $ok = $entries.Count - $missing.Count - $bad.Count
        Write-Host ""
        Write-Host ("  {0,4} / {1} assets present and matching" -f $ok, $entries.Count) -ForegroundColor Green
        if ($missing.Count) {
            Write-Host ("  {0,4} missing" -f $missing.Count) -ForegroundColor Yellow
            $missing | Select-Object -First 10 | ForEach-Object { Write-Host "         $_" -ForegroundColor DarkYellow }
            if ($missing.Count -gt 10) { Write-Host ("         ... and {0} more" -f ($missing.Count - 10)) -ForegroundColor DarkYellow }
        }
        if ($bad.Count) {
            Write-Host ("  {0,4} CHECKSUM MISMATCH" -f $bad.Count) -ForegroundColor Red
            $bad | ForEach-Object { Write-Host "         $_" -ForegroundColor Red }
        }
        Write-Host ""
    }
    return [pscustomobject]@{ Total = $entries.Count; Missing = $missing; Bad = $bad }
}

Write-Host "Colosseum - asset restore" -ForegroundColor Cyan
Write-Host "Project root: $root"

if ($VerifyOnly) {
    $r = Test-Assets
    if ($r.Missing.Count -or $r.Bad.Count) { exit 1 }
    Write-Host "All assets verified." -ForegroundColor Green
    exit 0
}

$state = Test-Assets -Quiet
if ($state.Missing.Count -eq 0 -and $state.Bad.Count -eq 0 -and -not $Force) {
    Write-Host "All $($state.Total) assets already present and matching. Nothing to do." -ForegroundColor Green
    Write-Host "(Re-run with -Force to unpack anyway.)"
    exit 0
}

# ---- work out where the pack comes from -----------------------------------
if (-not $From) { $From = $env:COLOSSEUM_ASSETS_URL }
if (-not $From) {
    $sourceFile = Join-Path $PSScriptRoot 'assets_source.txt'
    if (Test-Path $sourceFile) {
        foreach ($line in Get-Content $sourceFile) {
            if ($line -match '^\s*$' -or $line -match '^\s*#') { continue }
            $From = $line.Trim()
            break
        }
    }
}
if (-not $From) {
    Write-Host ""
    Write-Host "No asset pack source given." -ForegroundColor Red
    Write-Host "Pass one of:"
    Write-Host "    .\tools\dev\fetch_assets.ps1 -From <path-to-colosseum-assets-*.zip>"
    Write-Host "    .\tools\dev\fetch_assets.ps1 -From <https://.../colosseum-assets-*.zip>"
    Write-Host "or set `$env:COLOSSEUM_ASSETS_URL, or write the URL into tools/dev/assets_source.txt."
    Write-Host ""
    Write-Host "See docs/SETUP.md for where the pack lives."
    exit 1
}

$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("colosseum-assets-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    if ($From -match '^https?://') {
        $zip = Join-Path $temp 'assets.zip'
        Write-Host "Downloading $From" -ForegroundColor Cyan
        $oldProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is ~10x faster without it
        try {
            Invoke-WebRequest -Uri $From -OutFile $zip -UseBasicParsing
        } finally {
            $ProgressPreference = $oldProgress
        }
    } else {
        $zip = (Resolve-Path $From).Path
        Write-Host "Using local pack $zip" -ForegroundColor Cyan
    }

    $sizeMb = [math]::Round((Get-Item $zip).Length / 1MB, 1)
    Write-Host "Pack size: $sizeMb MB"

    Write-Host "Unpacking into $root" -ForegroundColor Cyan
    # -Force so a re-run overwrites a half-finished restore.
    Expand-Archive -Path $zip -DestinationPath $root -Force
} finally {
    Remove-Item -Recurse -Force $temp -ErrorAction SilentlyContinue
}

Write-Host "Verifying..." -ForegroundColor Cyan
$after = Test-Assets
if ($after.Missing.Count -or $after.Bad.Count) {
    Write-Host "Restore incomplete. The pack may be the wrong version for this commit." -ForegroundColor Red
    exit 1
}

Write-Host "Assets restored. Next step:" -ForegroundColor Green
Write-Host '    godot --headless --path . --import' -ForegroundColor White
