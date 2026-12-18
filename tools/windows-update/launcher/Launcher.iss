[Setup]
AppId={{BB6B214F-996B-4A8B-84E5-B85018F14767}
AppName=APEX Launcher
AppVersion=1.0.1
AppPublisher=APEX
VersionInfoVersion=1.0.1.0
VersionInfoDescription=APEX Launcher
DefaultDirName={localappdata}\Programs\APEX Launcher
DefaultGroupName=APEX Launcher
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
UninstallDisplayName=APEX Launcher

[Languages]
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Messages]
ReadyLabel1=Установка APEX Launcher
ReadyLabel2a=Лаунчер найдёт установленную игру или предложит скачать её. Папку игры можно выбрать в настройках лаунчера.
FinishedHeadingLabel=APEX Launcher установлен
FinishedLabel=Запускай лаунчер с рабочего стола, чтобы установить или обновить игру.

[Files]
Source: "build\APEXLauncher.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\ApexTransfer.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\licenses\*.txt"; DestDir: "{app}\licenses"; Flags: ignoreversion

[Icons]
Name: "{group}\APEX Launcher"; Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\APEX Launcher"; Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"

[Run]
Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"; Description: "Открыть APEX Launcher"; Flags: nowait postinstall skipifsilent
Filename: "{app}\APEXLauncher.exe"; WorkingDir: "{app}"; Flags: nowait skipifnotsilent; Check: IsUpgrade

[Code]
function IsUpgrade: Boolean;
begin
  Result := ExpandConstant('{param:RETURN|0}') = '1';
end;
