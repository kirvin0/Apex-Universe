[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$BaselineExe,
    [string]$CandidateExe,
    [switch]$Reverse,
    [ValidateSet('apex-park','sierra-alta','port-aurora','drag-strip')][string[]]$Track = @('apex-park','sierra-alta','port-aurora','drag-strip'),
    [ValidateSet('Render','Simulation','Audio')][string]$Mode = 'Render',
    [string]$OutputDirectory = (Join-Path $env:TEMP ('APEX-Perf-' + (Get-Date -Format 'yyyyMMdd-HHmmss')))
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\games\apex-grand-prix-godot')).Path
$engine = (Get-Command '*godot*console.exe' | Select-Object -First 1).Source
if (-not $engine) { throw 'A Godot Console executable must be on PATH.' }
$baseline = (Resolve-Path -LiteralPath $BaselineExe).Path
$candidate = if ($CandidateExe) { (Resolve-Path -LiteralPath $CandidateExe).Path } else { '' }
if ($candidate -and $candidate -eq $baseline) { throw 'Baseline and candidate must differ.' }
$runRoot = (New-Item -ItemType Directory -Force -Path $OutputDirectory).FullName
$tracks = if ($Mode -eq 'Render') { $Track } else { @('all') }
$scriptFile = switch ($Mode) {
    Render { 'tests\apex_park_v2_capture.gd' }
    Simulation { 'tests\native_performance_suite.gd' }
    Audio { 'tests\native_audio_performance.gd' }
}
$render = $Mode -eq 'Render'
$envVars = @('APPDATA','APEX_ISOLATED_ROOT','APEX_RENDER_OUTPUT','APEX_REVIEW_QUALITY','APEX_REVIEW_HIDDEN','APEX_REVIEW_FORCE_DRAW','APEX_BENCH_TRACK','APEX_BENCH_OPPONENTS')
$prior = @{}
foreach ($name in $envVars) { $prior[$name] = [Environment]::GetEnvironmentVariable($name,'Process') }
try {
    foreach ($track in $tracks) {
        foreach ($label in $(if ($Reverse) { 'after','before' } else { 'before','after' })) {
            if ($render -and (Get-Process APEXGrandPrix -ErrorAction SilentlyContinue)) {
                throw 'Close your running game before starting a GPU comparison. Nothing was closed automatically.'
            }
            $dir = (New-Item -ItemType Directory -Force -Path (Join-Path $runRoot "$label-$track")).FullName
            $isolated = (New-Item -ItemType Directory -Path (Join-Path $dir ('isolated-'+[Guid]::NewGuid().ToString('N')))).FullName
            $env:APPDATA=$isolated
            $env:APEX_ISOLATED_ROOT=$isolated
            $env:APEX_RENDER_OUTPUT=$dir
            $env:APEX_REVIEW_QUALITY='high'
            $env:APEX_REVIEW_HIDDEN='1'
            $env:APEX_REVIEW_FORCE_DRAW='1'
            $env:APEX_BENCH_TRACK=$track
            $env:APEX_BENCH_OPPONENTS='7'
            $args = @('--path',('"' + $root + '"'),'--audio-driver','Dummy')
            if (-not $render) { $args += '--headless' }
            $pack = if ($label -eq 'before') { $baseline } else { $candidate }
            if ($pack) { $args += @('--main-pack',('"' + $pack + '"')) }
            $args += @('--script',('"' + (Join-Path $root $scriptFile) + '"'))
            if ($render) { $args += @('--','--benchmark') }
            $out = Join-Path $dir 'stdout.txt'
            $err = Join-Path $dir 'stderr.txt'
            $proc = Start-Process -FilePath $engine -ArgumentList $args -WindowStyle Hidden -RedirectStandardOutput $out -RedirectStandardError $err -PassThru
            # Keep the Windows process handle open until the exit code is read.
            [void]$proc.Handle
            if (-not $proc.WaitForExit(360000)) {
                Stop-Process -Id $proc.Id
                throw "Benchmark helper timed out for $label / $track."
            }
            Get-Content -LiteralPath $out | Select-Object -Last 2
            if ($proc.ExitCode -ne 0) {
                Get-Content -LiteralPath $err
                throw "$label / $track failed with exit code $($proc.ExitCode)."
            }
        }
    }
} finally {
    foreach ($name in $envVars) { [Environment]::SetEnvironmentVariable($name,$prior[$name],'Process') }
}
"Performance reports: $runRoot"
