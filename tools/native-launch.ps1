[CmdletBinding(DefaultParameterSetName = 'Play')]
param(
    [Parameter(ParameterSetName = 'Update')][switch]$UpdateOnly,
    [Parameter(ParameterSetName = 'Background')][switch]$BackgroundUpdate,
    [Parameter(ParameterSetName = 'Background')][int]$GameProcess,
    [Parameter(ParameterSetName = 'Background')][ValidatePattern('^apex-session-[0-9a-f]{32}$')][string]$SessionKey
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

$session = if ($SessionKey) { Join-Path $install $SessionKey }
$state = ''
$failure = 'failed'
$env:GIT_HTTP_LOW_SPEED_LIMIT = '256'
$env:GIT_HTTP_LOW_SPEED_TIME = '45'

function Write-UpdateStatus([string]$Phase, [string]$Revision = '', [string]$Version = '') {
    if (-not $session) { return }
    $script:state = $Phase
    $running = if ([IO.File]::Exists($versionFile)) { [IO.File]::ReadAllText($versionFile).Trim() } else { '' }
    $json = @{ state = $Phase; running = $running.Substring(0, [Math]::Min(8, $running.Length))
        revision = $Revision.Substring(0, [Math]::Min(8, $Revision.Length))
        version = $Version; timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() } | ConvertTo-Json -Compress
    $target = Join-Path $session 'state.json'
    $stage = Join-Path $session 'state.tmp'
    [IO.File]::WriteAllText($stage, $json)
    if ([IO.File]::Exists($target)) {
        for ($i=0; $i -lt 6; $i++) {
            try { [IO.File]::Replace($stage, $target, [NullString]::Value); return }
            catch [IO.IOException] { if ($i -eq 5) { throw }; Start-Sleep -Milliseconds 40 }
        }
    } else { [IO.File]::Move($stage, $target) }
}

function Read-Git {
    param([string[]]$Arguments)
    # Git writes ordinary fetch progress to stderr. With a log redirected,
    # Windows PowerShell must use Git's exit code to decide whether it failed.
    $ErrorActionPreference = 'Continue'
    $result = & git -C $repo @Arguments
    if ($LASTEXITCODE -ne 0) {
        if ($LASTEXITCODE -eq 3) { $script:failure = 'offline' }
        throw "Git failed ($($Arguments -join ' '))."
    }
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
    # Include the update scripts so that fixes reach managed installations.
    $ErrorActionPreference = 'Continue'
    & git -C $repo diff --no-renames --quiet $built $Revision -- games/apex-grand-prix-godot tools/native-build.ps1 tools/native-launch.ps1 tools/git-sync.sh tools/godot-release/verify_package.gd ':(exclude)games/apex-grand-prix-godot/README.md'
    return $LASTEXITCODE -eq 0
}

# The caller owns the update lock throughout synchronization and export.
function Prepare-Update([switch]$CheckOnly) {
    $script:failure = 'blocked'
    Write-UpdateStatus 'checking'
    if ((Read-Git @('branch', '--show-current')) -ne 'main' -or
        (Read-Git @('rev-parse', '--abbrev-ref', '@{u}')) -ne 'origin/main') {
        throw 'Switch to main to update the installed game.'
    }
    Read-Git @('-c', 'alias.apex-update=!sh tools/git-sync.sh --check-only', 'apex-update') | Out-Host
    $revision = Read-Git @('rev-parse', 'origin/main')
    if (Test-CurrentBuild $game $versionFile $revision) {
        Write-UpdateStatus 'current' $revision
        Write-Host 'The installed Windows build already has the current game files.'
        return
    }
    $version = ''
    $config = Read-Git @('show', ($revision + ':games/apex-grand-prix-godot/project.godot'))
    if (($config -join [Environment]::NewLine) -match '(?m)^config/version="([0-9.]+)"') { $version = $Matches[1] }
    if (Test-CurrentBuild $candidate $pendingVersion $revision) {
        Write-UpdateStatus 'ready' $revision $version
        return
    }
    if ($CheckOnly) {
        Write-UpdateStatus 'available' $revision $version
        return
    }
    Write-UpdateStatus 'downloading' $revision $version
    if ($revision -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid main revision.' }
    Read-Git @('-c', ('alias.apex-update=!sh tools/git-sync.sh --apply-checked ' + $revision), 'apex-update') | Out-Host
    $revision = Read-Git @('rev-parse', 'HEAD')
    if ($revision -ne (Read-Git @('rev-parse', 'origin/main'))) {
        throw 'There are unpublished local commits. Run git sync to publish them.'
    }
    $script:failure = 'failed'
    if ([IO.File]::ReadAllText((Join-Path $project 'project.godot')) -match '(?m)^config/version="([0-9.]+)"') { $version = $Matches[1] }
    Write-UpdateStatus 'building' $revision $version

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
    Write-UpdateStatus 'ready' $revision $version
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

# The worker's lifetime is tied to the launched game. It holds the update
# lock only during a check or a build. The running EXE is never replaced.
function Invoke-SessionUpdate([bool]$CheckOnly) {
    $updateLock = Open-LockIfFree $updateLockPath
    if (-not $updateLock) { Write-UpdateStatus 'busy'; return }
    try { Prepare-Update -CheckOnly:$CheckOnly }
    catch { Write-Warning $_.Exception.Message; Write-UpdateStatus $script:failure }
    finally { $updateLock.Dispose() }
}

if ($BackgroundUpdate -and $session -and $GameProcess) {
    $process = Get-Process -Id $GameProcess -ErrorAction SilentlyContinue
    if (-not $process -or $process.Path -ne $game) { return }
    $request = Join-Path $session 'request.txt'
    $restart = Join-Path $session 'restart'
    [IO.Directory]::CreateDirectory($staging) | Out-Null
    $log = Join-Path $staging 'launcher-update.log'
    Invoke-SessionUpdate $false *> $log
    while (-not $process.WaitForExit(350)) {
        if ([IO.File]::Exists($request)) {
            $action = [IO.File]::ReadAllText($request).Trim()
            if ($state -ne 'ready' -and $action -in @('check','install')) {
                Write-UpdateStatus 'checking'
                [IO.File]::Delete($request)
                Invoke-SessionUpdate ($action -eq 'check') *>> $log
            } else { [IO.File]::Delete($request) }
        }
    }
    $relaunch = $state -eq 'ready' -and [IO.File]::Exists($restart)
    foreach ($name in @('state.json','state.tmp','request.txt','restart')) {
        [IO.File]::Delete((Join-Path $session $name))
    }
    if (-not [IO.Directory]::GetFileSystemEntries($session).Length) { [IO.Directory]::Delete($session) }
    if ($relaunch) { & $PSCommandPath }
    return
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
    $sessionKey = 'apex-session-' + [Guid]::NewGuid().ToString('N')
    $session = Join-Path $install $sessionKey
    [IO.Directory]::CreateDirectory($session) | Out-Null
    Write-UpdateStatus 'checking'
    $process = Start-Process -FilePath $game -WorkingDirectory $install -ArgumentList @('--', "--apex-session=$sessionKey") -PassThru
    try {
        $worker = Join-Path $PSHOME 'powershell.exe'
        $arguments = @('-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'), '-BackgroundUpdate', '-GameProcess', $process.Id, '-SessionKey', $sessionKey)
        Start-Process -FilePath $worker -ArgumentList $arguments -WorkingDirectory $repo -WindowStyle Hidden
    } catch {
        Write-UpdateStatus 'failed'
        Write-Warning "Could not start the background update. $($_.Exception.Message)"
    }
} finally {
    $launchLock.Dispose()
}
