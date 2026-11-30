<#
.SYNOPSIS
    Links this checkout into the WoW Forever AddOns folder (a directory junction, no admin rights needed),
    so /reload in game picks up local changes.
.EXAMPLE
    ./tools/link-addon.ps1 -WowPath "D:\games\World of Warcraft\_forever_"
#>
param(
    [string]$WowPath = "D:\games\World of Warcraft\_forever_"
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$target = Join-Path $WowPath "Interface\AddOns\ForeverGuides"

if (Test-Path $target) {
    $item = Get-Item $target -Force
    if ($item.LinkType -eq "Junction") {
        Write-Host "Already linked: $target -> $($item.Target)"
        return
    }
    throw "$target exists and is not a junction. Remove or rename it first."
}

New-Item -ItemType Junction -Path $target -Target $repo | Out-Null
Write-Host "Linked $target -> $repo"
