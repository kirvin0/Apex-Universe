param([string]$Path="$PSScriptRoot\build", [string]$Dest="$PSScriptRoot\build\shots", [switch]$Live)
$ErrorActionPreference="Stop"
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Web.Extensions
[System.Windows.Media.RenderOptions]::ProcessRenderMode="SoftwareOnly"
[CultureInfo]::CurrentCulture='ru-RU'
$asm=[Reflection.Assembly]::LoadFile((Resolve-Path "$Path\APEXLauncher.exe").Path)
$type=$asm.GetType('Launcher')
$ui=[Activator]::CreateInstance($type,$true)
$flags=[Reflection.BindingFlags]'Instance,NonPublic'
function Invoke-UI ([string]$Name,[object[]]$Params=@()) { $type.GetMethod($Name,$flags).Invoke($ui,$Params) }
function Read-UI([string]$Name) { $type.GetField($Name,$flags).GetValue($ui) }
function Set-UI([string]$Name, $Value) { $type.GetField($Name,$flags).SetValue($ui,$Value) }
Invoke-UI 'Build'
$win=Read-UI 'window'
$win.Width=1060; $win.Height=642
$root=$win.Content
New-Item $Dest -ItemType Directory -Force | Out-Null
function Save-Screen([string]$name) {
    $root.Measure([Windows.Size]::new(1060,642))
    $root.Arrange([Windows.Rect]::new(0,0,1060,642))
    $root.UpdateLayout()
    $shot=[Windows.Media.Imaging.RenderTargetBitmap]::new(1060,642,96,96,[Windows.Media.PixelFormats]::Pbgra32)
    $shot.Render($root)
    $png=[Windows.Media.Imaging.PngBitmapEncoder]::new()
    $png.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($shot))
    $o=[IO.File]::Create("$Dest\$name.png")
    try{$png.Save($o)}finally{$o.Close()}
}
function Invoke-Button([string]$name){
    $win.FindName($name).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
}
if($Live){
    # Test the installed launcher's own worker with a private folder only.
    $type.GetField('Root',[Reflection.BindingFlags]'Static,NonPublic').SetValue($null,(Resolve-Path $Path).Path)
    Set-UI 'dir' "$PSScriptRoot\build\patch-test"
    [Threading.SynchronizationContext]::SetSynchronizationContext([System.Windows.Threading.DispatcherSynchronizationContext]::new())
    Invoke-UI 'Run' @('check')
    $until=[DateTime]::UtcNow.AddSeconds(35)
    while ((Read-UI 'working') -and [DateTime]::UtcNow -lt $until){
        $win.Dispatcher.Invoke([action]{},[Windows.Threading.DispatcherPriority]::Background)
        Start-Sleep -Milliseconds 35
    }
    Write-Output (Read-UI 'phase')
    if((Read-UI 'phase') -ne 'current'){throw "Live check failed"}
    Save-Screen 'live'
    return
}
foreach($s in 'current','install','downloading','available','invalid','paused','busy','offline'){
 $d=[Activator]::CreateInstance($asm.GetType('Launcher+Data'))
 $d.state=$s; $d.version='2.0.5'; $d.revision='ea327762'; $d.bytes=1528722624; $d.done=865622009; $d.percent=56; $d.full_bytes=1528722624
 if($s -eq 'available'){$d.bytes=12581008}
 Invoke-UI 'Display' @($d)
 Save-Screen $s
}
Invoke-Button 'Settings'
if($win.FindName('Panel').Visibility -ne 'Visible'){throw 'Settings did not open'}
Save-Screen 'settings'
Invoke-Button 'Back'
if($win.FindName('Panel').Visibility -ne 'Collapsed'){throw 'Settings did not close'}
$win.Close()
