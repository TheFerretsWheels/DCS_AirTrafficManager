# Air Traffic Manager

Air Traffic Manager adds civilian AI flights to DCS World missions. Configure traffic in the Mission Editor, save the mission and fly. The editor adds the startup trigger and both runtime scripts automatically.

**Release 1.0** for Windows. Tested with DCS World 2.9.34.31370 on Caucasus. Other terrains and DCS builds may differ in airport data and AI behaviour.

## Licence

[Air Traffic Manager Freeware Licence v1.0](LICENSE.txt) applies to the original project code. You can use, modify and share it free of charge with attribution, host free multiplayer sessions and monetise gameplay videos or streams. Keep the script notices when sharing free missions.

Selling the mod, putting it behind a paywall or including it in a paid product, mission or campaign requires prior written permission. [Third-party content](CREDITS.md) has its own terms.

## Windows installer

Download **AirTrafficManager-1.0-Offline-Setup.exe** from [Releases](https://github.com/TheFerretsWheels/DCS_AirTrafficManager/releases) and run it with DCS closed. Check the DCS game root and the matching Saved Games profile. Setup includes all four packages and unticks detected aircraft mods and complete livery packs. Clear all four boxes to skip installing additional aircraft and liveries. The illustrated PDF guide is available separately. Use Windows Installed apps to uninstall. The installer backs up changes under Program Files\Air Traffic Manager\State.

See [Windows setup and third-party options](https://github.com/TheFerretsWheels/DCS_AirTrafficManager/blob/main/Installer/README.md) for installation and maintenance instructions. Use one installation method.

## Alternative PowerShell installation

1. Close DCS. Extract the editor ZIP or GitHub source archive and open the folder containing InstallEditor.ps1. Keep the files together.
2. Back up any existing custom editor module. Open PowerShell in the extracted folder with permission to write to your DCS installation.
3. Run the following command, adjusting the DCS root if necessary.

```powershell
.\InstallEditor.ps1 -DcsRoot 'C:\Program Files\Eagle Dynamics\DCS World'
```

The helper installs 24 Lua files, two icons and the licence under `MissionEditor\modules\AirTrafficManager`. It adds a marked loader to `MissionEditor\MissionEditor.lua` and backs up that file beside the original when the loader changes. It leaves Saved Games alone. If you already have an unmarked manual loader, remove that loader after making a backup, then rerun the helper.

DCS updates or repairs can replace the editor loader. If the toolbar button disappears, close DCS and run the helper again. Update existing missions by opening Air Traffic Manager and saving each mission again.

## First mission

1. Open a copy of a mission, click the twin-aircraft toolbar button and tick **Enable managed flights** on **General**.
2. In **Aircraft**, choose an installed type and a livery. For a simple first flight try the native Yak-40.
3. In **Flight types**, start with domestic flights alone. Enable two suitable airports in **Airports** and choose a distance range that includes their separation. The departure and arrival must be compatible with the aircraft and coalition.
4. For inbound and outbound traffic, place the corresponding entry and exit zones in **Zones**. Flyovers need both. Add avoidance zones if needed.
5. Check **Review**. Resolve validation errors, then save the mission in DCS with the panel open. Reopen the mission to check the settings.
6. Fly and open **F10 → Other → Air Traffic Manager**. Nearby traffic lists up to 20 flights within 75 NM. Local frequencies show the nearest active hub per channel. Reports last 15 seconds.

To disable traffic, clear **Enable managed flights** and save the mission. Keep a copy of the original mission when upgrading older traffic configurations.

## Aircraft and radio

- The extension uses aircraft registered with DCS. When using the PowerShell helper, install optional aircraft separately. The Civil Aircraft Mod (CAM) and Bell 206-L3 are optional. No extra aircraft junction or registration file is needed.
- The native aircraft ID is `Yak-40`. Install compatible paints in `Saved Games\DCS\Liveries\Yak-40`. Restart DCS after installing aircraft or liveries. A mission using third-party types needs those types available where it runs.
- Helicopters fly domestic routes up to 150 NM. B727, B737 and B757 arrivals need at least 3,000 m of runway. Large aircraft require more than 3,000 m. Parking, coalition and terrain checks can further limit routes.
- In **Comms**, configure AM frequencies and optionally enable **Play custom radio audio**. Place PCM WAV or Vorbis OGG clips directly in `Saved Games\DCS\Mods\AirTrafficManager\Custom Radio Audio`. Set the minimum and maximum gaps for each traffic band and save. A hub needs nearby traffic within 75 NM. Hubs at least 125 NM apart can transmit simultaneously on the same frequency. Tune the appropriate radio and check reception near the hub.
- The offline installer includes 25 SignatureSounds clips. The editor ZIP contains the extension, installation helper and documentation only. See [credits](CREDITS.md).

## Troubleshooting

Use **Advanced → Enable diagnostic logging** and search `Saved Games\DCS\Logs\dcs.log` for `AirTrafficManager`. Include the DCS version, terrain, flight ID and relevant log excerpts in a bug report. Remove personal information first.

DCS AI can continue a landing after receiving a speed, go-around or diversion request. A logged command does not confirm compliance. Runway stopping distances are estimates. Some third-party aircraft report damage model errors even when they fly successfully. See the [release notes](CHANGELOG.md) for changes.

## Manual removal for PowerShell installations

Close DCS and back up the current editor script. In `MissionEditor\MissionEditor.lua`, remove only the lines from `-- BEGIN AirTrafficManager EXTENSION` through `-- END AirTrafficManager EXTENSION`, inclusive. Remove the `MissionEditor\modules\AirTrafficManager` folder. Avoid restoring an old editor file over a newer DCS version. Disable traffic and resave missions first if you want to stop their embedded runtime.
