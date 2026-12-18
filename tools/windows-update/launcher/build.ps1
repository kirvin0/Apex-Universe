param([string]$FFmpeg="ffmpeg", [string]$Compiler="$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", [switch]$SkipInstaller)
$ErrorActionPreference="Stop"
Set-Location $PSScriptRoot
if (!(Test-Path $Compiler)) { $Compiler = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe" }
$fw="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"
$src="..\..\..\games\apex-grand-prix-godot\assets"
$art="..\..\..\art\installer"
New-Item -ItemType Directory -Force -Path build\licenses | Out-Null
Copy-Item "$src\fonts\GolosText-OFL.txt" build\licenses
Copy-Item "$src\fonts\OFL.txt" build\licenses\Inter-OFL.txt
Copy-Item ..\..\godot-release\Godot-LICENSE.txt build\licenses
if (Test-Path "$art\launcher-aurora.png") {
    Copy-Item "$art\launcher-aurora.png" build\Aurora.png
} else {
    & $FFmpeg -v error -threads 1 -y -i "$src\brand\paddock-aurora.webp" -frames:v 1 -threads 1 build\Aurora.png
    if ($LASTEXITCODE) {throw 'WebP decoder failed'}
}
& "$fw\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /out:build\APEXLauncher.exe "/win32icon:$art\apex.ico" /resource:Window.xaml,Window.xaml /resource:build\Aurora.png,Aurora.png "/resource:$src\brand\boot-wordmark.png,Wordmark.png" /r:"$fw\WPF\PresentationFramework.dll" /r:"$fw\WPF\PresentationCore.dll" /r:"$fw\WPF\WindowsBase.dll" /r:System.Xaml.dll /r:System.Windows.Forms.dll /r:System.Web.Extensions.dll Launcher.cs
if ($LASTEXITCODE) {throw 'Launcher build failed'}
$flags = '-s -w'
if ($env:APEX_LAUNCHER_BUILD) {
    if ($env:APEX_LAUNCHER_BUILD -notmatch '^[1-9][0-9]{2,11}$') { throw 'Invalid build number' }
    $flags += " -X main.releaseBuild=$env:APEX_LAUNCHER_BUILD"
}
go build -trimpath -buildvcs=false -ldflags $flags -o build\ApexTransfer.exe .
if ($LASTEXITCODE) {throw 'Transfer build failed'}
if (!$SkipInstaller) {
    & $Compiler /Qp Launcher.iss
    if ($LASTEXITCODE) {throw 'Installer build failed'}
    $file=Get-Item build\APEX-Launcher.exe
    $sum=(Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText($file.FullName+'.sha256',$sum+'  '+$file.Name+[Environment]::NewLine)
    $file | Select-Object Name,Length
    $sum
}
