; Inno Setup script for NeonConverter-Setup-Windows-x64.exe
;
; Built by build.ps1 -Installer (and by the release workflow) from the PyInstaller app folder:
;   iscc /DAppVersion=1.3.0 /DSourceDir=..\..\dist\NeonConverter /DOutputDir=..\..\dist packaging\windows\NeonConverter.iss
;
; Everything the app needs (Python, FFmpeg, Pandoc, MuPDF, Calibre's e-book engine) is inside the app
; folder, so the installer downloads nothing.
;
; Installs for the current user by default (no admin rights, %LOCALAPPDATA%\Programs\Neon Converter); the
; first page offers "install for all users" (Program Files) to admins. Silent install:
;   NeonConverter-Setup-Windows-x64.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART [/CURRENTUSER|/ALLUSERS]
;       [/TASKS="desktopicon,sendto"] [/DIR="..."]

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\dist\NeonConverter"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist"
#endif
#define AppExe "NeonConverter.exe"

[Setup]
; Never change AppId: Windows uses it to recognise upgrades and the uninstall entry.
AppId={{8C1E5A2D-4F7B-4E1A-9B6C-3D2F7A9E0C51}
AppName=Neon Converter
AppVersion={#AppVersion}
AppVerName=Neon Converter {#AppVersion}
AppPublisher=Liban Adam
AppPublisherURL=https://libanadam.com
AppSupportURL=https://libanadam.com
AppComments=Offline converter for documents, e-books, images, video and audio
VersionInfoVersion={#AppVersion}
VersionInfoProductName=Neon Converter
VersionInfoDescription=Neon Converter setup
DefaultDirName={autopf}\Neon Converter
DefaultGroupName=Neon Converter
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#OutputDir}
OutputBaseFilename=NeonConverter-Setup-Windows-x64
SetupIconFile=..\..\assets\icon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName=Neon Converter
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes
LZMAUseSeparateProcess=yes
LZMANumBlockThreads=4
CloseApplications=yes
RestartApplications=no
UsedUserAreasWarning=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "sendto"; Description: "Add Neon Converter to the right-click ""Send to"" menu"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; Upgrades: start from a clean app folder, so no file of an older version is left behind. This also clears
; Install.cmd / install.ps1 from installs made with the old zip download.
Type: filesandordirs; Name: "{app}\_internal"
Type: files; Name: "{app}\Install.cmd"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Neon Converter"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Comment: "Convert documents, e-books, images, video and audio"
Name: "{autodesktop}\Neon Converter"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Comment: "Convert documents, e-books, images, video and audio"; Tasks: desktopicon
Name: "{usersendto}\Neon Converter"; Filename: "{app}\{#AppExe}"; WorkingDir: "{app}"; Tasks: sendto

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,Neon Converter}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Files the app or an older version made inside its own folder, and the user's settings and log
Type: filesandordirs; Name: "{app}\_internal"
Type: filesandordirs; Name: "{localappdata}\NeonConverter"
Type: dirifempty; Name: "{app}"

[Code]
const
  LegacyUninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\NeonConverter';

procedure CurStepChanged(CurStep: TSetupStep);
begin
  { Versions up to 1.2.0 were installed from a zip by install.ps1, which made its own entry in
    Settings > Apps. This installer replaces that copy, so drop the old entry to avoid listing it twice. }
  if (CurStep = ssPostInstall) and RegKeyExists(HKCU, LegacyUninstallKey) then
    RegDeleteKeyIncludingSubkeys(HKCU, LegacyUninstallKey);
end;
