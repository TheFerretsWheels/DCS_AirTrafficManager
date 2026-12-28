[Setup]
AppName=Air Traffic Manager
AppVersion={#Version}
LicenseFile=..\LICENSE.txt
AppCopyright=Copyright (c) 2026 TheFerretsWheels
VersionInfoVersion={#Version}.0.0
VersionInfoProductVersion={#Version}.0.0
SetupIconFile=Style\AirTrafficManager.ico
UninstallDisplayIcon={app}\AirTrafficManager.ico
AppPublisher=TheFerretsWheels
AppPublisherURL=https://github.com/TheFerretsWheels/DCS_AirTrafficManager
AppSupportURL=https://github.com/TheFerretsWheels/DCS_AirTrafficManager/issues
#ifdef Sandbox
AppId=ATM-Sandbox-Only
DefaultDirName={src}\SandboxMaintenance
PrivilegesRequired=lowest
CreateUninstallRegKey=no
#else
AppId=TheFerretsWheels.DCS.AirTrafficManager
DefaultDirName={autopf}\Air Traffic Manager
PrivilegesRequired=admin
#endif
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableWelcomePage=no
WizardStyle=modern
WizardSizePercent=124
[LangOptions]
DialogFontName=Segoe UI
DialogFontSize=10
[Setup]
MinVersion=10.0
Compression=lzma2
SolidCompression=no
UninstallDisplayName=Air Traffic Manager for DCS World
UninstallFilesDir={app}
SetupLogging=yes
CloseApplications=no
RestartApplications=no
AllowCancelDuringInstall=no
OutputDir=..\dist
[Messages]
WelcomeLabel1=Air Traffic Manager
WelcomeLabel2=Close DCS before continuing. Setup includes 25 SignatureSounds radio clips and optional aircraft and liveries.%n%nYour missions and personal audio files will be preserved.
FinishedHeadingLabel=Ready to fly
FinishedLabel=Open a mission in DCS and click the twin-aircraft button. Configure traffic, then save the mission with the panel open.%n%nRun Setup again to repair after a DCS update.

[Files]
Source: "..\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "Style\AirTrafficManager.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\Offline\222512.bmp"; DestDir: "{tmp}"; Flags: dontcopy
Source: "..\build\Offline\224714.bmp"; DestDir: "{tmp}"; Flags: dontcopy
Source: "..\build\Offline\224918.bmp"; DestDir: "{tmp}"; Flags: dontcopy
Source: "..\build\Payload\*"; DestDir: "{tmp}\Payload"; Flags: recursesubdirs dontcopy
Source: "Deploy.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "YakPaints.json"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CREDITS.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "README.md"; DestDir: "{app}"; DestName: "Windows-Setup.md"; Flags: ignoreversion

Source: "Archives.json"; DestDir: "{tmp}"; Flags: dontcopy
Source: "SignatureSounds.json"; DestDir: "{tmp}"; Flags: dontcopy
Source: "..\build\Offline\SignatureSounds\*.wav"; DestDir: "{tmp}\SignatureSounds"; Flags: dontcopy
Source: "..\build\Offline\222412.bmp"; DestDir: "{tmp}"; Flags: dontcopy
Source: "..\build\Offline\224650.bmp"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Style\Montserrat.ttf"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Style\SourceSans3.ttf"; DestDir: "{tmp}"; Flags: dontcopy
Source: "Style\*-OFL.txt"; DestDir: "{app}\Licenses"; Flags: ignoreversion
Source: "..\build\Offline\Civil Aircraft Mod.zip"; DestDir: "{tmp}"; Flags: dontcopy nocompression
Source: "..\build\Offline\Bell_206-L3 AI.zip"; DestDir: "{tmp}"; Flags: dontcopy nocompression
Source: "..\build\Offline\Business_Yak40_skinpack1_rev2.7z"; DestDir: "{tmp}"; Flags: dontcopy nocompression
Source: "..\build\Offline\Yak-40\*"; DestDir: "{tmp}\Yak-40"; Flags: recursesubdirs dontcopy

[Icons]
#ifndef Sandbox
Name: "{commonprograms}\Air Traffic Manager\Uninstall Air Traffic Manager"; Filename: "{uninstallexe}"; IconFilename: "{app}\AirTrafficManager.ico"
#endif

[Code]
var
  Folders: TInputDirWizardPage;
  Mode, Extras: TInputOptionWizardPage;
  Progress: TOutputProgressWizardPage;
  LastResult, ScannedProfile: String;
  ExtraNames: array[0..3] of String;
  Prepared, Committed, Extracted: Boolean;

function ValidDcs(const Folder: String): Boolean;
begin
  Result := FileExists(AddBackslash(Folder) + 'MissionEditor\MissionEditor.lua') and
    (FileExists(AddBackslash(Folder) + 'bin\DCS.exe') or
     FileExists(AddBackslash(Folder) + 'bin-mt\DCS.exe'));
end;

function DetectDcs: String;
var
  Path, Edition: String;
  I: Integer;
begin
  Result := GetPreviousData('DcsRoot', '');
  if ValidDcs(Result) then exit;
  for I := 0 to 1 do begin
    if I = 0 then Edition := 'DCS World' else Edition := 'DCS World OpenBeta';
    if RegQueryStringValue(HKCU, 'Software\Eagle Dynamics\' + Edition, 'Path', Path) and ValidDcs(Path) then begin Result := Path; exit; end;
    if RegQueryStringValue(HKLM, 'Software\Eagle Dynamics\' + Edition, 'Path', Path) and ValidDcs(Path) then begin Result := Path; exit; end;
    Path := ExpandConstant('{pf64}\Eagle Dynamics\') + Edition;
    if ValidDcs(Path) then begin Result := Path; exit; end;
  end;
  if RegQueryStringValue(HKLM32, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 223750', 'InstallLocation', Path)
    and ValidDcs(Path) then begin Result := Path; exit; end;
  Path := ExpandConstant('{pf32}\Steam\steamapps\common\DCSWorld');
  if ValidDcs(Path) then Result := Path;
end;

function SavedDefault: String;
var
  Path: String;
begin
  Path := ExpandConstant('{%USERPROFILE}\Saved Games');
  if not DirExists(Path + '\DCS') and DirExists(Path + '\DCS.openbeta') then
    Path := Path + '\DCS.openbeta' else Path := Path + '\DCS';
  Result := GetPreviousData('DcsSaved', Path);
end;

function ParamPath(const Name, Fallback: String): String;
begin
  Result := ExpandConstant('{param:' + Name + '|}');
  if Result = '' then Result := Fallback;
end;

#include "WizardStyle.iss"

procedure InitializeWizard;
var I: Integer;
begin
  ApplyGuideStyle;
  Folders := CreateInputDirPage(wpWelcome, 'Locate DCS World', 'Confirm your game and pilot profile folders.',
    'Choose the DCS installation and the matching Saved Games profile. Use Browse for Steam, custom drives or another profile.', False, '');
  Folders.Add('DCS World installation');
  Folders.Add('Saved Games profile (the DCS folder)');
  Folders.Values[0] := ParamPath('DCSROOT', DetectDcs);
  Folders.Values[1] := ParamPath('SAVEDGAMES', SavedDefault);
  Mode := CreateInputOptionPage(Folders.ID, 'Maintenance', 'Air Traffic Manager  {#Version}',
    'Update installs this release over a previous copy. Repair restores the verified module and editor loader. Both preserve your saved missions.', True, False);
  Mode.Add('Update or reinstall Air Traffic Manager');
  Mode.Add('Repair the existing installation');
  Mode.SelectedValueIndex := 0;
#ifdef Sandbox
  if ExpandConstant('{param:SMOKETEST|}') = '2' then Mode.SelectedValueIndex := 1;
#endif
  Extras := CreateInputOptionPage(Mode.ID, 'Optional third-party content', 'Air Traffic Manager works without these add-ons.',
    'Installed items are unticked. Tick again to add missing files. Third-party terms apply and mods may cause DCS compatibility issues. Allow 8 GB free.', False, False);
  ExtraNames[0] := 'Civil Aircraft Mod 0.87  (about 2.7 GB)';
  ExtraNames[1] := 'Bell 206-L3 AI helicopter and four paints';
  ExtraNames[2] := 'Native Yak-40  /  seven Business Jet liveries';
  ExtraNames[3] := 'Native Yak-40  /  four adapted liveries';
  for I := 0 to 3 do Extras.Add(ExtraNames[I]);
  AddScene(Folders, Folders.Edits[1].Top + Folders.Edits[1].Height + ScaleY(20), '222512.bmp', 47);
  Extras.CheckListBox.Height := ScaleY(111);
  AddScene(Extras, Extras.CheckListBox.Top + Extras.CheckListBox.Height + ScaleY(10), '224714.bmp', 32);
  Progress := CreateOutputProgressPage('Installing Air Traffic Manager',
    'Large aircraft packages may take several minutes.');
  AddScene(Progress, Progress.ProgressBar.Top + Progress.ProgressBar.Height + ScaleY(24), '224918.bmp', 45);
end;

// Keep deliberate selections when revisiting the same profile.
procedure SetExtra(Index: Integer; Present: Boolean; Detail: String);
var Caption: String;
begin
  Caption := ExtraNames[Index];
  if Detail <> '' then Caption := Caption + '  (' + Detail + ')'
  else if Present then Caption := Caption + '  (installed)';
  Extras.CheckListBox.ItemCaption[Index] := Caption;
  Extras.Values[Index] := not Present;
  Log(Format('Component %d selected=%d %s', [Index, Ord(Extras.Values[Index]), Caption]));
end;

function PaintDetail(Found, Total: Integer): String;
begin
  Result := '';
  if (Found > 0) and (Found < Total) then
    Result := Format('%d of %d installed', [Found, Total]);
end;

procedure DetectExtras;
var
  Root, Yak, Bell, Detail: String;
  I, Business, Classic, Paints: Integer;
  HasBell: Boolean;
begin
  Root := AddBackslash(Trim(Folders.Values[1]));
  if CompareText(ScannedProfile, Root) = 0 then exit;
  Log('Checking add-ons under ' + Root);
  SetExtra(0, FileExists(Root + 'Mods\aircraft\Civil Aircraft Mod\entry.lua'), '');

  HasBell := FileExists(Root + 'Mods\tech\Bell_206-L3\entry.lua') or
             FileExists(Root + 'Mods\aircraft\Bell_206-L3\entry.lua');
  Bell := Root + 'Liveries\B206-L3\';
  Paints := Ord(FileExists(Bell + 'Fleet_Helicopters\description.lua')) +
            Ord(FileExists(Bell + 'Heliservice\description.lua')) +
            Ord(FileExists(Bell + 'Oceania_Helicopters\description.lua')) +
            Ord(FileExists(Bell + 'Rota_Island_Choppers\description.lua'));
  Detail := '';
  if HasBell and (Paints < 4) then Detail := Format('installed, %d of 4 paints', [Paints])
  else if not HasBell and (Paints > 0) then Detail := 'helicopter missing';
  SetExtra(1, HasBell, Detail);

  Yak := Root + 'Liveries\Yak-40\';
  Business := 0;
  for I := 1 to 7 do
    if FileExists(Yak + 'Business Jet 0' + IntToStr(I) + '\description.lua') then
      Business := Business + 1;
  Classic := Ord(FileExists(Yak + 'AIR-FRANCE\description.lua')) +
             Ord(FileExists(Yak + 'PAN AM\description.lua')) +
             Ord(FileExists(Yak + 'Yak-40 EasyJet\description.lua')) +
             Ord(FileExists(Yak + 'Yak-40 South-African-Airways\description.lua'));
  SetExtra(2, Business = 7, PaintDetail(Business, 7));
  SetExtra(3, Classic = 4, PaintDetail(Classic, 4));
  ScannedProfile := Root;
#ifdef Sandbox
  if ExpandConstant('{param:SMOKETEST|}') = '2' then
    for I := 0 to 3 do Extras.Values[I] := False;
#endif
end;

function Existing: Boolean;
begin
#ifdef Sandbox
  Result := FileExists(ExpandConstant('{src}\SandboxMaintenance\State\installation.json')) or
#else
  Result := FileExists(ExpandConstant('{autopf}\Air Traffic Manager\State\installation.json')) or
#endif
    FileExists(AddBackslash(Folders.Values[0]) + 'MissionEditor\modules\AirTrafficManager\init.lua');
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if PageID = Mode.ID then Result := not Existing;
end;

function NextButtonClick(PageID: Integer): Boolean;
var
  Msg: String;
begin
  Msg := '';
  if PageID = Folders.ID then begin
    if not ValidDcs(Folders.Values[0]) then Msg := 'Choose a DCS root containing MissionEditor\MissionEditor.lua and bin\DCS.exe or bin-mt\DCS.exe.'
    else if (Folders.Values[1] = '') or (CompareText(Folders.Values[0], Folders.Values[1])=0) then Msg := 'Choose the matching Saved Games profile.';
  end;
  Result := Msg = '';
  if not Result then MsgBox(Msg, mbError, MB_OK);
end;

function Operation: String;
begin
  if not Existing then Result := 'Install'
  else if Mode.SelectedValueIndex = 1 then Result := 'Repair'
  else Result := 'Update';
end;

function SummaryText: String;
var I: Integer;
begin
  Result := Operation + ' Air Traffic Manager'#13#10 + Folders.Values[0] + #13#10 + Folders.Values[1] +
    ''#13#10'25 SignatureSounds radio clips'#13#10#13#10'Third-party selections';
  if not (Extras.Values[0] or Extras.Values[1] or Extras.Values[2] or Extras.Values[3]) then Result := Result + '  (none)';
  for I := 0 to 3 do if Extras.Values[I] then Result := Result + #13#10 + Extras.CheckListBox.ItemCaption[I];
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo, MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := SummaryText;
end;

procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  SetPreviousData(PreviousDataKey,'DcsRoot',Folders.Values[0]);
  SetPreviousData(PreviousDataKey,'DcsSaved',Folders.Values[1]);
end;


function Q(Path: String): String;
begin
  if Pos('"',Path) <> 0 then RaiseException('Unexpected quote in folder name');
  Result := '"' + RemoveBackslashUnlessRoot(Path) + '"';
end;

procedure Advance(Percent: Integer; Detail: String);
begin
  Progress.SetText(Detail, IntToStr(Percent) + '% complete');
  Progress.SetProgress(Percent, 100);
  Log(Format('Progress %d %s', [Percent, Detail]));
end;

procedure EngineOutput(const S: String; const Error, FirstLine: Boolean);
var
  Value: Integer;
begin
  if Copy(S, 1, 4) = 'ATM|' then begin
    Value := StrToIntDef(Copy(S, 5, 3), -1);
    if (Value >= 0) and (Value <= 100) then Advance(Value, Copy(S, 9, Length(S)));
  end else Log(S);
end;

function RunEngine(Params: String): Boolean;
var
  Path, Report: String;
  Code: Integer;
  Lines: TArrayOfString;
  I: Integer;
begin
  if IsUninstaller then Path := ExpandConstant('{app}') else Path := ExpandConstant('{tmp}');
  Report := ExpandConstant('{tmp}\ATM-result.txt');
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' + Q(Path + '\Deploy.ps1') +
    ' -Result ' + Q(Report) + ' -Maintenance ' + Q(ExpandConstant('{app}')) + ' ' + Params;
  DeleteFile(Report);
  if IsUninstaller or Prepared then
    Result := Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),Params,Path,SW_HIDE,ewWaitUntilTerminated,Code) and (Code=0)
  else
    Result := ExecAndLogOutput(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),Params,Path,SW_HIDE,ewWaitUntilTerminated,Code,@EngineOutput) and (Code=0);
  LastResult := '';
  if LoadStringsFromFile(Report,Lines) then begin
    for I := 0 to GetArrayLength(Lines)-1 do begin
      Log(Lines[I]);
      if I < 5 then LastResult := LastResult + Lines[I] + #13#10;
    end;
  end else begin
    Result := False;
    LastResult := 'Windows PowerShell did not return a verification report. Check the setup log.';
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Options: String;
begin
  Result := '';
#ifdef Sandbox
  if not FileExists(AddBackslash(Folders.Values[0]) + 'ATM-test-root.txt') then begin
    Result := 'Sandbox requires an isolated test folder.';
    exit;
  end;
#else
  if CompareText(ExpandConstant('{app}'),ExpandConstant('{autopf}\Air Traffic Manager')) <> 0 then begin
    Result := 'The maintenance tools must be installed in Program Files.';
    exit;
  end;
#endif
  if Prepared then exit;
  DetectExtras;
  Progress.Show;
  try
    Advance(1, 'Reading setup files');
    if not Extracted then begin
      ExtractTemporaryFile('Deploy.ps1');
      ExtractTemporaryFile('LICENSE.txt');
      ExtractTemporaryFile('YakPaints.json');
      ExtractTemporaryFile('Archives.json');
      ExtractTemporaryFile('SignatureSounds.json');
      ExtractTemporaryFiles('{tmp}\SignatureSounds\*');
      ExtractTemporaryFiles('{tmp}\Payload\*');
      Extracted := True;
    end;
    Advance(4, 'Preparing selected aircraft and liveries');
    Options := 'base';
    if Extras.Values[0] and not FileExists(ExpandConstant('{tmp}\Civil Aircraft Mod.zip')) then ExtractTemporaryFile('Civil Aircraft Mod.zip');
    if Extras.Values[1] and not FileExists(ExpandConstant('{tmp}\Bell_206-L3 AI.zip')) then ExtractTemporaryFile('Bell_206-L3 AI.zip');
    if Extras.Values[2] and not FileExists(ExpandConstant('{tmp}\Business_Yak40_skinpack1_rev2.7z')) then ExtractTemporaryFile('Business_Yak40_skinpack1_rev2.7z');
    if Extras.Values[3] and not DirExists(ExpandConstant('{tmp}\Yak-40')) then ExtractTemporaryFiles('{tmp}\Yak-40\*');
    if Extras.Values[0] then Options := Options + ',cam';
    if Extras.Values[1] then Options := Options + ',bell';
    if Extras.Values[2] then Options := Options + ',yak';
    if Extras.Values[3] then Options := Options + ',classic';
    Advance(9, 'Checking the DCS installation');
    if not ValidDcs(Folders.Values[0]) then begin Result := 'Invalid DCS installation.'; exit; end;
    Log(SummaryText);
    if not RunEngine('-Action ' + Operation + ' -Dcs ' + Q(Folders.Values[0]) +
      ' -Saved ' + Q(Folders.Values[1]) + ' -Payload ' + Q(ExpandConstant('{tmp}\Payload')) +
      ' -Options ' + Options + ' -Archives ' + Q(ExpandConstant('{tmp}')) + ' -Paints ' + Q(ExpandConstant('{tmp}\Yak-40'))) then
      Result := LastResult else Prepared := True;
    if Prepared then Advance(100, 'Files verified. Finishing setup');
  finally
    Progress.Hide;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then begin
    Committed := True;
    if not DeleteFile(ExpandConstant('{app}\State\pending.json')) then Log('Check pending installation journal.');
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = Extras.ID then DetectExtras;
  if CurPageID = wpFinished then Log(LastResult);
end;

procedure DeinitializeSetup;
begin
  ReleaseGuideFonts;
  if Prepared and not Committed then begin
    if not RunEngine('-Action Rollback') then MsgBox(LastResult, mbError, MB_OK);
  end;
end;

function InitializeUninstall: Boolean;
begin
  Result := RunEngine('-Action Check');
  if not Result then SuppressibleMsgBox(LastResult, mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Params: String;
begin
  if CurUninstallStep = usUninstall then begin
    Params := '-Action Remove';
#ifdef Sandbox
    if ExpandConstant('{param:SMOKETEST|}') = '1' then Params := Params + ' -RemoveExtras';
#endif
    if not UninstallSilent then begin
      if MsgBox('Also remove unchanged add-ons and SignatureSounds clips installed by this setup?'#13#10#13#10 +
        'Choose No to keep all add-ons. Existing independent files, modified clips and missions are preserved.',
        mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        Params := Params + ' -RemoveExtras';
    end;
    if not RunEngine(Params) then RaiseException(LastResult);
  end;
end;
