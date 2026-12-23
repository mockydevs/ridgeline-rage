; Windows installer. Build with: ISCC /DVersion=0.1.0 /DGame=<folder with the exported game> installer\windows.iss
#ifndef Version
  #define Version "0.1.0"
#endif
#ifndef Game
  #define Game "..\build\windows"
#endif

[Setup]
; Never change AppId: it is how a newer installer finds and replaces the old game.
AppId={{6E0C1D0B-8B3F-4C52-9B6A-5D2E7A41C9F3}
AppName=Ridgeline Rage
AppVersion={#Version}
AppVerName=Ridgeline Rage {#Version}
AppPublisher=The Ridgeline Rage project
AppPublisherURL=https://github.com/mockydevs/ridgeline-rage
; For the current user only, so no administrator password is needed.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Ridgeline Rage
DisableProgramGroupPage=yes
DefaultGroupName=Ridgeline Rage
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\build
OutputBaseFilename=RidgelineRage-Setup-{#Version}
SetupIconFile=icon.ico
UninstallDisplayIcon={app}\RidgelineRage.exe
UninstallDisplayName=Ridgeline Rage
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: desktopicon; Description: "{cm:CreateDesktopIcon}"

; Files an older version had and this one does not. Saved games are in AppData and are never touched.
[InstallDelete]
Type: files; Name: "{app}\*.dll"
Type: files; Name: "{app}\*.pck"

[Files]
Source: "{#Game}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Ridgeline Rage"; Filename: "{app}\RidgelineRage.exe"
Name: "{autodesktop}\Ridgeline Rage"; Filename: "{app}\RidgelineRage.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\RidgelineRage.exe"; Description: "{cm:LaunchProgram,Ridgeline Rage}"; Flags: nowait postinstall skipifsilent
