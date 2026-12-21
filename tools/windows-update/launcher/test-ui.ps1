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
New-Item $Dest -ItemType Directory -Force | Out-Null
$rotation = Join-Path (Resolve-Path $Dest).Path 'last-car.txt'
Set-UI 'galleryState' $rotation
$clock = Join-Path (Resolve-Path $Dest).Path ('clock-' + [Guid]::NewGuid().ToString('N'))
Set-UI 'playtimePath' $clock
Set-Content -LiteralPath $rotation -Value 'apex-gt' -NoNewline -Encoding ascii
Invoke-UI 'Build'
$win=Read-UI 'window'
$win.Width=1060; $win.Height=642
$root=$win.Content
function Assert-Playtime([string]$expected){
    Invoke-UI 'RefreshPlaytime'
    $actual=$win.FindName('Playtime').Text
    if ($actual -ne $expected) { throw "Expected $expected, found $actual" }
}
function Save-Screen([string]$name,[int]$width=1060,[int]$height=642) {
    $root.Measure([Windows.Size]::new($width,$height))
    $root.Arrange([Windows.Rect]::new(0,0,$width,$height))
    $root.UpdateLayout()
    $shot=[Windows.Media.Imaging.RenderTargetBitmap]::new($width,$height,96,96,[Windows.Media.PixelFormats]::Pbgra32)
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
Assert-Playtime '0 ч 00 мин'
[IO.File]::WriteAllBytes("$clock.0",[BitConverter]::GetBytes([long]59999))
Assert-Playtime '0 ч 00 мин'
[IO.File]::WriteAllBytes("$clock.1",[BitConverter]::GetBytes([long]60000))
Assert-Playtime '0 ч 01 мин'
[IO.File]::WriteAllBytes("$clock.0",[BitConverter]::GetBytes([long]3600000))
Assert-Playtime '1 ч 00 мин'
[IO.File]::WriteAllBytes("$clock.1",[BitConverter]::GetBytes([long]((127*60+9)*60000)))
Assert-Playtime '127 ч 09 мин'
[IO.File]::WriteAllBytes("$clock.0",[byte[]]@(1,2,3))
Set-UI 'shownMinutes' ([long]-1)
Assert-Playtime '127 ч 09 мин'
$fleet=Get-Content "$PSScriptRoot\..\..\..\art\installer\fleet\cars.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$pictures=@{}
foreach($car in $fleet){
    if ($pictures.Count -gt 0){Invoke-UI 'ShowCar'}
    $current=Get-Content -LiteralPath $rotation -Raw
    $label=$win.FindName('CarName').Text.Replace(' ','')
    if($current -ne $car.id -or $label -ne $car.name.Replace(' ','') -or $win.FindName('CarClass').Text -ne $car.klass){throw "Wrong showcase caption for $current"}
    $image=$win.FindName('Hero').Source
    if($image.PixelWidth -lt 1500 -or $image.PixelHeight -lt 600 -or $pictures.ContainsKey($current)){throw 'Invalid or repeated photo'}
    $pictures[$current]=$true
    Save-Screen "car-$current"
}
Invoke-UI 'ShowCar'
if((Get-Content -LiteralPath $rotation -Raw) -ne $fleet[0].id){throw 'Showcase did not wrap'}
foreach($s in 'current','install','downloading','available','invalid','paused','busy','offline','playing'){
 $d=[Activator]::CreateInstance($asm.GetType('Launcher+Data'))
 $d.state=$s; $d.version='2.0.5'; $d.revision='ea327762'; $d.bytes=1528722624; $d.done=865622009; $d.percent=56; $d.full_bytes=1528722624
 if($s -eq 'available'){$d.bytes=12581008}
 Invoke-UI 'Display' @($d)
 Assert-Playtime '127 ч 09 мин'
 Save-Screen $s
}
[IO.File]::WriteAllBytes("$clock.0",[BitConverter]::GetBytes([long]((12345*60+59)*60000)))
Assert-Playtime '12345 ч 59 мин'
Save-Screen 'time-small' 808 489
$row=$win.FindName('TimeRow')
$caption=$win.FindName('Caption')
if ($row.TranslatePoint([Windows.Point]::new($row.ActualWidth,0),$caption).X -gt -16) {throw 'Time overlaps car caption'}
Remove-Item -LiteralPath "$clock.0","$clock.1"
Invoke-Button 'Settings'
if($win.FindName('Panel').Visibility -ne 'Visible'){throw 'Settings did not open'}
function Assert-SettingsPanel {
    $panel=$win.FindName('Panel')
    $anchor=[Windows.Point]::new(0,0)
    $prev=0; $bounds=@{}
    foreach($name in 'Open','Choose','Repair','Compatibility','Check','About','Dir','Back'){
        $item=$win.FindName($name)
        $origin=$item.TranslatePoint($anchor,$panel)
        $box=[Windows.Rect]::new($origin,$item.RenderSize)
        if($item.Visibility -ne 'Visible' -or $box.Width -le 0 -or $box.Height -le 0 -or
            $box.Top -lt 0 -or $box.Left -lt 0 -or $box.Right -gt $panel.ActualWidth+.5 -or $box.Bottom -gt $panel.ActualHeight-12){
            throw "Settings element $name clipped: $box in $($panel.RenderSize)"
        }
        $bounds[$name]=$box
    }
    foreach($name in 'Repair','Compatibility','Check'){
        $box=$bounds[$name]
        if([Math]::Abs($box.Right-$bounds.Choose.Right) -gt 1 -or [Math]::Abs($box.Left-$bounds.Open.Left) -gt 1 -or
            [Math]::Abs($box.Height-$bounds.Choose.Height) -gt 1 -or $box.Top -lt $prev+8) { throw "Misaligned settings action $name" }
        $prev=$box.Bottom
    }
    if ($bounds.About.Right -gt $bounds.Check.Left -or $bounds.Dir.Right -gt $bounds.Open.Left) { throw 'Settings overlap' }
}
Save-Screen 'settings'
Assert-SettingsPanel
$ready=[Activator]::CreateInstance($asm.GetType('Launcher+Data'))
$ready.state='current'; $ready.version='2.1.0'; $ready.revision='8e0e6046'
Invoke-UI 'Display' @($ready)
Save-Screen 'settings-ready'
Assert-SettingsPanel
$win.FindName('Dir').Text=('D:\Moterrain\'+'Racing\'*24+'Game')
Save-Screen 'settings-small' 808 489
Assert-SettingsPanel
Save-Screen 'settings-medium' 948 574
Assert-SettingsPanel
Invoke-Button 'Back'
if($win.FindName('Panel').Visibility -ne 'Collapsed'){throw 'Settings did not close'}
if((Get-Content -LiteralPath $rotation -Raw) -ne $fleet[0].id){throw 'Status updates changed the photo'}
$win.Close()
