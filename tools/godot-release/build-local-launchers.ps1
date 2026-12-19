# Windows Local only. No installer, server credentials, distribution or update service.
# Export the preset "Windows Local" to <GameDirectory>\bin\MOTERRAIN.exe first.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$GameDirectory)
$ErrorActionPreference = 'Stop'
$root = (Get-Item -LiteralPath $GameDirectory -ErrorAction Stop).FullName
$binary = Join-Path $root 'bin\MOTERRAIN.exe'
if (!(Test-Path -LiteralPath $binary -PathType Leaf)) {
    throw 'Export the Windows Local preset to bin\MOTERRAIN.exe before building the launchers.'
}
if ((Test-Path -LiteralPath (Join-Path $root 'bin\override.cfg')) -or
    (Test-Path -LiteralPath (Join-Path $root 'bin\MOTERRAIN.pck'))) {
    throw 'Use an embedded local package without an external configuration file.'
}
$source = Join-Path $PSScriptRoot 'moterrain-local.cs'
$icon = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..\..\shared\brand\apex-grand-prix-desktop.ico')).FullName
$compiler = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$targets = [ordered]@{
    VULKAN = 'MOTERRAIN Forward+.exe'
    DIRECT3D = 'MOTERRAIN DirectX 12.exe'
    COMPATIBILITY = 'MOTERRAIN OpenGL.exe'
}
foreach ($entry in $targets.GetEnumerator()) {
    $out = Join-Path $root $entry.Value
    $argsForCompiler = @('/nologo', '/optimize+', '/codepage:65001', '/target:winexe', '/platform:x64',
        '/reference:System.Windows.Forms.dll', "/win32icon:$icon", "/out:$out", "/define:$($entry.Key)", $source)
    & $compiler @argsForCompiler
    if ($LASTEXITCODE -ne 0) { throw "Local launcher build failed for $($entry.Key)" }
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Godot-LICENSE.txt') -Destination $root
