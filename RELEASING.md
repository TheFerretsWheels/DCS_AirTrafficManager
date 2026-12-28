# Building Air Traffic Manager

## Source and release files

The repository contains the editor module, Windows installer source, artwork, checksums and release tools. The guide PDF and pinned third-party inputs are in the project. Keep paid audio, missions, generated installers and working folders outside Git. Check permission for public source redistribution before pushing.

The 26 entries in `Release.psd1` define the editor payload. Preserve the case and bytes of `Scripts/AirTrafficData.Lua` and `Scripts/AirTraffic.lua`. DCS adds mission-specific data to the catalogue when saving a mission.

## Build and test on Windows

Close DCS and use PowerShell from the repository root. The test creates its own temporary editor installation under `build`.

```powershell
.\Test-Release.ps1
$release = Import-PowerShellDataFile .\Release.psd1
$zip = ".\dist\AirTrafficManager-$($release.Candidate).zip"
.\InstallEditor.ps1 -BuildZip $zip
Get-FileHash -Algorithm SHA256 -LiteralPath $zip
```

The ZIP builder refuses to overwrite an existing file. Publish the checksum of the actual uploaded archive. ZIP timestamps can change between builds. Use the versioned release ZIP for installation. A GitHub source archive also includes development tests and these notes.

## Windows setup

Run `./Installer/Build.ps1` with Inno Setup 6 installed. See [installer notes](Installer/README.md). Once distribution permissions are confirmed, attach the production EXE and its SHA-256 checksum to the GitHub release. Keep the optional PowerShell ZIP separate. Never publish a sandbox executable, local archives, working folders, backup paint folders or installation records.

The Windows setup stages the 26-file payload, LICENSE.txt, the loader and an integrity manifest. It stores a per-machine installation ledger for repair and uninstall. Test on a separate profile before publishing. Check repair after a DCS update, removal with and without optional components and retention of modified files.

## Publication review

Before public release, review the freeware licence and verify redistribution rights for the bundled aircraft and liveries, audio clips, toolbar icons and catalogue references. Run a native-only DCS smoke test and a save/reload test on a copy of an existing mission. Multiplayer testing remains outstanding.

To change flight behaviour later, start a new development revision, retest and update the frozen digests deliberately. Do not refresh hashes as a routine build step.
