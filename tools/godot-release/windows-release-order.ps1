# Windows builds are serialized in Actions. The completed build must belong
# to main and must advance the published build, even if another push is queued.
function Test-WindowsReleaseOrder {
    param([string]$Candidate, [string]$Tip, [string]$Version, [string]$Published, [scriptblock]$IsAncestor)
    if ($Candidate -cnotmatch '^[0-9a-f]{40}$' -or $Tip -cnotmatch '^[0-9a-f]{40}$' -or
        $Version -notmatch '^\d{1,5}\.\d{1,5}\.\d{1,5}$') { throw 'Invalid build metadata.' }
    if ($Candidate -ne $Tip -and -not (& $IsAncestor $Candidate $Tip)) { return $false }
    if ([string]::IsNullOrWhiteSpace($Published)) { return $true }
    if ($Published -cnotmatch '^main ([0-9a-f]{40}) (\d{1,5}\.\d{1,5}\.\d{1,5})$') {
        throw 'Invalid metadata on the published Windows build.'
    }
    $previous = $Matches[1]
    if ([version]$Version -lt [version]$Matches[2]) { return $false }
    if ($previous -eq $Candidate) { return $Tip -eq $Candidate }
    return (& $IsAncestor $previous $Candidate)
}
