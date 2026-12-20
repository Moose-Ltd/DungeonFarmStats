param(
    [string]$Path = "C:\Games\World of Warcraft\_forever_"
)

# Links this folder into the game's AddOns folder, so a /reload picks up every
# change. The game only loads the files the TOC lists. To remove the link without
# touching the files behind it: cmd /c rmdir "<AddOns>\DungeonFarmStats"

$ErrorActionPreference = "Stop"

$addons = Join-Path $Path "Interface\AddOns"
$target = Join-Path $addons "DungeonFarmStats"
if (-not (Test-Path $addons)) { throw "AddOns folder not found: $addons" }

if (Test-Path $target) {
    if ((Get-Item $target -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        Write-Host "Already linked: $target"
        exit 0
    }
    throw "$target exists and is not a link. Move it away first."
}

New-Item -ItemType Junction -Path $target -Target $PSScriptRoot | Out-Null
Write-Host "Linked $target -> $PSScriptRoot"
Write-Host "Restart the game once so it sees the new addon; after that /reload is enough."
