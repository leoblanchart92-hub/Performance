#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

[Setup]
AppId={{A3A36C71-43B9-4C5A-9D8B-0F34C5E2B1A7}
AppName=Performance
AppVersion={#AppVersion}
AppPublisher=leoblanchart92-hub
DefaultDirName={autopf}\Performance
DefaultGroupName=Performance
UninstallDisplayIcon={app}\performance.exe
OutputDir=..\build\installer
OutputBaseFilename=Performance-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64
CloseApplications=yes
RestartApplications=no
PrivilegesRequired=admin

[Tasks]
Name: "desktopicon"; Description: "Creer un raccourci sur le bureau"; GroupDescription: "Raccourcis supplementaires :"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Performance"; Filename: "{app}\performance.exe"
Name: "{autodesktop}\Performance"; Filename: "{app}\performance.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\performance.exe"; Description: "Lancer Performance"; Flags: postinstall nowait skipifsilent
