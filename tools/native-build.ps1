[CmdletBinding()]
param(
    [string]$GodotPath,
    [switch]$ChecksOnly,
    [switch]$SkipChecks,
    [switch]$SkipRelay,
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$projectRoot = Join-Path $repoRoot 'games\apex-grand-prix-godot'
$buildRoot = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { Join-Path $projectRoot 'build' }
$logRoot = Join-Path $buildRoot 'logs'
$releasePath = Join-Path $buildRoot 'APEXGrandPrix.exe'
if (-not $GodotPath) {
    $GodotPath = @(
        $env:GODOT_BIN
        (Join-Path $env:LOCALAPPDATA 'APEX-Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe')
        'D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -First 1
}
if (-not (Test-Path -LiteralPath $GodotPath -PathType Leaf)) { throw "Godot executable not found: $GodotPath. Pass -GodotPath with Godot 4.7.2 and installed export templates." }
[IO.Directory]::CreateDirectory($logRoot) | Out-Null
$script:jobIndex = 0

function Invoke-Godot {
    param([string]$Name,[string[]]$Arguments,[int]$TimeoutSeconds = 120)
    $script:jobIndex += 1
    $prefix = '{0:D2}-{1}' -f $script:jobIndex,$Name
    $stdout = Join-Path $logRoot ($prefix+'.stdout.log')
    $stderr = Join-Path $logRoot ($prefix+'.stderr.log')
    Write-Host "Running $Name..."
    # In pack mode Godot can still resolve loose files from the launch directory.
    # Run the package audit from its output folder even if invoked from the source project.
    $workingDirectory = if ($Name -eq 'verify-packaged-assets') { $logRoot } else { (Get-Location).Path }
    $process = Start-Process -FilePath $GodotPath -ArgumentList $Arguments -WindowStyle Hidden -WorkingDirectory $workingDirectory -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    # Cache the native handle before exit; Windows PowerShell otherwise loses ExitCode.
    $nativeProcessHandle = $process.Handle
    if (-not $process.WaitForExit($TimeoutSeconds*1000)) {
        $process.Kill()
        throw "$Name exceeded $TimeoutSeconds seconds. Logs: $logRoot"
    }
    $process.Refresh()
    $outputText = [IO.File]::ReadAllText($stdout)
    $errorText = [IO.File]::ReadAllText($stderr)
    if ($outputText) {
        if ($Name -in @('import','export-release')) { Write-Host (($outputText -split "`r?`n" | Select-Object -Last 12) -join [Environment]::NewLine) }
        else { Write-Host $outputText.TrimEnd() }
    }
    $scriptErrors = @($errorText -split "`r?`n" | Where-Object { $_ -match '^(SCRIPT ERROR:|ERROR:)' -and $_ -notmatch '^ERROR: \d+ resources still in use at exit' })
    if ($errorText -match '(?m)^ERROR: \d+ resources still in use at exit') { Write-Warning "Godot reported resources still referenced during shutdown for $Name; assertion output and process exit remain authoritative." }
    if ($process.ExitCode -ne 0 -or $scriptErrors.Count -gt 0) {
        if ($errorText) { Write-Host $errorText }
        throw "$Name failed (exit $($process.ExitCode)). Logs: $logRoot"
    }
    if ($errorText.Trim()) { Write-Host $errorText.TrimEnd() }
}

function Native-Arguments {
    param([string]$Script)
    return @('--headless','--path',('"'+$projectRoot+'"'),'--script',$Script)
}

# Clean Windows runners can spend several minutes importing the full asset set.
Invoke-Godot 'import' @('--headless','--editor','--path',('"'+$projectRoot+'"'),'--import','--quit') 600
$relayProcess = $null
try {
    if (-not $SkipChecks) {
        $checks = @(
            'res://tests/domain/test_domain.gd',
            'res://tests/domain/test_league_season.gd',
            'res://tests/domain/test_native_economy.gd',
            'res://tests/domain/test_engineering.gd',
            'res://tests/domain/test_sessions.gd',
            'res://tests/domain/test_transfer.gd',
            'res://tests/domain/test_accounts.gd',
            'res://tests/start_menu_test.gd',
            'res://tests/hardware_profile_test.gd',
            'res://tests/graphics_preferences_test.gd',
            'res://scripts/driving/tests/test_driving.gd',
            'res://tests/rival_pace_test.gd',
            'res://scripts/driving/tests/test_source_parity.gd',
            'res://tests/vehicle_handling_test.gd',
            'res://tests/physics_06a/handling.gd',
            'res://tests/vehicle_geometry_test.gd',
            'res://tests/vehicle_geometry_profile_test.gd',
            'res://tests/vehicle_render_batch_test.gd',
            'res://tests/graphics_quality_test.gd',
            'res://tests/race_frame_budget_test.gd',
            'res://tests/audio/test_native_audio.gd',
            'res://tests/audio/test_engine_voice.gd',
            'res://tests/test_native_flows.gd',
            'res://tests/menu_workshop_flow_test.gd',
            'res://tests/manual_roller_test.gd',
            'res://tests/manual_assembly_test.gd',
            'res://tests/manual_workshop_flow_test.gd',
            'res://tests/driver_panel_test.gd',
            'res://tests/part_wear_test.gd',
            'res://tests/service_energy_test.gd',
            'res://tests/part_service_flow_test.gd',
            'res://tests/league_screen_test.gd',
            'res://tests/drag_start_signal_test.gd',
            'res://tests/test_integration_regressions.gd',
            'res://tests/league_race_flow_test.gd',
            'res://tests/race_briefing_flow_test.gd',
            'res://tests/garage_career_gate_flow_test.gd',
            'res://tests/driver_controls_test.gd',
            'res://tests/cockpit_presentation_test.gd',
            'res://tests/cockpit_import_test.gd',
            'res://tests/aurora_linkage_test.gd',
            'res://tests/aurora_trim_test.gd',
            'res://tests/veloce_series_02_test.gd',
            'res://tests/nord_series_03_test.gd',
            'res://tests/tempest_series_04_test.gd',
            'res://tests/pinnacle_series_05_test.gd',
            'res://tests/kerbside_series_06_test.gd',
            'res://tests/cinder_series_07_test.gd',
            'res://tests/volt_series_08_test.gd',
            'res://tests/workshop_detail_test.gd',
            'res://tests/veloce_import_test.gd',
            'res://tests/control_clearance_test.gd',
            'res://tests/chassis_motion_test.gd',
            'res://tests/race_camera_motion_test.gd',
            'res://tests/mirror_refresh_test.gd',
            'res://tests/mirror_source_optics_test.gd',
            'res://tests/ghost_chassis_test.gd',
            'res://tests/fleet_chassis_test.gd',
            'res://tests/rendered_road_contact_test.gd',
            'res://tests/track_visual_polish_test.gd',
            'res://tests/port_aurora_braking_boards_test.gd',
            'res://tests/sierra_alta_braking_boards_test.gd',
            'res://tests/apex_park_tyre_marks_test.gd',
            'res://tests/wheel_spray_test.gd',
            'res://tests/valley_physics_test.gd',
            'res://tests/valley_world_test.gd',
            'res://tests/valley_transfer_test.gd',
            'res://tests/valley_mobility_test.gd',
            'res://tests/valley_sound_test.gd',
            'res://tests/valley_contact_test.gd',
            'res://tests/valley_wiper_test.gd',
            'res://tests/valley_wallet_test.gd',
            'res://tests/valley_menu_test.gd',
            'res://tests/cabin_visibility_test.gd',
            'res://tests/mirror_projection_test.gd',
            'res://tests/instrument_contract_test.gd',
            'res://tests/fleet_instruments_test.gd',
            'res://tests/fleet_cabin_coverage_test.gd',
            'res://tests/gamepad_lobby_test.gd',
            'res://tests/online_latency_test.gd',
            'res://tests/online_fleet_test.gd',
            'res://scripts/network/tests/test_network.gd'
        )
        foreach ($check in $checks) {
            if (-not (Test-Path -LiteralPath (Join-Path $projectRoot $check.Substring(6)) -PathType Leaf)) { throw "Required native check is missing: $check" }
            $testName = [IO.Path]::GetFileNameWithoutExtension($check)
            $testTimeoutSeconds = if ($testName -eq 'rival_pace_test') { 300 } else { 120 }
            if ($testName -like 'valley_*' -or $testName -in @('gamepad_lobby_test','league_screen_test','league_race_flow_test','race_briefing_flow_test','garage_career_gate_flow_test','start_menu_test','menu_workshop_flow_test','manual_workshop_flow_test','part_service_flow_test')) {
                $savedAppData = $env:APPDATA
                $savedIsolation = $env:APEX_ISOLATED_ROOT
                $testData = Join-Path $logRoot ($testName + '-' + [guid]::NewGuid().ToString('N'))
                [IO.Directory]::CreateDirectory($testData) | Out-Null
                try {
                    $env:APPDATA = $testData
                    $env:APEX_ISOLATED_ROOT = $testData
                    Invoke-Godot $testName (Native-Arguments $check) $testTimeoutSeconds
                } finally {
                    $env:APPDATA = $savedAppData
                    $env:APEX_ISOLATED_ROOT = $savedIsolation
                }
            } else {
                Invoke-Godot $testName (Native-Arguments $check) $testTimeoutSeconds
            }
        }
        $node = (Get-Command node -ErrorAction Stop).Source
        & $node --test (Join-Path $PSScriptRoot 'godot-release\test-transfer.mjs')
        if ($LASTEXITCODE -ne 0) { throw 'Browser save-transfer checks failed.' }
        if (-not $SkipRelay) {
            $python = (Get-Command python -ErrorAction Stop).Source
            & $python -B -X utf8 (Join-Path $projectRoot 'scripts/network/tests/test_relay_recovery.py')
            if ($LASTEXITCODE -ne 0) { throw 'Room recovery and queue checks failed.' }
            $readyPath = Join-Path $logRoot 'relay-ready.json'
            if (Test-Path -LiteralPath $readyPath) { Remove-Item -LiteralPath $readyPath }
            $relayScript = Join-Path $PSScriptRoot 'godot-release\test_relay_server.py'
            $relayProcess = Start-Process -FilePath $python -ArgumentList @(('"'+$relayScript+'"'),('"'+$readyPath+'"')) -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logRoot 'relay.stdout.log') -RedirectStandardError (Join-Path $logRoot 'relay.stderr.log')
            $deadline = [DateTime]::UtcNow.AddSeconds(10)
            while (-not (Test-Path -LiteralPath $readyPath)) {
                if ($relayProcess.HasExited) { throw "Release test relay failed. See $logRoot\relay.stderr.log" }
                if ([DateTime]::UtcNow -gt $deadline) { throw 'Release test relay did not become ready.' }
                Start-Sleep -Milliseconds 100
            }
            $relay = [IO.File]::ReadAllText($readyPath) | ConvertFrom-Json
            $relayArguments = (Native-Arguments 'res://scripts/network/tests/test_relay.gd') + @('--',[string]$relay.url)
            Invoke-Godot 'test_live_relay' $relayArguments 30
        } else { Write-Warning 'Live relay check was explicitly skipped.' }
    } else { Write-Warning 'Native regression checks were explicitly skipped.' }
    if ($ChecksOnly) { Write-Host "Native checks passed. Logs: $logRoot"; return }
    if (-not (Get-Command go -ErrorAction SilentlyContinue)) { throw 'Building a Windows EXE requires Go 1.22+ on PATH. Players only need APEXGrandPrix.exe.' }
    $revision = git -C $repoRoot rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $revision -notmatch '^[0-9a-f]{40}$') { throw 'Cannot determine the Windows source revision.' }
    Invoke-Godot 'export-release' @('--headless','--path',('"'+$projectRoot+'"'),'--export-release','"Windows Desktop"',('"'+$releasePath+'"')) 600
    if (-not (Test-Path -LiteralPath $releasePath -PathType Leaf)) { throw 'Godot did not produce the Windows executable.' }
    $release = Get-Item -LiteralPath $releasePath
    if ($release.Length -lt 1000000) { throw 'Exported executable is unexpectedly small.' }
    $stream = [IO.File]::OpenRead($releasePath)
    try {
        if ($stream.ReadByte() -ne 77 -or $stream.ReadByte() -ne 90) { throw 'Export is not a Windows PE executable.' }
    } finally { $stream.Dispose() }
    $packageCheck = Join-Path $PSScriptRoot 'godot-release\verify_package.gd'
    Invoke-Godot 'verify-packaged-assets' @('--headless','--main-pack',('"'+$releasePath+'"'),'--script',('"'+$packageCheck+'"'),'--',('--windows-main='+$revision)) 120
    $engineLicense = Join-Path (Split-Path -Parent $GodotPath) 'LICENSE.txt'
    if (-not (Test-Path -LiteralPath $engineLicense)) { $engineLicense = Join-Path $PSScriptRoot 'godot-release\Godot-LICENSE.txt' }
    Copy-Item -LiteralPath $engineLicense -Destination (Join-Path $buildRoot 'Godot-LICENSE.txt') -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'assets\fonts\OFL.txt') -Destination (Join-Path $buildRoot 'Inter-OFL.txt') -Force
    Copy-Item -LiteralPath (Join-Path $projectRoot 'assets\fonts\GolosText-OFL.txt') -Destination $buildRoot -Force
    # Use the runtime directly: inherited PSModulePath can prevent the Windows
    # PowerShell utility module (and Get-FileHash) from loading in build hosts.
    $hashAlgorithm = [Security.Cryptography.SHA256]::Create()
    $releaseStream = [IO.File]::OpenRead($releasePath)
    try { $digest = ([BitConverter]::ToString($hashAlgorithm.ComputeHash($releaseStream))).Replace('-','').ToLowerInvariant() }
    finally { $releaseStream.Dispose(); $hashAlgorithm.Dispose() }
    [IO.File]::WriteAllText((Join-Path $buildRoot 'SHA256SUMS.txt'),($digest+'  APEXGrandPrix.exe'+[Environment]::NewLine))
    Write-Host "Release verified: $releasePath"
    Write-Host ('Size: {0:N1} MiB; SHA256: {1}' -f ($release.Length/1MB),$digest)
} finally {
    if ($null -ne $relayProcess -and -not $relayProcess.HasExited) {
        Stop-Process -Id $relayProcess.Id -ErrorAction SilentlyContinue
    }
}
