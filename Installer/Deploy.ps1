# Windows PowerShell 5.1 or later. Called by Setup and its registered uninstaller.
[CmdletBinding()]
param(
    [ValidateSet('Install','Update','Repair','Remove','Check','Rollback')][string]$Action,
    [string]$Dcs, [string]$Saved, [string]$Archives, [string]$Paints,
    [string]$Maintenance, [string]$Options = '', [string]$Payload, [switch]$RemoveExtras,
    [Parameter(Mandatory)][string]$Result
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$env:PSModulePath = Join-Path $PSHOME 'Modules'
if (!$Maintenance) { $Maintenance=$PSScriptRoot }
$state = Join-Path $Maintenance 'State'
$journal = Join-Path $state 'pending.json'
$ledger = Join-Path $state 'installation.json'
$work = Join-Path $state ('Work-' + [guid]::NewGuid().ToString('N'))
$history = Join-Path $state ('Backups\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$changes = New-Object Collections.ArrayList
$dirs = New-Object Collections.ArrayList
$ownedDirs = @{}
$keepWork = $false
$records = @{}
$messages = New-Object Collections.ArrayList
$encoding = [Text.Encoding]::GetEncoding(28591)
$selected = $Options -split ','
$counts = @{ written=0; removed=0; kept=0 }
$removing = $Action -in 'Remove','Check'
if ($removing) { $history=Join-Path $work 'Undo' }
if ($Action -eq 'Rollback') {
    if (Test-Path -LiteralPath $journal) {
        $undo = Get-Content -LiteralPath $journal -Raw -Encoding UTF8 | ConvertFrom-Json
        for ($i=$undo.files.Count-1; $i -ge 0; $i--) {
            $item=$undo.files[$i]
            if ($item.before) { [IO.File]::Copy($item.before,$item.path,$true) }
            else { [IO.File]::Delete($item.path) }
        }
        [IO.File]::Delete($journal)
    }
    [IO.File]::WriteAllText($Result,'Restored previous installation.')
    exit 0
}
function Write-Note($message) { [void]$messages.Add($message) }

function Resolve-Root([string]$path) {
    if ($path -notmatch '^[a-zA-Z]:[\\/]') { throw "Select a local folder: $path" }
    $full = [IO.Path]::GetFullPath($path).TrimEnd('\')
    if ($full.Length -lt 4) { throw "Select a folder, not a drive root." }
    return $full
}

# Never traverse a junction (including the old AirTrafficManager junction).
function Assert-PlainPath([string]$path) {
    while ($path -and $path.Length -gt 3) {
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -Force -LiteralPath $path
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "A junction or link requires manual review: $path"
            }
        }
        $path = [IO.Path]::GetDirectoryName($path)
    }
}
function Get-Target($name) {
    if ($name -notmatch '^(editor|saved)\\(.+)$' -or $name -match '[:/]|(^|\\)\.\.?(\\|$)') {
        throw "Invalid managed path: $name"
    }
    $prefix = $name.Split('\')[0]
    $rel = $name.Substring($prefix.Length+1)
    $root = if ($prefix -eq 'editor') { $module } else { $Saved }
    if ($prefix -eq 'saved' -and $rel -notmatch '^(Mods\\(aircraft\\Civil Aircraft Mod|tech\\Bell_206-L3|AirTrafficManager\\Custom Radio Audio)|Liveries\\(B206-L3|Yak-40))\\') {
        throw "Unexpected add-on path: $name"
    }
    $full = [IO.Path]::GetFullPath((Join-Path $root $rel))
    if (!$full.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)) { throw "Outside target: $full" }
    Assert-PlainPath $full
    return $full
}
function Ensure-Folder($path) {
    if ([IO.Directory]::Exists($path)) { return }
    Ensure-Folder ([IO.Path]::GetDirectoryName($path))
    [void][IO.Directory]::CreateDirectory($path)
    [void]$dirs.Add($path)
    if ($path.StartsWith($module+'\',[StringComparison]::OrdinalIgnoreCase) -or $path -eq $module -or
        $path.StartsWith($Saved+'\',[StringComparison]::OrdinalIgnoreCase)) { $ownedDirs[$path]=$true }
}
function File-Hash($path) {
    $hasher = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($path)
    try { return [BitConverter]::ToString($hasher.ComputeHash($stream)).Replace('-','') }
    finally { $stream.Dispose(); $hasher.Dispose() }
}

# Keep a preimage for every replaced or removed file. Replace within the same volume.
function Change-File($target, $source, $hash) {
    Ensure-Folder ([IO.Path]::GetDirectoryName($target))
    $copy = $null
    if ([IO.File]::Exists($target)) {
        [void][IO.Directory]::CreateDirectory($history)
        $copy = Join-Path $history ("{0:D4}-{1}" -f $changes.Count,[IO.Path]::GetFileName($target))
        [IO.File]::Copy($target,$copy)
        [IO.File]::AppendAllText((Join-Path $history 'paths.txt'),"$copy -> $target"+[Environment]::NewLine)
    }
    $entry = @{ path=$target; before=$copy }
    if (!$source) {
        [IO.File]::Delete($target)
        [void]$changes.Add($entry)
        $counts.removed++
        return
    }
    $temp = "$target." + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::Copy($source,$temp)
        if ((File-Hash $temp) -ne $hash) { throw "Copy verification failed: $target" }
        if ($copy) { [IO.File]::Replace($temp,$target,"$temp.bak") }
        else { [IO.File]::Move($temp,$target) }
        [void]$changes.Add($entry)
        $counts.written++
    } finally {
        foreach ($f in $temp,"$temp.bak") { if ([IO.File]::Exists($f)) { [IO.File]::Delete($f) } }
    }
}
# The pinned packages have stable file counts. Report only completed work.
$componentNames = @{editor='Mission Editor';cam='Civil Aircraft Mod';bell='Bell 206-L3';yak='Yak-40 business liveries';classic='Yak-40 adapted liveries';radio='SignatureSounds radio clips'}
$fileCounts = @{editor=27;cam=647;bell=35;yak=21;classic=16;radio=25}
$totalFiles = $fileCounts.editor + $fileCounts.radio
foreach ($part in 'cam','bell','yak','classic') {
    if ($selected -contains $part) { $totalFiles += $fileCounts[$part] }
}
$completed = 0
function Show-Status([int]$percent,[string]$detail) {
    [Console]::Out.WriteLine(('ATM|{0:D3}|{1}' -f $percent,$detail))
    [Console]::Out.Flush()
}
function Install-File($file,$name,$component) {
    if ($completed % 5 -eq 0 -or $component -ne $script:lastComponent) {
        Show-Status (50 + [math]::Floor(47*$completed/$totalFiles)) "Installing and verifying $($componentNames[$component])  ($completed of $totalFiles)"
        $script:lastComponent = $component
    }
    $script:completed++

    $target = Get-Target $name
    $hash = File-Hash $file
    $existing = if ([IO.File]::Exists($target)) { File-Hash $target }
    if ($component -ne 'editor' -and $existing -and (!$records.ContainsKey($name) -or
        ($records[$name].hash -ne $existing -and ($Action -ne 'Repair' -or $component -eq 'radio')))) {
        $counts.kept++
        return
    }
    if ($hash -ne $existing) { Change-File $target $file $hash }
    $records[$name] = [pscustomobject]@{name=$name;hash=$hash;component=$component}
}
function Install-Tree($from,$to,$component) {
    if (![IO.Directory]::Exists($from)) { throw "Missing component folder: $from" }
    foreach ($file in Get-ChildItem -LiteralPath $from -Recurse -File -Force) {
        Install-File $file.FullName ($to + '\' + $file.FullName.Substring($from.Length+1)) $component
    }
}
function Expand-Original($filename,$folder) {
    $expected = $archiveHashes.PSObject.Properties[$filename].Value
    $key = switch ($filename) {
        'Civil Aircraft Mod.zip' { 'cam' }
        'Bell_206-L3 AI.zip' { 'bell' }
        'Business_Yak40_skinpack1_rev2.7z' { 'yak' }
    }
    $start = @{cam=12;bell=43;yak=47}[$key]
    $span = @{cam=30;bell=3;yak=2}[$key]
    Show-Status $start "Checking $($componentNames[$key]) archive"
    $src = Join-Path $Archives $filename
    if (![IO.File]::Exists($src)) { throw "Missing $filename. The installer contents are incomplete." }
    $archive = $src
    if ((File-Hash $archive) -ne $expected) { throw "Unrecognized edition of $filename. Check your installer checksum." }
    $tar = "$env:SystemRoot\System32\tar.exe"
    if (![IO.File]::Exists($tar)) { throw 'Windows tar.exe is required to extract the optional mods.' }
    [void][IO.Directory]::CreateDirectory($folder)
    if ($filename -eq 'Civil Aircraft Mod.zip') {
        $inner = 'Civil Aircraft Mod V0.87.7z'
        & $tar -xf $archive -C $work $inner
        if ($LASTEXITCODE) { throw 'Could not extract CAM 0.87.' }
        $archive = Join-Path $work $inner
    }
    Show-Status $start "Extracting $($componentNames[$key])"
    # Read tar's verbose output directly. Do not turn its stderr progress into PowerShell errors.
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo.FileName = $tar
    $proc.StartInfo.Arguments = '-xvf "' + $archive + '" -C "' + $folder + '"'
    $proc.StartInfo.UseShellExecute = $false
    $proc.StartInfo.CreateNoWindow = $true
    $proc.StartInfo.RedirectStandardError = $true
    $count = 0
    $started = $false
    try {
        $started = $proc.Start()
        while ($null -ne ($line=$proc.StandardError.ReadLine())) {
            if ($line.StartsWith('x ') -and !$line.EndsWith('/')) {
                $count++
                if ($count % 8 -eq 0) {
                    $fraction = [math]::Min(1.0, $count/$fileCounts[$key])
                    Show-Status ($start+[math]::Floor($span*$fraction)) "Extracting $($componentNames[$key])  ($count files)"
                }
            }
        }
        $proc.WaitForExit()
        if ($proc.ExitCode) { throw "Could not extract $filename. Check Windows archive support and space." }
    } finally {
        if ($started -and !$proc.HasExited) { $proc.StandardError.ReadToEnd() | Out-Null; $proc.WaitForExit() }
        $proc.Dispose()
    }
}


function Get-EditorText {
    if (![IO.File]::Exists($bootstrap)) {
        if ($removing) { return }
        throw "DCS MissionEditor.lua was not found in $Dcs"
    }
    $before = $encoding.GetString([IO.File]::ReadAllBytes($bootstrap))
    $pattern = '(?ms)^-- BEGIN (CIVIL TRAFFIC|AirTrafficManager) EXTENSION\r?\n.*?^-- END \1 EXTENSION(?=\r?$)'
    $blocks = [regex]::Matches($before,$pattern)
    $markers = [regex]::Matches($before,'(?m)^-- (BEGIN|END) (CIVIL TRAFFIC|AirTrafficManager) EXTENSION')
    $other = [regex]::Replace($before,$pattern,'')
    if ($blocks.Count -gt 1 -or $markers.Count -ne 2*$blocks.Count -or $other -match '(civil_traffic_me|AirTrafficManager)\.init') {
        throw 'Multiple, incomplete or unmarked loaders. Review MissionEditor.lua before continuing.'
    }
    $nl = if ($before.Contains([Environment]::NewLine)) { [Environment]::NewLine } else { [string][char]10 }
    if ($removing) {
        if (!$blocks.Count) { return }
        $block = $blocks[0]
        $end = $block.Index+$block.Length
        if ($before.Substring($end).StartsWith($nl)) { $end += $nl.Length }
        $start = $block.Index
        if ($old.separator -and $end -eq $before.Length -and $before.Substring(0,$start).EndsWith($nl)) { $start -= $nl.Length }
        return $before.Remove($start,$end-$start)
    }
    $hook = [IO.File]::ReadAllText((Join-Path $Payload 'Loader.txt')).TrimEnd() -replace '\r?\n',$nl
    if ($blocks.Count) { return [regex]::Replace($before,$pattern,$hook) }
    $script:separator = ($before.Length -gt 0 -and !$before.EndsWith($nl))
    if ($separator) { $before += $nl }
    return $before+$hook+$nl
}
function Apply-Loader {
    if ($null -eq $after) { return }
    $newHost = Join-Path $work 'new-host'
    [IO.File]::WriteAllBytes($newHost,$encoding.GetBytes($after))
    $digest = File-Hash $newHost
    if ((File-Hash $bootstrap) -ne $digest) { Change-File $bootstrap $newHost $digest }
}

try {
    if (Get-Process DCS -ErrorAction SilentlyContinue) { throw 'Close DCS before changing Air Traffic Manager.' }
    Assert-PlainPath $state
    if (Test-Path -LiteralPath $journal) { throw 'An interrupted installation needs review. Check State\pending.json before continuing.' }
    $old = $null
    $separator = $false
    if (Test-Path -LiteralPath $ledger) {
        $old = Get-Content -LiteralPath $ledger -Raw -Encoding UTF8 | ConvertFrom-Json
        $separator = $old.separator
        foreach ($dir in $old.directories) { if ($dir) { $ownedDirs[$dir]=$true } }
        foreach ($row in $old.files) { $records[$row.name] = $row }
        if ($removing) { $Dcs = $old.dcs; $Saved = $old.saved }
    } elseif ($removing) { throw 'Installation manifest missing. Repair before uninstalling.' }
    $Dcs = Resolve-Root $Dcs
    $Saved = Resolve-Root $Saved
    if ($old -and ($Dcs -ne $old.dcs -or $Saved -ne $old.saved)) {
        throw 'Uninstall the existing copy before switching DCS installations or Saved Games profiles.'
    }
    if ($Dcs -eq $Saved) { throw 'Choose a separate Saved Games profile.' }
    $module = Join-Path $Dcs 'MissionEditor\modules\AirTrafficManager'
    $bootstrap = Join-Path $Dcs 'MissionEditor\MissionEditor.lua'
    $audio = Join-Path $Saved 'Mods\AirTrafficManager\Custom Radio Audio'
    Assert-PlainPath $bootstrap
    Assert-PlainPath $module
    $after = Get-EditorText
    if ($Action -eq 'Check') {
        foreach ($key in $records.Keys) { [void](Get-Target $key) }
        Write-Note 'Uninstall checks passed.'
        $code = 0
        return
    }
    [void][IO.Directory]::CreateDirectory($work)
    if ($removing) {
        Apply-Loader
        foreach ($item in $records.Values) {
            if ($item.component -ne 'editor' -and !$RemoveExtras) { continue }
            $dest = Get-Target $item.name
            if (![IO.File]::Exists($dest)) { continue }
            if ((File-Hash $dest) -eq $item.hash) { Change-File $dest $null $null }
            else { $counts.kept++; Write-Note "Preserved modified file $dest" }
        }
        Change-File $ledger $null $null
        # Remove only empty folders created by this installer. Never recurse into user content.
        foreach ($dir in ($ownedDirs.Keys | Sort-Object Length -Descending)) {
            if ($dir -eq $module -or $dir.StartsWith($module+'\',[StringComparison]::OrdinalIgnoreCase) -or
                $dir.StartsWith($Saved+'\',[StringComparison]::OrdinalIgnoreCase)) {
                try {
                    if ([IO.Path]::GetFullPath($dir) -ne $dir) { continue }
                    Assert-PlainPath $dir
                    [IO.Directory]::Delete($dir,$false)
                } catch {}
            }
        }
    } else {
        $archiveHashes = Get-Content "$PSScriptRoot\Archives.json" -Raw | ConvertFrom-Json
        Show-Status 10 "Verifying the editor files"
        Assert-PlainPath $audio
        $files = Get-Content -LiteralPath "$Payload\Files.json" -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($entry in $files) {
            $source = Join-Path $Payload $entry.name
            if ((File-Hash $source) -ne $entry.hash) { throw "Bad payload: $source" }
        }
        if ($selected -contains 'cam') {
            Expand-Original 'Civil Aircraft Mod.zip' "$work\CAM"
        }
        if ($selected -contains 'bell') {
            Expand-Original 'Bell_206-L3 AI.zip' "$work\Bell"
        }
        if ($selected -contains 'yak') {
            Expand-Original 'Business_Yak40_skinpack1_rev2.7z' "$work\Yak"
        }
        if ($selected -contains 'classic') {
            $paintsMap = Get-Content -LiteralPath "$PSScriptRoot\YakPaints.json" -Raw | ConvertFrom-Json
            foreach ($entry in $paintsMap.PSObject.Properties) {
                $source = Join-Path $Paints $entry.Name
                if (![IO.File]::Exists($source) -or (File-Hash $source) -ne $entry.Value) {
                    throw "Missing or different adapted Yak-40 paint: $source"
                }
            }
        }
        Install-File "$PSScriptRoot\LICENSE.txt" 'editor\LICENSE.txt' 'editor'
        foreach ($entry in $files) { Install-File "$Payload\$($entry.name)" "editor\$($entry.name)" 'editor' }
        if ($selected -contains 'cam') {
            Install-Tree "$work\CAM\Civil Aircraft Mod" 'saved\Mods\aircraft\Civil Aircraft Mod' 'cam'
        }
        if ($selected -contains 'bell') {
            Install-Tree "$work\Bell\Bell_206-L3 AI\tech\Bell_206-L3" 'saved\Mods\tech\Bell_206-L3' 'bell'
            Install-Tree "$work\Bell\Bell_206-L3 AI\Liveries\B206-L3" 'saved\Liveries\B206-L3' 'bell'
        }
        if ($selected -contains 'yak') {
            Install-Tree "$work\Yak\Business_Yak40_skinpack1_rev2\Liveries\Yak-40" 'saved\Liveries\Yak-40' 'yak'
        }
        if ($selected -contains 'classic') {
            foreach ($entry in $paintsMap.PSObject.Properties) {
                Install-File "$Paints\$($entry.Name)" "saved\Liveries\Yak-40\$($entry.Name)" 'classic'
            }
        }
        Ensure-Folder $audio
        $clips = Get-Content "$PSScriptRoot\SignatureSounds.json" -Raw | ConvertFrom-Json
        foreach ($clip in $clips.PSObject.Properties) {
            $source = Join-Path "$Archives\SignatureSounds" $clip.Name
            if ((File-Hash $source) -ne $clip.Value) { throw "Bad SignatureSounds clip: $($clip.Name)" }
            Install-File $source ("saved\Mods\AirTrafficManager\Custom Radio Audio\" + $clip.Name) 'radio'
        }
        Show-Status 98 "Updating the Mission Editor loader"
        Apply-Loader
        $manifest = [ordered]@{dcs=$Dcs;saved=$Saved;separator=$separator;directories=@($ownedDirs.Keys | Sort-Object);files=@($records.Values|Sort-Object name)}
        $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$work\state.json" -Encoding UTF8
        Change-File $ledger "$work\state.json" (File-Hash "$work\state.json")
    }
    if (!$removing -and $Maintenance -ne $PSScriptRoot) {
        @{files=@($changes)} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $journal -Encoding UTF8
    }
    Write-Note "Written $($counts.written), removed $($counts.removed), preserved $($counts.kept)."
    if (!$removing -and (Test-Path -LiteralPath $history)) { Write-Note "Backups: $history" }
    $code = 0
} catch {
    Write-Note $_.Exception.Message
    $code = 1
    for ($i=$changes.Count-1; $i -ge 0; $i--) {
        $entry = $changes[$i]
        try {
            if ($entry.before) { [IO.File]::Copy($entry.before,$entry.path,$true) }
            else { [IO.File]::Delete($entry.path) }
        } catch { $keepWork=$true; Write-Note "Rollback requires review: $($entry.path) -- $history" }
    }
    for ($i=$dirs.Count-1; $i -ge 0; $i--) {
        try { [IO.Directory]::Delete($dirs[$i],$false) } catch {}
    }
} finally {
    if (!$keepWork -and [IO.Directory]::Exists($work) -and [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($work)) -eq $state -and
        [IO.Path]::GetFileName($work) -match '^Work-[0-9a-f]{32}$') {
        try { Remove-Item -LiteralPath $work -Recurse -Force } catch { Write-Note "Temporary files remain in $work" }
    }
    [IO.File]::WriteAllLines($Result,[string[]]$messages,[Text.Encoding]::UTF8)
}
exit $code
