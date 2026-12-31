; Windows installer for Solacium, built by scripts/build-windows.ps1.
; Installs for the current user only, so it never asks for administrator rights.
; AppVersion is passed in with /DAppVersion=x.y.z.

[Setup]
; Identifies Solacium to Windows across versions. Never change it.
AppId={{8E3B7A52-4C1D-4F6A-9B0E-2D5F71C9A4E3}
AppName=Solacium
AppVersion={#AppVersion}
AppPublisher=It's FOSS
AppPublisherURL=https://itsfoss.com/
AppSupportURL=https://github.com/itsfoss/yourflix/issues
DefaultDirName={autopf}\YourFlix
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\yourflix.exe
CloseApplications=yes
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
OutputDir=..\..\dist
OutputBaseFilename=Solacium-{#AppVersion}-windows-x64-setup

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; Files an older version shipped and this one doesn't.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Solacium"; Filename: "{app}\yourflix.exe"
Name: "{autodesktop}\Solacium"; Filename: "{app}\yourflix.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\yourflix.exe"; Description: "{cm:LaunchProgram,Solacium}"; Flags: nowait postinstall skipifsilent
