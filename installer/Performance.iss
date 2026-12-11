#ifndef AppVersion
  #define AppVersion "0.2.0"
#endif

[Setup]
AppId={{A3A36C71-43B9-4C5A-9D8B-0F34C5E2B1A7}
AppName=Performance
AppVersion={#AppVersion}
AppPublisher=leoblanchart92-hub
DefaultDirName={autopf}\Performance
DefaultGroupName=Performance
UninstallDisplayIcon={app}\Performance.exe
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
Name: "desktopicon"; Description: "Créer un raccourci sur le bureau"; GroupDescription: "Raccourcis supplémentaires :"; Flags: unchecked

[Files]
Source: "..\build\publish\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Performance"; Filename: "{app}\Performance.exe"
Name: "{autodesktop}\Performance"; Filename: "{app}\Performance.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\Performance.exe"; Description: "Lancer Performance"; Flags: postinstall nowait skipifsilent
