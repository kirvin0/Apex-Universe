[CmdletBinding()]
param([switch]$UpdateOnly)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = Join-Path $repo 'games\apex-grand-prix-godot'
$install = Join-Path $project 'build\installed'
$staging = Join-Path $project 'build\update-pending'
$game = Join-Path $install 'APEXGrandPrix.exe'
$versionFile = Join-Path $install 'revision.txt'
[IO.Directory]::CreateDirectory($install) | Out-Null

function Read-Git {
    param([string[]]$Arguments)
    $result = & git -C $repo @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Git failed ($($Arguments -join ' '))." }
    return $result
}

function Update-Game {
    if ((Read-Git @('branch', '--show-current')) -ne 'main') {
        throw 'Switch to main to update the installed game.'
    }
    # Use the same clean-tree and fast-forward checks as the web launchers.
    & git -C $repo -c 'alias.apex-update=!sh tools/git-sync.sh --receive-only' apex-update
    if ($LASTEXITCODE -ne 0) { throw 'Could not synchronize with GitHub.' }

    $revision = Read-Git @('rev-parse', 'HEAD')
    if ($revision -ne (Read-Git @('rev-parse', 'origin/main'))) {
        throw 'There are unpublished local commits. Run git sync to publish them.'
    }
    if ([IO.File]::Exists($game) -and [IO.File]::Exists($versionFile) -and
        [IO.File]::ReadAllText($versionFile).Trim() -eq $revision) {
        Write-Host "APEX Grand Prix is current ($($revision.Substring(0, 7)))."
        return
    }

    Write-Host "Building APEX Grand Prix $($revision.Substring(0, 7))..."
    & (Join-Path $PSScriptRoot 'native-build.ps1') -OutputDirectory $staging
    if ($revision -ne (Read-Git @('rev-parse', 'HEAD')) -or
        (Read-Git @('status', '--porcelain'))) {
        throw 'The checkout changed during the build. Start the launcher again to update.'
    }
    $candidate = Join-Path $staging 'APEXGrandPrix.exe'
    if ([IO.File]::Exists($game)) {
        [IO.File]::Replace($candidate, $game, [NullString]::Value)
    } else {
        [IO.File]::Move($candidate, $game)
    }
    foreach ($filename in @('Inter-OFL.txt', 'Godot-LICENSE.txt', 'SHA256SUMS.txt')) {
        $file = Join-Path $staging $filename
        if ([IO.File]::Exists($file)) { [IO.File]::Copy($file, (Join-Path $install $filename), $true) }
    }
    [IO.File]::WriteAllText($versionFile, $revision)
    Write-Host "Installed APEX Grand Prix $($revision.Substring(0, 7))."
}

# A second launcher must not run an export or replace the current game at the same time.
$updateLock = [IO.File]::Open((Join-Path $install 'update.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
try {
    if (Get-Process -Name 'APEXGrandPrix' -ErrorAction SilentlyContinue | Where-Object Path -eq $game) {
        Write-Host 'APEX Grand Prix is already running.'
        return
    }
    try {
        Update-Game
    } catch {
        if ($UpdateOnly -or -not [IO.File]::Exists($game)) { throw }
        Write-Warning "Update deferred. Starting the installed build. $($_.Exception.Message)"
    }
    if (-not $UpdateOnly) { Start-Process -FilePath $game -WorkingDirectory $install }
} finally {
    $updateLock.Dispose()
}
