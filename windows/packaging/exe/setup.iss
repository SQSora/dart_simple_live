; Inno Setup 6 script for Simple Live.
; The workflow passes MyAppVersion and DistDir via /D defines.
; Paths are relative to this file (windows\packaging\exe).

#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#ifndef DistDir
  #define DistDir "..\..\..\dist"
#endif

[Setup]
AppId={{B5E5D6B2-6F1A-4C2E-9D3A-7C8B1E2F4A60}
AppName=Simple Live
AppVersion={#MyAppVersion}
AppVerName=Simple Live {#MyAppVersion}
AppPublisher=com.sora
DefaultDirName={autopf}\Simple Live
DefaultGroupName=Simple Live
DisableProgramGroupPage=yes
OutputDir={#DistDir}
OutputBaseFilename=SimpleLive-{#MyAppVersion}-windows-x64-setup
SetupIconFile=..\..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\dart_simple_live.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
MinVersion=10.0
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Simple Live"; Filename: "{app}\dart_simple_live.exe"
Name: "{autodesktop}\Simple Live"; Filename: "{app}\dart_simple_live.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\dart_simple_live.exe"; Description: "{cm:LaunchProgram,Simple Live}"; Flags: nowait postinstall skipifsilent
