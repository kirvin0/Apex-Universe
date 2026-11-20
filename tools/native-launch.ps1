[CmdletBinding(DefaultParameterSetName = 'Play')]
param(
    [Parameter(ParameterSetName = 'Update')][switch]$UpdateOnly,
    [Parameter(ParameterSetName = 'Background')][switch]$BackgroundUpdate
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$project = Join-Path $repo 'games\apex-grand-prix-godot'
$install = Join-Path $project 'build\installed'
$staging = Join-Path $project 'build\update-pending'
$game = Join-Path $install 'APEXGrandPrix.exe'
$versionFile = Join-Path $install 'revision.txt'
$candidate = Join-Path $staging 'APEXGrandPrix.exe'
$pendingVersion = Join-Path $staging 'revision.txt'
$updateLockPath = Join-Path $install 'update.lock'
$launchLockPath = Join-Path $install 'launch.lock'
[IO.Directory]::CreateDirectory($install) | Out-Null

function Read-Git {
    param([string[]]$Arguments)
    # Git writes ordinary fetch progress to stderr. With a log redirected,
    # Windows PowerShell must use Git's exit code to decide whether it failed.
    $ErrorActionPreference = 'Continue'
    $result = & git -C $repo @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Git failed ($($Arguments -join ' '))." }
    return $result
}

function Open-LockIfFree([string]$Path) {
    try {
        [IO.File]::Open($Path, 'OpenOrCreate', 'ReadWrite', 'None')
    } catch [IO.IOException] {
        # Windows sharing/lock violations mean another launcher owns this lock.
        if (($_.Exception.HResult -band 0xffff) -notin @(32, 33)) { throw }
    }
}

function Test-GameRunning {
    return [bool](Get-Process -Name 'APEXGrandPrix' -ErrorAction SilentlyContinue | Where-Object Path -eq $game)
}

function Test-CurrentBuild([string]$Exe, [string]$Version, [string]$Revision) {
    if (-not [IO.File]::Exists($Exe) -or -not [IO.File]::Exists($Version)) { return $false }
    $built = [IO.File]::ReadAllText($Version).Trim()
    if ($built -eq $Revision) { return $true }
    if ($built -notmatch '^[0-9a-f]{40,64}$') { return $false }
    # Manager, launcher and documentation changes do not alter the package.
    $ErrorActionPreference = 'Continue'
    & git -C $repo diff --quiet $built $Revision -- games/apex-grand-prix-godot tools/native-build.ps1 tools/godot-release/verify_package.gd ':(exclude)games/apex-grand-prix-godot/README.md'
    return $LASTEXITCODE -eq 0
}

# The caller owns the update lock throughout synchronization and export.
function Prepare-Update {
    if ((Read-Git @('branch', '--show-current')) -ne 'main') {
        throw 'Switch to main to update the installed game.'
    }
    # Use the same clean-tree and fast-forward checks as the web launchers.
    $sync = Read-Git @('-c', 'alias.apex-update=!sh tools/git-sync.sh --receive-only', 'apex-update')
    Write-Host ($sync -join [Environment]::NewLine)

    $revision = Read-Git @('rev-parse', 'HEAD')
    if ($revision -ne (Read-Git @('rev-parse', 'origin/main'))) {
        throw 'There are unpublished local commits. Run git sync to publish them.'
    }
    if (Test-CurrentBuild $game $versionFile $revision) {
        Write-Host 'The installed Windows build already has the current game files.'
        return
    }
    if (Test-CurrentBuild $candidate $pendingVersion $revision) {
        Write-Host 'The current Windows build is ready for the next launch.'
        return
    }

    # An interrupted export must never leave a ready marker for a partial EXE.
    [IO.Directory]::CreateDirectory($staging) | Out-Null
    [IO.File]::Delete($pendingVersion)
    Write-Host "Building APEX Grand Prix $($revision.Substring(0, 7))..."
    # The export still validates the package. Full regression belongs to the
    # development build, not each player's launcher.
    & (Join-Path $PSScriptRoot 'native-build.ps1') -OutputDirectory $staging -SkipChecks
    if ($revision -ne (Read-Git @('rev-parse', 'HEAD')) -or
        (Read-Git @('status', '--porcelain'))) {
        throw 'The checkout changed during the build. Start the launcher again to update.'
    }
    [IO.File]::WriteAllText($pendingVersion, $revision)
    Write-Host "APEX Grand Prix update prepared ($($revision.Substring(0, 7)))."
}

# Both locks are held for activation, and no installed game is running.
function Install-PreparedBuild {
    if (-not [IO.File]::Exists($pendingVersion) -or -not [IO.File]::Exists($candidate)) { return }
    $revision = [IO.File]::ReadAllText($pendingVersion).Trim()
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
    [IO.File]::Delete($pendingVersion)
    Write-Host "Installed APEX Grand Prix $($revision.Substring(0, 7))."
}

if ($BackgroundUpdate -or $UpdateOnly) {
    $updateLock = Open-LockIfFree $updateLockPath
    if (-not $updateLock) {
        if ($UpdateOnly) { Write-Host 'An APEX Grand Prix update is already being prepared.' }
        return
    }
    try {
        if ($UpdateOnly) {
            Prepare-Update
            $launchLock = Open-LockIfFree $launchLockPath
            if ($launchLock) {
                try {
                    if (-not (Test-GameRunning)) { Install-PreparedBuild }
                } finally {
                    $launchLock.Dispose()
                }
            }
        } else {
            [IO.Directory]::CreateDirectory($staging) | Out-Null
            & {
                try { Prepare-Update }
                catch { Write-Warning $_.Exception.Message }
            } *> (Join-Path $staging 'launcher-update.log')
        }
    } finally {
        $updateLock.Dispose()
    }
    return
}

# Serialize double-clicks. Only an initial install needs a synchronous export.
$launchLock = Open-LockIfFree $launchLockPath
if (-not $launchLock) { return }
try {
    if (Test-GameRunning) {
        Write-Host 'APEX Grand Prix is already running.'
        return
    }
    $updateLock = Open-LockIfFree $updateLockPath
    if ($updateLock) {
        try {
            $ready = [IO.File]::Exists($pendingVersion) -and [IO.File]::Exists($candidate)
            if (-not ([IO.File]::Exists($game) -or $ready)) {
                Prepare-Update
            }
            try { Install-PreparedBuild }
            catch {
                if (-not [IO.File]::Exists($game)) { throw }
                Write-Warning "Update deferred. Starting the installed build. $($_.Exception.Message)"
            }
        } finally {
            $updateLock.Dispose()
        }
    }
    if (-not [IO.File]::Exists($game)) {
        throw 'An APEX Grand Prix update is already being prepared. Open the launcher again when it finishes.'
    }
    Start-Process -FilePath $game -WorkingDirectory $install
    try {
        $worker = Join-Path $PSHOME 'powershell.exe'
        $arguments = @('-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'), '-BackgroundUpdate')
        Start-Process -FilePath $worker -ArgumentList $arguments -WorkingDirectory $repo -WindowStyle Hidden
    } catch {
        Write-Warning "Could not start the background update. $($_.Exception.Message)"
    }
} finally {
    $launchLock.Dispose()
}
