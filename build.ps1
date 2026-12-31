# Builds build\FuryOfTheFurries.exe. The first time it also downloads Godot into tools\godot.
# Works in the PowerShell that comes with Windows. rebuild.bat runs it with a double-click.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$tools = "$root\tools\godot"
$godot = "$tools\Godot_v4.8-stable_win64_console.exe"
$exe = "$root\build\FuryOfTheFurries.exe"

# Official Godot downloads, each with its SHA-512 from Godot's own list, and the files wanted from them
$site = 'https://github.com/godotengine/godot-builds/releases/download/4.8-stable'
$downloads = @(
  @{ name = 'Godot_v4.8-stable_win64.exe.zip'; size = '70 MB'
     sha = '77434f7784af1cdec189904028a8ba1fe491c101d95eed480f9fe09d960eb33c06bd1115b03f5ad70a644315973b869296eb1cc9b8be45940b0acce4a0dd9b7a'
     files = 'Godot_v4.8-stable_win64.exe', 'Godot_v4.8-stable_win64_console.exe' },
  @{ name = 'Godot_v4.8-stable_export_templates.tpz'; size = '1.4 GB'
     sha = '1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307'
     files = 'windows_release_x86_64.exe', 'windows_debug_x86_64.exe' }
)

function Get-Sha512($path) {
  $hash = [Security.Cryptography.SHA512]::Create(); $stream = [IO.File]::OpenRead($path)
  try { -join ($hash.ComputeHash($stream) | ForEach-Object { $_.ToString('x2') }) } finally { $stream.Dispose(); $hash.Dispose() }
}

function Install-Godot($item) {
  $missing = @($item.files | Where-Object { -not (Test-Path "$tools\$_") })
  if ($missing.Count -eq 0) { return }
  New-Item -ItemType Directory -Force $tools | Out-Null
  $file = "$tools\$($item.name)"
  Write-Host "Downloading $($item.name) ($($item.size)). This is only needed once."
  # an interrupted download carries on where it stopped
  & "$env:SystemRoot\System32\curl.exe" --location --fail --retry 3 --continue-at - --output $file "$site/$($item.name)"
  $result = $LASTEXITCODE
  if (-not (Test-Path $file)) { throw "Could not download $($item.name). Check the internet connection and try again." }
  Write-Host 'Checking the download...'
  if ((Get-Sha512 $file) -ne $item.sha) {
    if ($result -ne 0) { throw "The download of $($item.name) stopped early. Run this again to carry on." }
    Remove-Item $file; throw "$($item.name) was damaged and has been removed. Run this again."
  }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $zip = [IO.Compression.ZipFile]::OpenRead($file)
  try {
    foreach ($name in $missing) {
      $entry = $zip.Entries | Where-Object { $_.Name -eq $name } | Select-Object -First 1
      if (-not $entry) { throw "$name is not in $($item.name)." }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, "$tools\$name.part", $true)
      Move-Item "$tools\$name.part" "$tools\$name"
    }
  } finally { $zip.Dispose() }
  Remove-Item $file
}

foreach ($item in $downloads) { Install-Godot $item }

New-Item -ItemType Directory -Force "$root\build" | Out-Null
Write-Host 'Building the game...'
$ErrorActionPreference = 'Continue'      # Godot prints harmless messages about the music the first time
& $godot --headless --path "$root\game" --import
& $godot --headless --path "$root\game" --export-release Windows $exe
$result = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($result -ne 0 -or -not (Test-Path $exe)) { throw 'The build failed. The messages above say why.' }
Write-Host "Built $exe"
