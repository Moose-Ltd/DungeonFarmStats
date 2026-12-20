# Builds dist\DungeonFarmStats-<version>.zip for CurseForge: the files the TOC
# lists, the TOC without its development lines, the textures, the icon and the licence.

$ErrorActionPreference = "Stop"

$name = "DungeonFarmStats"
$toc = Get-Content (Join-Path $PSScriptRoot "$name.toc")
$keep = $true
$lines = foreach ($line in $toc) {
    if ($line -eq "#@do-not-package@") { $keep = $false }
    elseif ($line -eq "#@end-do-not-package@") { $keep = $true }
    elseif ($keep) { $line }
}
$version = ($lines | Where-Object { $_ -match '^## Version:' }) -replace '^## Version:\s*', ''
if (-not $version) { throw "No ## Version line in $name.toc" }

$stage = Join-Path ([IO.Path]::GetTempPath()) ("$name-" + [guid]::NewGuid().ToString("N"))
$folder = Join-Path $stage $name
New-Item -ItemType Directory -Force $folder | Out-Null
try {
    [IO.File]::WriteAllLines((Join-Path $folder "$name.toc"), [string[]]$lines)
    foreach ($file in "LICENSE", "icon.png") { Copy-Item (Join-Path $PSScriptRoot $file) $folder }
    foreach ($file in $lines | Where-Object { $_ -match '\.lua$' } | ForEach-Object { $_.Replace("\", "/") }) {
        $to = Join-Path $folder $file
        New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
        Copy-Item (Join-Path $PSScriptRoot $file) $to
    }
    Copy-Item -Recurse (Join-Path $PSScriptRoot "Art") (Join-Path $folder "Art")
    $dist = Join-Path $PSScriptRoot "dist"
    New-Item -ItemType Directory -Force $dist | Out-Null
    $zip = Join-Path $dist "$name-$version.zip"
    if (Test-Path $zip) { Remove-Item -Force $zip }
    # Not Compress-Archive: Windows PowerShell writes backslashes in paths, which some unzippers reject.
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::Open($zip, "Create")
    try {
        foreach ($file in Get-ChildItem -Recurse -File $stage) {
            $entry = $file.FullName.Substring($stage.Length + 1).Replace("\", "/")
            [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $entry) | Out-Null
        }
    } finally { $archive.Dispose() }
} finally {
    Remove-Item -Recurse -Force $stage
}
Write-Host "Built $zip"
