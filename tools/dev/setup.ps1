<#
.SYNOPSIS
    One command to take a fresh clone to a running game: restore assets, import,
    run both test suites.

.EXAMPLE
    .\tools\dev\setup.ps1
.EXAMPLE
    .\tools\dev\setup.ps1 -From D:\Downloads\colosseum-assets-v1.zip
.EXAMPLE
    .\tools\dev\setup.ps1 -Godot "C:\Godot\Godot_v4.8-stable_win64_console.exe"
#>
[CmdletBinding()]
param(
    [string] $From,
    [string] $Godot,
    [switch] $SkipTests
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# --- find Godot -------------------------------------------------------------
if (-not $Godot) { $Godot = $env:GODOT }
if (-not $Godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $Godot = $cmd.Source }
}
if (-not $Godot) {
    # Common Windows spots, newest first.
    $guesses = @(
        "$env:USERPROFILE\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe",
        "$env:USERPROFILE\Downloads\Godot_v4.8-stable_win64_console.exe",
        "$env:LOCALAPPDATA\Programs\Godot\Godot_v4.8-stable_win64_console.exe",
        "C:\Program Files\Godot\Godot_v4.8-stable_win64_console.exe"
    )
    foreach ($g in $guesses) { if (Test-Path $g) { $Godot = $g; break } }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    Write-Host "Godot 4.8 not found." -ForegroundColor Red
    Write-Host "Download it from https://godotengine.org/download/archive/4.8-stable/ then either"
    Write-Host "  - pass it:        .\tools\dev\setup.ps1 -Godot <path-to-exe>"
    Write-Host "  - or set it once: `$env:GODOT = '<path-to-exe>'"
    exit 1
}
Write-Host "Godot: $Godot" -ForegroundColor Green

# --- 1. assets ---------------------------------------------------------------
Write-Host ""
Write-Host "[1/3] Restoring assets" -ForegroundColor Cyan
$fetch = Join-Path $PSScriptRoot 'fetch_assets.ps1'
if ($From) { & $fetch -From $From } else { & $fetch }
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# --- 2. import ---------------------------------------------------------------
Write-Host ""
Write-Host "[2/3] Importing (first run takes a few minutes - it bakes 4K textures)" -ForegroundColor Cyan
& $Godot --headless --path $root --import
if ($LASTEXITCODE -ne 0) {
    Write-Host "Import reported a non-zero exit. Check the log above." -ForegroundColor Yellow
}

# --- 3. tests ----------------------------------------------------------------
if (-not $SkipTests) {
    Write-Host ""
    Write-Host "[3/3] Running tests" -ForegroundColor Cyan
    $failed = $false
    foreach ($suite in 'res://tests/greybox_test.tscn', 'res://tests/combat_test.tscn') {
        Write-Host "  $suite"
        & $Godot --headless --path $root $suite
        if ($LASTEXITCODE -ne 0) { $failed = $true; Write-Host "    FAILED" -ForegroundColor Red }
    }
    if ($failed) { Write-Host "One or more suites failed." -ForegroundColor Red; exit 1 }
    Write-Host "  All suites passed." -ForegroundColor Green
}

Write-Host ""
Write-Host "Ready. Play with:" -ForegroundColor Green
Write-Host "    `"$Godot`" --path `"$root`" --resolution 1280x720" -ForegroundColor White
