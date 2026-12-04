; Inno Setup script for the Windows installer.
;
; Every release uses the same AppId, installs per-user into
; %LOCALAPPDATA%\Programs\Sayuri and keeps the previous install directory, so
; running a newer setup upgrades the existing installation in place. The user's
; library database and settings live in %APPDATA%\com.sayuri\sayuri and are
; never touched by the installer.
;
; The workflow passes: /DMyAppVersion=1.0.0 /DMyArch=x64|arm64
;                      /DBundleDir=build\windows\x64\runner\Release

#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif
#ifndef MyArch
  #define MyArch "x64"
#endif
#ifndef BundleDir
  #define BundleDir "build\windows\x64\runner\Release"
#endif

#define MyAppName "Sayuri"
#define MyAppPublisher "Sayuri contributors"
#define MyAppExeName "sayuri.exe"

[Setup]
AppId={{6F1C7A2B-5D34-4E8B-9C6A-2E0F7B4A9D31}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
; Resolve every relative path from the repository root, not from this script.
SourceDir=..\..
DefaultDirName={localappdata}\Programs\Sayuri
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; Per-user install: no elevation, and an upgrade does not need to uninstall the
; previous version first.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
CloseApplications=yes
RestartApplications=no
ArchitecturesAllowed=x64compatible arm64
ArchitecturesInstallIn64BitMode={#MyArch}
OutputDir=dist
OutputBaseFilename=Sayuri-{#MyAppVersion}-windows-{#MyArch}-setup
SetupIconFile=windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
LicenseFile=

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent
