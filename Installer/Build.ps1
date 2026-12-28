[CmdletBinding()]
param(
    [string]$Compiler = 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
    [string]$Originals,
    [string]$Adapted,
    [string]$SignatureSounds,
    [switch]$Sandbox,
    [switch]$StageOnly
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$manifest = Import-PowerShellDataFile "$repo\Release.psd1"
$output = Join-Path $repo 'dist'
$payload = Join-Path $repo 'build\Payload'

# Reject unlisted files even when a previous build left files in the staging folder.
function Assert-StagedFiles($folder, $names) {
    $actual = @(Get-ChildItem -LiteralPath $folder -Recurse -File -Force | ForEach-Object {
        $_.FullName.Substring($folder.Length + 1)
    })
    if ($actual.Count -ne $names.Count -or (Compare-Object $actual $names)) {
        throw "Unexpected file list in $folder"
    }
}

function Copy-Verified($src, $dst, $digest) {
    [void][IO.Directory]::CreateDirectory((Split-Path $dst))
    if (!(Test-Path -LiteralPath $dst) -or (Get-FileHash -LiteralPath $dst).Hash -ne $digest) {
        Copy-Item -LiteralPath $src -Destination $dst -Force
    }
    if ((Get-FileHash -LiteralPath $dst).Hash -ne $digest) { throw "Package mismatch $src" }
}

# Stage only the files shared by the Windows installer and editor ZIP.
$rows = foreach ($name in $manifest.Files) {
    $src = Join-Path "$repo\AirTrafficManager" $name
    $hash = (Get-FileHash -LiteralPath $src).Hash
    if ($manifest.Frozen.ContainsKey($name) -and $hash -ne $manifest.Frozen[$name]) {
        throw "Frozen runtime mismatch: $name"
    }
    Copy-Verified $src (Join-Path $payload $name) $hash
    [ordered]@{name = $name; hash = $hash}
}
if ($rows.Count -ne 26 -or $manifest.Frozen.Count -ne 2) { throw 'Check the release manifest' }
$rows | ConvertTo-Json | Set-Content "$payload\Files.json" -Encoding ascii
$hook = [regex]::Match([IO.File]::ReadAllText("$repo\InstallEditor.ps1"), '(?ms)^-- BEGIN AirTrafficManager EXTENSION.*?^-- END AirTrafficManager EXTENSION')
if (!$hook.Success) { throw 'Missing editor hook' }
$hook.Value | Set-Content "$payload\Loader.txt" -Encoding ascii
Assert-StagedFiles $payload ($manifest.Files + @('Files.json', 'Loader.txt'))
if ($StageOnly) { return }

if (!(Test-Path -LiteralPath $Compiler)) { throw "Inno Setup compiler not found at $Compiler" }
[void][IO.Directory]::CreateDirectory($output)
# Stage only the three pinned, byte-identical downloads and verified paint assets.
$assets = Join-Path $repo 'Installer Assets'
if (!$Originals) { $Originals = Join-Path $assets 'Aircraft' }
if (!$Adapted) { $Adapted = Join-Path $Originals 'Yak-40 Adapted Liveries' }
$offline = Join-Path $repo 'build\Offline'
[void][IO.Directory]::CreateDirectory($offline)
$archives = (Get-Content "$PSScriptRoot\Archives.json" -Raw | ConvertFrom-Json).PSObject.Properties
if (@($archives).Count -ne 3) { throw 'Expected three original archives' }
foreach ($archive in $archives) {
    $source = Join-Path $Originals $archive.Name
    $target = Join-Path $offline $archive.Name
    # Reassemble the numbered CAM parts in the build folder only.
    if ($archive.Name -eq 'Civil Aircraft Mod.zip' -and (Test-Path -LiteralPath "$source.001")) {
        $outputStream = [IO.File]::Create($target)
        try {
            for ($i = 1; $i -le 13; $i++) {
                $part = [IO.File]::OpenRead(('{0}.{1:D3}' -f $source, $i))
                try { $part.CopyTo($outputStream) } finally { $part.Dispose() }
            }
        } finally { $outputStream.Dispose() }
        if ((Get-FileHash -LiteralPath $target).Hash -ne $archive.Value) {
            throw 'CAM archive checksum mismatch. Check parts 001 through 013.'
        }
    } else {
        Copy-Verified $source $target $archive.Value
    }
}

$paints = Get-Content "$PSScriptRoot\YakPaints.json" -Raw | ConvertFrom-Json
foreach ($paint in $paints.PSObject.Properties) {
    Copy-Verified "$Adapted\$($paint.Name)" "$offline\Yak-40\$($paint.Name)" $paint.Value
}
Assert-StagedFiles "$offline\Yak-40" @($paints.PSObject.Properties.Name)

# Never source audio from the mixed working library.
if (!$SignatureSounds) {
    $SignatureSounds = Join-Path $assets 'Sounds\SignatureSounds.Com+Air+Traffic+Snippets\SignatureSounds.Com Air Traffic Snippets'
}
$clips = (Get-Content "$PSScriptRoot\SignatureSounds.json" -Raw | ConvertFrom-Json).PSObject.Properties
if (@($clips).Count -ne 25) { throw 'Expected 25 pinned SignatureSounds clips' }
foreach ($clip in $clips) {
    if ($clip.Name -notmatch '^Air Traffic Control [^\\/]+\.wav$') { throw 'Unexpected clip name' }
    Copy-Verified "$SignatureSounds\$($clip.Name)" "$offline\SignatureSounds\$($clip.Name)" $clip.Value
}
Assert-StagedFiles "$offline\SignatureSounds" @($clips.Name)

# Convert the full frames to the wizard bitmap format. The wizard viewport controls framing.
Add-Type -AssemblyName System.Drawing
foreach ($shot in '222412','224650','222512','224714','224918') {
    $frame=[Drawing.Image]::FromFile("$PSScriptRoot\Style\$shot.jpg")
    try {
        $bmp=[Drawing.Bitmap]::new(1440,810,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $canvas=[Drawing.Graphics]::FromImage($bmp)
        try {
            $canvas.InterpolationMode='HighQualityBicubic'
            $canvas.DrawImage($frame,0,0,1440,810)
            $bmp.Save("$offline\$shot.bmp",[Drawing.Imaging.ImageFormat]::Bmp)
        } finally { $canvas.Dispose(); $bmp.Dispose() }
    } finally { $frame.Dispose() }
}
$base='AirTrafficManager-'+$manifest.Candidate+'-Offline-Setup'
$argsList=@('/Q',"/O$output","/DVersion=$($manifest.Candidate)")
if($Sandbox){$argsList+='/DSandbox';$base+='-Sandbox'}
& $Compiler @argsList "/F$base" "$PSScriptRoot\Setup.iss"
if($LASTEXITCODE){throw 'Inno Setup compilation failed'}
$hash=(Get-FileHash "$output\$base.exe").Hash.ToLowerInvariant()
"$hash  $base.exe"|Set-Content "$output\$base.exe.sha256" -Encoding ascii
Write-Output "$output\$base.exe"
