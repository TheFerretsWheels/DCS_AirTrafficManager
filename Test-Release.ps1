# Run from a source checkout. All installation tests use a disposable mock DCS root.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$manifest = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/Release.psd1"
$source = "$PSScriptRoot/AirTrafficManager"
$root = Join-Path $PSScriptRoot ('build/test-' + [guid]::NewGuid().ToString('N'))
$zip = Join-Path $root 'candidate.zip'
$extract = Join-Path $root 'unpacked'
$dcs = Join-Path $root 'DCS World'
$editor = Join-Path $dcs 'MissionEditor'
$hostFile = Join-Path $editor 'MissionEditor.lua'
$installed = Join-Path $editor 'modules/AirTrafficManager'
$helper = Join-Path $extract 'InstallEditor.ps1'
function Assert-IdenticalFiles($left, $right) {
    if ((Get-FileHash -LiteralPath $left).Hash -ne (Get-FileHash -LiteralPath $right).Hash) {
        throw "Unexpected bytes in $right"
    }
}
function Test-Rejection([string]$expected) {
    try { & $helper -DcsRoot $dcs }
    catch {
        if ($_.Exception.Message -notlike "*$expected*") { throw }
        return
    }
    throw "Missing expected rejection $expected"
}

[void](New-Item -ItemType Directory -Path $editor -Force)
try {
    & "$PSScriptRoot/InstallEditor.ps1" -BuildZip $zip
    Expand-Archive -LiteralPath $zip -DestinationPath $extract
    $items = @(Get-ChildItem -LiteralPath $extract -File -Force -Recurse)
    if ($items.Count -ne $manifest.Files.Count + 6) { throw 'Unexpected ZIP contents' }
    foreach ($item in 'InstallEditor.ps1','Release.psd1','README.md','CHANGELOG.md','CREDITS.md','LICENSE.txt') {
        Assert-IdenticalFiles "$PSScriptRoot/$item" "$extract/$item"
    }
    foreach ($name in $manifest.Files) {
        Assert-IdenticalFiles "$source/$name" "$extract/AirTrafficManager/$name"
    }
    $initial = "-- mock editor" + [Environment]::NewLine
    [IO.File]::WriteAllText($hostFile, $initial)
    & $helper -DcsRoot $dcs
    Assert-IdenticalFiles "$PSScriptRoot/LICENSE.txt" "$installed/LICENSE.txt"
    foreach ($name in $manifest.Files) {
        if ($name -like '*.lua' -and !(Select-String -LiteralPath "$installed/$name" -SimpleMatch 'Air Traffic Manager Freeware Licence v1.0' -Quiet)) {
            throw "Missing licence notice in $name"
        }
    }
    $after = [IO.File]::ReadAllText($hostFile)
    if (-not $after.StartsWith($initial) -or [regex]::Matches($after,'AirTrafficManager\.init').Count -ne 1) {
        throw 'Host registration failed'
    }
    foreach ($name in $manifest.Files) {
        Assert-IdenticalFiles "$source/$name" "$installed/$name"
    }
    & $helper -DcsRoot $dcs
    $backups = @(Get-ChildItem -LiteralPath $editor -Filter '*.bak')
    if ($backups.Count -ne 1 -or [IO.File]::ReadAllText($backups[0].FullName) -cne $initial -or
        [IO.File]::ReadAllText($hostFile) -cne $after) { throw 'Backup or reinstall failed' }

    [IO.File]::WriteAllText($hostFile, $after.Replace('AirTrafficManager EXTENSION','CIVIL TRAFFIC EXTENSION').Replace('AirTrafficManager.init','civil_traffic_me.init'))
    & $helper -DcsRoot $dcs
    if ([IO.File]::ReadAllText($hostFile) -cne $after) { throw 'Upgrade failed' }
    [IO.File]::AppendAllText($hostFile, 'require("AirTrafficManager.init")')
    Test-Rejection 'unmanaged'
    [IO.File]::WriteAllText($hostFile, '-- BEGIN AirTrafficManager EXTENSION')
    Test-Rejection 'incomplete'
    [IO.File]::WriteAllText($hostFile, $after)
    [IO.File]::AppendAllText("$extract/AirTrafficManager/Scripts/AirTraffic.lua", '-- changed')
    Test-Rejection 'Frozen runtime'
    Write-Output 'PASS - payload, install, backup, reinstall, migration, conflict and freeze checks.'
} finally {
    $expectedPath = [IO.Path]::GetFullPath($root)
    $parent = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'build'))
    if ([IO.Path]::GetDirectoryName($expectedPath) -eq $parent -and
        [IO.Path]::GetFileName($expectedPath) -match '^test-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $expectedPath -Recurse -Force
    }
}
