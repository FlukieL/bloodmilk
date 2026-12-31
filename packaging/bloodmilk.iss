; Installer. Built by tools/package.ps1, which passes Version and Stage.
[Setup]
AppId={{6B1F0C52-7D0B-4D53-9E0F-3D8C1B7A40E1}
AppName=Bloodmilk
AppVersion={#Version}
AppVerName=Bloodmilk {#Version}
AppPublisher=Bloodmilk contributors
; Per-user, so installing and updating never need an administrator.
PrivilegesRequired=lowest
DefaultDirName={autopf}\Bloodmilk
DefaultGroupName=Bloodmilk
DisableProgramGroupPage=yes
DisableDirPage=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.19041
LicenseFile=..\LICENSE
SetupIconFile=bloodmilk.ico
UninstallDisplayIcon={app}\Bloodmilk.exe
UninstallDisplayName=Bloodmilk
OutputDir=..\dist
OutputBaseFilename=Bloodmilk-{#Version}-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no

[Messages]
; Inno Setup's own texts are American.
WizardLicense=Licence Agreement
LicenseLabel3=Please read the following Licence Agreement. You must accept the terms of this agreement before continuing with the installation.
UninstallUnsupportedVer=The uninstall log file "%1" is in a format not recognised by this version of the uninstaller. Cannot uninstall

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked

[InstallDelete]
; Files a newer version no longer ships. User files live in %APPDATA%\Bloodmilk.
Type: filesandordirs; Name: "{app}\assets"
Type: filesandordirs; Name: "{app}\cache"

[Files]
Source: "{#Stage}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Bloodmilk"; Filename: "{app}\Bloodmilk.exe"; Check: not WizardNoIcons
Name: "{autodesktop}\Bloodmilk"; Filename: "{app}\Bloodmilk.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Bloodmilk.exe"; Description: "Start Bloodmilk"; Flags: nowait postinstall skipifsilent
; A self-update runs with /SILENT /RELAUNCH=1 and brings the app back.
Filename: "{app}\Bloodmilk.exe"; Flags: nowait; Check: Relaunch

[Code]
function Relaunch: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:RELAUNCH|0}') = '1');
end;
