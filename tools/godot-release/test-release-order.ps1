$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/windows-release-order.ps1"
$first = '1' * 40
$second = '2' * 40
$third = '3' * 40
$fork = 'a' * 40
$chain = @($first,$second,$third)
$ancestor = {
    param($baseId,$newId)
    $baseIndex = [array]::IndexOf($chain,$baseId)
    return ($baseIndex -ge 0 -and $baseIndex -lt [array]::IndexOf($chain,$newId))
}
$cases = @(
    @($first,$first,'2.0.9','',$true),
    @($second,$second,'2.0.10',"main $first 2.0.9",$true),
    @($second,$third,'2.0.10',"main $first 2.0.9",$true),
    @($second,$third,'2.0.10',"main $first 2.0.10",$true),
    @($first,$third,'2.0.10',"main $second 2.0.10",$false),
    @($third,$third,'2.0.9',"main $second 2.0.10",$false),
    @($second,$third,'2.0.10',"main $fork 2.0.9",$false),
    @($fork,$third,'2.0.11',"main $first 2.0.9",$false),
    @($second,$second,'2.0.10',"main $second 2.0.10",$true),
    @($second,$third,'2.0.10',"main $second 2.0.10",$false)
)
foreach ($c in $cases) {
    $allowed = Test-WindowsReleaseOrder $c[0] $c[1] $c[2] $c[3] $ancestor
    if ($allowed -ne $c[4]) { throw "Unexpected release decision: $c" }
}
$invalid = $false
try { Test-WindowsReleaseOrder $second $third '2.0.10' 'invalid label' $ancestor } catch { $invalid = $true }
if (-not $invalid) { throw 'Untrusted release metadata was accepted.' }
Write-Host 'Windows release order: 11 checks passed.'
