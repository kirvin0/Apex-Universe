; Build with tools/build-installer.ps1 after exporting the native game.
#ifndef GameVersion
  #define GameVersion "2.2.17"
#endif
#ifndef GameDir
  #define GameDir "..\..\games\apex-grand-prix-godot\build"
#endif
#define BrandDir "..\..\art\installer"

[Setup]
AppId={{BD651411-77C4-412A-98F0-5B93A177C399}
AppName=MOTERRAIN
AppVersion={#GameVersion}
AppPublisher=MOTERRAIN
AppPublisherURL=https://moterrain.ru
VersionInfoVersion={#GameVersion}
VersionInfoDescription=MOTERRAIN
DefaultDirName={localappdata}\Programs\MOTERRAIN
DefaultGroupName=MOTERRAIN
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
WelcomeLabel1=Добро пожаловать в MOTERRAIN
WelcomeLabel2=Мастер установит MOTERRAIN {#GameVersion} на ваш компьютер.%n%nВсе игровые файлы уже включены в установщик.
FinishedHeadingLabel=MOTERRAIN установлена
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

[InstallDelete]
Type: files; Name: "{userprograms}\APEX Grand Prix\APEX Grand Prix.lnk"
Type: files; Name: "{userdesktop}\APEX Grand Prix.lnk"; Tasks: desktopicon

[Icons]
Name: "{group}\MOTERRAIN"; Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; IconFilename: "{app}\apex.ico"
Name: "{userdesktop}\MOTERRAIN"; Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; IconFilename: "{app}\apex.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\APEXGrandPrix.exe"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,MOTERRAIN}"; Flags: nowait postinstall skipifsilent
