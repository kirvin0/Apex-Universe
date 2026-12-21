# Run on a Windows signing host. The private key remains in the configured provider.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9A-Fa-f]{40}$')][string]$Thumbprint,
    [string]$OutputDirectory,
    [string]$Compiler = "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$launcher = Split-Path -Parent $PSScriptRoot
$cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$Thumbprint" -ErrorAction SilentlyContinue
if (!$cert -or !$cert.HasPrivateKey -or $cert.Thumbprint -ne $Thumbprint) {
    throw 'The specified Windows signing identity is unavailable. No package was signed.'
}
if ('1.3.6.1.5.5.7.3.3' -notin @($cert.EnhancedKeyUsageList | ForEach-Object {[string]$_.ObjectId}) -or
    $cert.Subject -eq $cert.Issuer -or !$cert.Verify()) {
    throw 'The certificate must have a valid chain and a code signing EKU.'
}
$sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
$tool = Get-ChildItem -Path "$sdk\10.*\x64\signtool.exe" -File |
    Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
if (!$tool -or (Get-AuthenticodeSignature -LiteralPath $tool.FullName).Status -ne 'Valid') {
    throw 'Install Windows SDK SignTool for x64.'
}
if (!(Test-Path -LiteralPath $Compiler -PathType Leaf)) {
    $Compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
}
$Compiler = (Get-Item -LiteralPath $Compiler).FullName
# /sha1 selects the public certificate by thumbprint. Both digests are SHA-256.
$sign = @('sign','/sha1',$Thumbprint,'/fd','SHA256','/tr','http://timestamp.digicert.com','/td','SHA256')
function Assert-PublisherSignature([string]$Path) {
    & $tool.FullName verify /pa /all /tw $Path
    if ($LASTEXITCODE -ne 0) {throw "SignTool verification failed for $Path"}
    $signature = Get-AuthenticodeSignature -LiteralPath $Path
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Thumbprint -ne $Thumbprint -or
        !$signature.TimeStamperCertificate) {throw "Wrong publisher or missing timestamp for $Path"}
}

# Never take stale files from an earlier build or replace the published installer.
Push-Location $launcher
try {
    & "$launcher\build.ps1" -SkipInstaller
    foreach ($name in @('APEXLauncher.exe','ApexTransfer.exe')) {
        $path = Join-Path $launcher "build\$name"
        & $tool.FullName @sign $path
        if ($LASTEXITCODE -ne 0) {throw "Signing failed for $name"}
        Assert-PublisherSignature $path
    }
    $out = if ($OutputDirectory) { $OutputDirectory } else {
        Join-Path $launcher ("build\signed-" + [guid]::NewGuid().ToString('N'))
    }
    New-Item -ItemType Directory -Path $out | Out-Null
    $command = '$q' + $tool.FullName + '$q ' + ($sign -join ' ') + ' $f'
    & $Compiler /Q "/O$out" /FMOTERRAIN-Launcher "/SMoterrainPublisher=$command" "$PSScriptRoot\signed.iss"
    if ($LASTEXITCODE -ne 0) {throw 'Signing the setup or uninstaller failed'}
    $file = Join-Path $out 'MOTERRAIN-Launcher.exe'
    Assert-PublisherSignature $file
    $sum = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$file.sha256", "$sum  MOTERRAIN-Launcher.exe" + [Environment]::NewLine)
    Write-Output "Verified signed candidate $file"
} finally {
    Pop-Location
}
