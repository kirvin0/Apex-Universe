[CmdletBinding()]
param(
    [string]$GameDirectory,
    [string]$OutputDirectory,
    [ValidatePattern('^\d+\.\d+\.\d+(\.\d+)?$')][string]$Version,
    [string]$Compiler
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Version) {
    $project = Join-Path $root 'games/apex-grand-prix-godot/project.godot'
    $Version = (Select-String -Path $project -Pattern '^config/version="(\d+\.\d+\.\d+)"').Matches[0].Groups[1].Value
    if (-not $Version) { throw 'Missing game version' }
}
if (-not $GameDirectory) { $GameDirectory = Join-Path $root 'games\apex-grand-prix-godot\build' }
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root 'build\installer' }

foreach ($name in 'APEXGrandPrix.exe', 'Godot-LICENSE.txt', 'Inter-OFL.txt', 'GolosText-OFL.txt') {
    if (-not (Test-Path -LiteralPath (Join-Path $GameDirectory $name) -PathType Leaf)) {
        throw "Missing native release file: $name in $GameDirectory"
    }
}

if (-not $Compiler) {
    $Compiler = @(
        (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}
if (-not $Compiler) { throw 'Install Inno Setup 6.7 or newer, or pass -Compiler.' }

$inputPath = (Resolve-Path -LiteralPath $GameDirectory).Path
$outputPath = [IO.Directory]::CreateDirectory($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)).FullName
& $Compiler "/DGameDir=$inputPath" "/DGameVersion=$Version" "/O$outputPath" (Join-Path $PSScriptRoot 'godot-release\windows-installer.iss')
if ($LASTEXITCODE -ne 0) { throw "Installer compilation failed ($LASTEXITCODE)." }
