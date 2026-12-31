# Rebuilds build\FuryOfTheFurries.exe. Run from anywhere: pwsh build.ps1
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$godot = "$root\tools\godot\Godot_v4.8-stable_win64_console.exe"
if (-not (Test-Path $godot)) { throw "Godot is missing from tools\godot. README.md says which files to put there." }
New-Item -ItemType Directory -Force "$root\build" | Out-Null
& $godot --headless --path "$root\game" --import
& $godot --headless --path "$root\game" --export-release Windows "$root\build\FuryOfTheFurries.exe"
if ($LASTEXITCODE -ne 0) { throw "Export failed" }
Get-Item "$root\build\FuryOfTheFurries.exe"
