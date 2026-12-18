[Setup]
AppId={{BB6B214F-996B-4A8B-84E5-B85018F14767}
AppName=MOTERRAIN Launcher
AppVersion=1.0.2
AppPublisher=MOTERRAIN
VersionInfoVersion=1.0.2.0
VersionInfoDescription=MOTERRAIN Launcher
DefaultDirName={localappdata}\Programs\MOTERRAIN Launcher
DefaultGroupName=MOTERRAIN Launcher
DisableProgramGroupPage=yes
DisableDirPage=yes
DisableReadyPage=no
DisableWelcomePage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern dynamic
WizardSmallImageFile=..\..\..\art\installer\wizard-small.png
WizardSmallImageFileDynamicDark=..\..\..\art\installer\wizard-small.png
SetupIconFile=..\..\..\art\installer\apex.ico
UninstallDisplayIcon={app}\APEXLauncher.exe
OutputDir=build
OutputBaseFilename=APEX-Launcher
Compression=lzma2/fast
SolidCompression=yes
CloseApplications=no
RestartApplications=no
ChangesAssociations=no
UninstallDisplayName=MOTERRAIN Launcher

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]
ReadyLabel1=Установка MOTERRAIN Launcher
ReadyLabel2a=Лаунчер найдёт установленную игру или предложит скачать её. Папку игры можно выбрать в настройках лаунчера.
FinishedHeadingLabel=MOTERRAIN Launcher установлен
FinishedLabel=Запускай лаунчер с рабочего стола, чтобы установить или обновить игру.

[Files]
Source: "build\APEXLauncher.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\ApexTransfer.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\licenses\*.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion

[InstallDelete]
Type: files; Name: "{userprograms}\APEX Launcher\APEX Launcher.lnk"
Type: files; Name: "{userdesktop}\APEX Launcher.lnk"

[Icons]
Name: "{group}\MOTERRAIN Launcher"; Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\MOTERRAIN Launcher"; Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"

[Run]
Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"; Description: "Открыть MOTERRAIN Launcher"; Flags: nowait postinstall skipifsilent
Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"; Flags: nowait skipifnotsilent; Check: IsUpgrade

[Code]
function IsUpgrade: Boolean;
begin
  Result := ExpandConstant('{param:RETURN|0}') = '1';
end;
