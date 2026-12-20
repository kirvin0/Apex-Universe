# Verify the exported game, including native child creation, without
# starting a developer launcher or using a real player's save directory.
$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\..\games\apex-grand-prix-godot'
$game = (Resolve-Path -LiteralPath (Join-Path $project 'build\APEXGrandPrix.exe')).Path
$testRoot = Join-Path $env:RUNNER_TEMP 'APEX-Windows-test'
$env:LOCALAPPDATA = Join-Path $testRoot 'local'
$env:APPDATA = Join-Path $testRoot 'roaming'
New-Item -ItemType Directory -Force -Path $env:APPDATA,$env:LOCALAPPDATA | Out-Null
$checks = @(
    @{ File = 'tests\start_menu_test.gd'; Pattern = 'START_MENU: [1-9]\d* checks, 0 failures' }
    @{ File = 'tests\hardware_profile_test.gd'; Pattern = 'HARDWARE PROFILE [1-9]\d* checks, 0 failures' }
)
foreach ($test in $checks) {
    $script = (Resolve-Path -LiteralPath (Join-Path $project $test.File)).Path
    $console = Start-Process -FilePath $env:GODOT_BIN -ArgumentList @('--headless','--main-pack',('"'+$game+'"'),'--script',('"'+$script+'"'),'--quit-after','1200') -WorkingDirectory $testRoot -PassThru -Wait -RedirectStandardOutput "$testRoot\out.log" -RedirectStandardError "$testRoot\err.log"
    $stdout = Get-Content "$testRoot\out.log" -Raw
    $stderr = Get-Content "$testRoot\err.log" -Raw
    Write-Host $stdout $stderr
    if ($console.ExitCode -or $stdout -notmatch $test.Pattern -or $stderr -match 'SCRIPT ERROR') {
        throw "Packaged game check failed: $($test.File)"
    }
}
$gui = Start-Process -FilePath $game -ArgumentList @('--headless','--audio-driver','Dummy','--max-fps','30','--quit-after','700','--log-file',('"'+$testRoot+'\game.log"')) -WorkingDirectory $testRoot -PassThru
$deadline = [DateTime]::UtcNow.AddSeconds(70)
$seen = $false
while (-not $gui.HasExited -and [DateTime]::UtcNow -lt $deadline) {
    foreach ($path in @($env:LOCALAPPDATA,$env:APPDATA,[Environment]::GetFolderPath('LocalApplicationData'),[Environment]::GetFolderPath('ApplicationData'))) {
        $pattern = Join-Path $path 'APEX Grand Prix\windows-main\apex-session-*\state.json'
        foreach ($file in Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue) {
            $state = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
            if ($state.running -eq $env:GITHUB_SHA.Substring(0,8) -and $state.state -in @('current','pending','available','limited','offline')) {
                Write-Host "Windows game launched its own updater. $($state.running) $($state.state)"
                $seen = $true
                break
            }
        }
        if ($seen) { break }
    }
    if ($seen) { break }
    Start-Sleep -Milliseconds 250
}
$finished = $gui.WaitForExit(60000)
if (Test-Path "$testRoot\game.log") { Get-Content "$testRoot\game.log" | Select-Object -Last 18 }
if (-not $seen -or -not $finished -or $gui.ExitCode) { throw "Windows EXE or integrated updater startup failed." }
