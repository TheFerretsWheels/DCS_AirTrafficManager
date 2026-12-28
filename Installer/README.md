# Air Traffic Manager for Windows

## Install

Setup displays the [Air Traffic Manager Freeware Licence v1.0](../LICENSE.txt) before installation. It saves LICENSE.txt in both the maintenance folder and the installed Mission Editor module. Third-party terms still apply.

1. Close DCS and run **AirTrafficManager-1.0-Offline-Setup.exe**. The installer is unsigned. Verify its SHA-256 against the supplied checksum.
2. Confirm the game folder and the matching Saved Games profile. Browse if you use a different administrator account, a redirected profile or a custom DCS location.
3. Setup unticks installed aircraft mods and complete Yak-40 packs in the selected profile. Partial Yak-40 packs stay selected. If the Bell is installed but missing paints, tick it again to add them. No separate downloads, archive selection or manual copying are needed.
4. Allow about 8 GB free for extraction and installation. Setup can take several minutes. The PDF guide is distributed separately. Setup supplies 25 SignatureSounds clips in the Custom Radio Audio folder. Turn on Play custom radio audio in Comms to use them.
5. Open a copy of a mission, click the twin-aircraft button and save with the panel open. Follow the illustrated guide to create your first route.

## Included third-party options

The Civil Aircraft Mod 0.87, Bell 206-L3 AI with four paints, seven Business Jet paints and four adapted Yak-40 paints are third-party content. Their authors' terms apply. Use the stock DCS Yak-40. The old flyable Yak_40 plugin is not included. Some third-party aircraft can produce damage model warnings in DCS.

Setup uses Windows PowerShell 5.1 and Windows tar.exe with 7z support for the bundled archives. It rejects junctions on managed paths. Remove obsolete duplicate aircraft plugins before installing replacements. One DCS installation and profile are managed at a time. Existing independent add-on files are skipped. A manual Air Traffic Manager installation is adopted when its recognised module and marked loader are present.

## Maintenance

- Run the offline setup again and choose **Update or reinstall** or **Repair**. Both verify the editor module and restore its loader after DCS updates. Select an optional component again to restore missing files from the installer itself. Repair also replaces altered installer-owned optional files. Unchecked components stay installed.
- Use **Windows Settings → Apps → Installed apps → Air Traffic Manager for DCS World → Uninstall**. You can also run unins000.exe in Program Files\Air Traffic Manager. Select **No** at the third-party removal prompt to keep the add-ons. **Yes** removes only unmodified optional files and SignatureSounds clips owned by this installation.
- Modified module files, independently installed paints, personal audio and missions are preserved. Removing the extension does not disable previously saved flight scripts in missions. Disable traffic and resave first if needed.
- The active ledger and timestamped backup folders are under Program Files\Air Traffic Manager\State. Backups remain after removal. Each paths.txt maps backup files to their original paths. Do not restore an old MissionEditor.lua over a newer DCS release.
- Setup handles normal deployment failures by restoring replaced files. A power interruption is different. If State\pending.json remains, inspect the ledger, backups and setup log before attempting recovery.

## Build on Windows

Install Inno Setup 6. Run these commands from the repository root in PowerShell.

```powershell
# Stage the editor payload only. No aircraft or audio files are required.
.\Installer\Build.ps1 -StageOnly

.\Installer\Build.ps1
```

Use a full Git checkout. The build reads Installer Assets/Aircraft and Installer Assets/Sounds. Keep all 13 numbered CAM parts together. The build joins them in build/Offline and checks the original ZIP hash. The Bell and business Yak-40 archives remain intact. You can override the paths with -Originals, -Adapted and -SignatureSounds. The adapted paint folder must contain the four directories listed in YakPaints.json. The free audio folder must contain the 25 WAV files in SignatureSounds.json. Setup verifies each input against its pinned SHA-256 digest.

The compiler writes the offline EXE and checksum to `dist`. The uninstaller is generated on each target PC and uses its local installation records. Keep sandbox builds and uninstallers out of GitHub releases.
