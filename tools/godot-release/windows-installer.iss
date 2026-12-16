; Build with tools/build-installer.ps1 after exporting the native game.
#ifndef GameVersion
  #define GameVersion "1.5.19"
#endif
#ifndef GameDir
  #define GameDir "..\..\games\apex-grand-prix-godot\build"
#endif
#define BrandDir "..\..\art\installer"

[Setup]
AppId={{BD651411-77C4-412A-98F0-5B93A177C399}
AppName=APEX Grand Prix
AppVersion={#GameVersion}
AppPublisher=APEX Universe
AppPublisherURL=https://github.com/kirvin0/Apex-Universe
VersionInfoVersion={#GameVersion}
VersionInfoDescription=APEX Grand Prix
DefaultDirName={localappdata}\Programs\APEX Grand Prix
DefaultGroupName=APEX Grand Prix
DisableProgramGroupPage=yes
DisableWelcomePage=no
DisableReadyPage=no
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern dynamic
WizardImageFile={#BrandDir}\wizard.png
WizardSmallImageFile={#BrandDir}\wizard-small.png
WizardImageFileDynamicDark={#BrandDir}\wizard.png
WizardSmallImageFileDynamicDark={#BrandDir}\wizard-small.png
SetupIconFile={#BrandDir}\apex.ico
UninstallDisplayIcon={app}\apex.ico
OutputDir=..\..\build\installer
OutputBaseFilename=APEX-Grand-Prix-Windows-x64-Setup
Compression=lzma2/fast
SolidCompression=yes

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]
WelcomeLabel1=Добро пожаловать в APEX Grand Prix
WelcomeLabel2=Мастер установит APEX Grand Prix {#GameVersion} на ваш компьютер.%n%nВсе игровые файлы уже включены в установщик.
FinishedHeadingLabel=APEX Grand Prix установлена
FinishedLabel=Игра готова к запуску.
FinishedLabelNoIcons=Игра готова к запуску.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#GameDir}\APEXGrandPrix.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#GameDir}\Godot-LICENSE.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "{#GameDir}\Inter-OFL.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "{#GameDir}\GolosText-OFL.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion
Source: "{#BrandDir}\apex.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\APEX Grand Prix"; Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; IconFilename: "{app}\apex.ico"
Name: "{userdesktop}\APEX Grand Prix"; Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; IconFilename: "{app}\apex.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,APEX Grand Prix}"; Flags: nowait postinstall skipifsilent
