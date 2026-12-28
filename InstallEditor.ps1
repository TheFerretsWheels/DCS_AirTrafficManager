# PowerShell deployment helper for the editor module. Aircraft are installed separately.
[CmdletBinding()]
param(
    [switch]$RuntimeOnly,
    [string]$BuildZip,
    [string]$DcsRoot = 'C:\Program Files\Eagle Dynamics\DCS World'
)

$ErrorActionPreference = 'Stop'
$editor = Join-Path $DcsRoot 'MissionEditor'
$bootstrap = Join-Path $editor 'MissionEditor.lua'
$destination = Join-Path $editor 'modules\AirTrafficManager'
$source = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot 'AirTrafficManager')).Path

# Keep non-runtime files outside DCS. Validate the candidate before writing.
$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Release.psd1')
$required = $manifest.Files
if ($required.Count -ne 26 -or ($required | Sort-Object -Unique).Count -ne $required.Count) {
    throw 'Incomplete or duplicate payload entries.'
}
foreach ($name in $manifest.Frozen.Keys) {
    if ($name -notin $required -or (Get-FileHash -LiteralPath (Join-Path $source $name)).Hash -ne $manifest.Frozen[$name]) {
        throw "Frozen runtime differs from $($manifest.Runtime) in $name"
    }
}

foreach ($relative in $required) {
    if ($relative -notmatch '^(?:(?:panels|Scripts)\\[A-Za-z]+\.lua|Images\\traffic(?:_active)?\.png|[A-Za-z]+\.lua)$') {
        throw "Invalid payload path $relative"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $source $relative) -PathType Leaf)) {
        throw "Missing package file $relative"
    }
}

# Build without a DCS installation. The same allowlist controls packaging and installation.
if ($BuildZip) {
    if ($RuntimeOnly) { throw 'BuildZip and RuntimeOnly are separate operations.' }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BuildZip)
    if (Test-Path -LiteralPath $output) { throw "Choose a new ZIP filename. Already exists at $output" }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($output))
    $zip = [IO.Compression.ZipFile]::Open($output, [IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($item in 'InstallEditor.ps1', 'Release.psd1', 'README.md', 'CHANGELOG.md', 'CREDITS.md','LICENSE.txt') {
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $PSScriptRoot $item), $item)
        }
        foreach ($relative in $required) {
            $file = Join-Path $source $relative
            $name = 'AirTrafficManager/' + $relative.Replace('\', '/')
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file, $name)
        }
    } catch {
        $zip.Dispose()
        [IO.File]::Delete($output)
        throw
    } finally {
        $zip.Dispose()
    }
    Write-Output "Created $output"
    return
}

if (-not (Test-Path -LiteralPath $bootstrap -PathType Leaf)) {
    throw "Cannot find the DCS editor at $bootstrap"
}

if ((Get-Process DCS -ErrorAction SilentlyContinue)) {
    throw 'Close DCS before installing the editor extension.'
}

if ($RuntimeOnly) {
    if (-not (Test-Path -LiteralPath (Join-Path $destination 'init.lua'))) {
        throw 'Install the complete AirTrafficManager package first.'
    }

    $files = @(Get-Item -LiteralPath (Join-Path $source 'Scripts\AirTraffic.lua'))
} else {
    $files = @(foreach ($relative in $required) { Get-Item -LiteralPath (Join-Path $source $relative) })

    # Preserve the host script byte for byte outside our own marked block.
    $encoding = [System.Text.Encoding]::GetEncoding(28591)
    $before = $encoding.GetString([IO.File]::ReadAllBytes($bootstrap))
    $pattern = '(?ms)^-- BEGIN (CIVIL TRAFFIC|AirTrafficManager) EXTENSION\r?\n.*?^-- END \1 EXTENSION(?=\r?$)'
    $blocks = [regex]::Matches($before, $pattern)
    $markers = [regex]::Matches($before, '(?m)^-- (BEGIN|END) (CIVIL TRAFFIC|AirTrafficManager) EXTENSION')
    if ($blocks.Count -gt 1 -or $markers.Count -ne 2 * $blocks.Count) {
        throw 'Multiple or incomplete editor registration blocks. Check MissionEditor.lua.'
    }

    $hook = @"
-- BEGIN AirTrafficManager EXTENSION
-- Copyright (c) 2026 TheFerretsWheels | Air Traffic Manager Freeware Licence v1.0
-- https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/LICENSE.txt
do
    local ok, err = pcall(require, "AirTrafficManager.init")
    if not ok then
        pcall(function()
            local log = require("log")
            log.write("AirTrafficManager", log.ERROR, tostring(err))
        end)
    end
end
-- END AirTrafficManager EXTENSION
"@
    # Refuse an extra unmanaged loader even when the managed block is valid.
    if ([regex]::Replace($before, $pattern, '') -match '(civil_traffic_me|AirTrafficManager)\.init') {
        throw 'An unmanaged editor registration already exists.'
    }
    if ($blocks.Count -eq 1) {
        $after = [regex]::Replace($before, $pattern, $hook)
    } else {
        $after = $before + [Environment]::NewLine + $hook + [Environment]::NewLine
    }
}

$licence = Get-Item -LiteralPath "$PSScriptRoot\LICENSE.txt"
$files += $licence

# Recreate the package layout, copying only changed files.
foreach ($file in $files) {
    $relativePath = if ($file.FullName -eq $licence.FullName) { 'LICENSE.txt' }
                    else { $file.FullName.Substring($source.Length + 1) }
    $target = Join-Path $destination $relativePath
    $expected = (Get-FileHash -LiteralPath $file.FullName).Hash

    if (-not (Test-Path -LiteralPath $target) -or (Get-FileHash -LiteralPath $target).Hash -ne $expected) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
    }

    if ((Get-FileHash -LiteralPath $target).Hash -ne $expected) {
        throw "Mismatch $target"
    }
}

# Activate only after the new package has been verified.
if (-not $RuntimeOnly -and $before -cne $after) {
    $backup = "$bootstrap.AirTrafficManager.$(Get-Date -Format 'yyyyMMddHHmmssfff').bak"
    $staged = "$bootstrap.$([guid]::NewGuid()).tmp"
    [IO.File]::WriteAllBytes($staged, $encoding.GetBytes($after))
    [IO.File]::Replace($staged, $bootstrap, $backup)
    Write-Output "Original editor script saved to $backup"
}

Write-Output "Verified $($files.Count) AirTrafficManager files"
