param(
  [int]$ServerPort = 8123,
  [Parameter(Mandatory = $true)][string]$TunnelStatusFile,
  [Parameter(Mandatory = $true)][string]$TunnelStopFile
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$tunnelProcess = $null
$sshConfigPath = Join-Path $env:TEMP "apex-grand-prix-tunnel-$PID.ssh.conf"
$sshKnownHostsPath = Join-Path $env:TEMP "apex-grand-prix-tunnel-$PID.known_hosts"
$stdoutLog = Join-Path $env:TEMP "apex-grand-prix-tunnel-$PID.stdout.log"
$stderrLog = Join-Path $env:TEMP "apex-grand-prix-tunnel-$PID.stderr.log"
$askpassPath = Join-Path $env:TEMP "apex-grand-prix-tunnel-$PID-askpass.cmd"
$previousAskpass = [Environment]::GetEnvironmentVariable('SSH_ASKPASS', 'Process')
$previousAskpassRequire = [Environment]::GetEnvironmentVariable('SSH_ASKPASS_REQUIRE', 'Process')
$previousSocksPort = [Environment]::GetEnvironmentVariable('APEX_SOCKS_PORT', 'Process')
$previousHttpProxy = [Environment]::GetEnvironmentVariable('HTTP_PROXY', 'Process')
$previousHttpsProxy = [Environment]::GetEnvironmentVariable('HTTPS_PROXY', 'Process')
$previousAllProxy = [Environment]::GetEnvironmentVariable('ALL_PROXY', 'Process')
$publicReady = $false
$tunnelEverVerified = $false
$remoteForwardAllocated = $false
$stopping = $false
$exitCode = 0
$failureMessage = ''
$cloudflareLogSummary = ''
$localRunFailure = ''
$localRunLogSummary = ''

function Set-TunnelStatus([string]$State, [string]$Message, [string]$Origin = '', [bool]$Verified = $false) {
  if ($Verified) { $script:tunnelEverVerified = $true }
  $payload = @{
    state = $State; message = $Message; origin = $Origin
    verified = $Verified; everVerified = [bool]$script:tunnelEverVerified
  } | ConvertTo-Json -Compress
  $temporary = "$TunnelStatusFile.$PID.tmp"
  $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false
  [System.IO.File]::WriteAllText($temporary, $payload, $utf8)
  Move-Item -LiteralPath $temporary -Destination $TunnelStatusFile -Force
}

function Save-TunnelLog([string]$Message) {
  try {
    $logRoot = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'APEX Grand Prix\logs' } else { Join-Path $env:TEMP 'APEX Grand Prix\logs' }
    New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
    $logPath = Join-Path $logRoot 'online-tunnel-last.log'
    $lines = @(
      "Дата: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')",
      "Итог: $Message",
      "Публичный адрес: $publicOrigin",
      "Проверка подтверждена: $([bool]$publicReady)",
      ''
    )
    if ($cloudflareLogSummary) {
      $lines += '--- Cloudflare Quick Tunnel (первая попытка) ---'
      $lines += $cloudflareLogSummary -split "`r?`n"
      $lines += ''
    }
    if ($localRunLogSummary) {
      $lines += '--- localhost.run ---'
      $lines += "localhost.run: $localRunFailure"
      $lines += $localRunLogSummary -split "`r?`n"
      $lines += ''
    }
    foreach ($source in @($stdoutLog, $stderrLog)) {
      $lines += "--- $([System.IO.Path]::GetFileName($source)) ---"
      if (Test-Path -LiteralPath $source) {
        $lines += Get-Content -LiteralPath $source -Tail 120 -ErrorAction SilentlyContinue
      } else {
        $lines += '(файл вывода отсутствует)'
      }
      $lines += ''
    }
    $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::WriteAllLines($logPath, $lines, $utf8)
    return $logPath
  } catch {
    return ''
  }
}

try {
  Set-TunnelStatus 'starting' 'Проверяю компьютер и сеть для онлайн-комнаты.'
  if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; return }

  $python = Get-Command python.exe -ErrorAction SilentlyContinue
  $pythonArgs = @()
  if ($python) {
    $pythonPath = $python.Source
  } else {
    $python = Get-Command py.exe -ErrorAction SilentlyContinue
    if (!$python) { throw 'Не найден Python 3, нужный для проверки онлайн-соединения.' }
    $pythonPath = $python.Source
    $pythonArgs = @('-3')
  }

  $sshPath = Join-Path $env:SystemRoot 'System32\OpenSSH\ssh.exe'
  if (!(Test-Path -LiteralPath $sshPath -PathType Leaf)) {
    $ssh = Get-Command ssh.exe -ErrorAction SilentlyContinue
    if ($ssh) { $sshPath = $ssh.Source } else { $sshPath = '' }
  }

  $serverReady = $false
  try {
    $health = Invoke-WebRequest -Uri "http://127.0.0.1:$ServerPort/healthz" -UseBasicParsing -TimeoutSec 2
    $serverReady = $health.StatusCode -eq 200
  } catch { }
  if (!$serverReady) { throw 'Локальный сервер игры не отвечает. Закройте окно запуска и откройте игру заново.' }
  $checkScript = Join-Path $root 'tools\check_public_tunnel.py'
  if (!(Test-Path -LiteralPath $checkScript -PathType Leaf)) { throw 'Не найден сценарий проверки публичной комнаты и игровых файлов.' }

  $socksPort = 10808
  $proxyProbe = New-Object System.Net.Sockets.TcpClient
  try {
    $pendingConnect = $proxyProbe.BeginConnect('127.0.0.1', $socksPort, $null, $null)
    $proxyAvailable = $pendingConnect.AsyncWaitHandle.WaitOne(500) -and $proxyProbe.Connected
  } catch {
    $proxyAvailable = $false
  } finally {
    $proxyProbe.Close()
  }
  if ($proxyAvailable) {
    $proxyHelper = Join-Path $root 'tools\socks5_connect.py'
    if (!(Test-Path -LiteralPath $proxyHelper -PathType Leaf)) { throw 'Не найден адаптер SOCKS5 для локального прокси.' }
    $env:APEX_SOCKS_PORT = "$socksPort"
    $proxyLine = "`r`n  ProxyCommand `"$pythonPath`" `"$proxyHelper`" %h %p"
    $proxyArgs = @("$socksPort")
  } else {
    $proxyLine = ''
    $proxyArgs = @()
    Remove-Item Env:APEX_SOCKS_PORT -ErrorAction SilentlyContinue
  }

  # Quick Tunnels require a direct outbound connection to Cloudflare on port 7844. This network
  # has a local SOCKS relay; Cloudflare's TCP port answers but its TLS handshake is closed, while
  # the tested SSH relay works through SOCKS. Skip the known-bad route here to avoid a long retry.
  $cloudflaredPath = Join-Path $root 'tools\cloudflared.exe'
  $cloudflareFailure = ''
  $cloudflareEdgeReachable = $false
  if ((Test-Path -LiteralPath $cloudflaredPath -PathType Leaf) -and !$proxyAvailable) {
    $edgeProbe = New-Object System.Net.Sockets.TcpClient
    try {
      $edgeConnect = $edgeProbe.BeginConnect('region1.v2.argotunnel.com', 7844, $null, $null)
      $cloudflareEdgeReachable = $edgeConnect.AsyncWaitHandle.WaitOne(1400)
      if ($cloudflareEdgeReachable) { $edgeProbe.EndConnect($edgeConnect); $cloudflareEdgeReachable = $edgeProbe.Connected }
    } catch { $cloudflareEdgeReachable = $false }
    finally { $edgeProbe.Close() }
  }
  if ((Test-Path -LiteralPath $cloudflaredPath -PathType Leaf) -and !$proxyAvailable -and $cloudflareEdgeReachable) {
    try {
      Remove-Item -LiteralPath $stdoutLog,$stderrLog -Force -ErrorAction SilentlyContinue
      Set-TunnelStatus 'waiting' 'Подключаю бесплатный глобальный HTTPS-туннель Cloudflare.'
      $tunnelProcess = Start-Process -FilePath $cloudflaredPath `
        -ArgumentList @('tunnel','--no-autoupdate','--protocol','http2','--url',"http://127.0.0.1:$ServerPort") `
        -WorkingDirectory $root -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog

      $publicOrigin = ''
      $lastCheckOutput = ''
      $deadline = [DateTime]::UtcNow.AddSeconds(60)
      $cloudflareConnectDeadline = [DateTime]::UtcNow.AddSeconds(25)
      while ([DateTime]::UtcNow -lt $deadline) {
        if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
        if ($tunnelProcess.HasExited) { throw "Cloudflare Tunnel завершился с кодом $($tunnelProcess.ExitCode)." }

        $combinedLogs = ''
        foreach ($logPath in @($stdoutLog,$stderrLog)) {
          if (Test-Path -LiteralPath $logPath) {
            $combinedLogs += "`n" + (Get-Content -LiteralPath $logPath -Raw -ErrorAction SilentlyContinue)
          }
        }
        $match = [regex]::Match($combinedLogs, 'https://[a-z0-9-]+\.trycloudflare\.com')
        if ($match.Success) { $publicOrigin = $match.Value }

        # cloudflared can print a Quick Tunnel URL before it has completed TLS to an edge.
        # Do not spend the external health-check budget on that unusable URL or leave the user
        # waiting through cloudflared's long retry backoff; let the SSH relay take over instead.
        if ($combinedLogs -notmatch 'Registered tunnel connection') {
          if ([DateTime]::UtcNow -ge $cloudflareConnectDeadline) {
            $edgeError = [regex]::Match($combinedLogs, 'Unable to establish connection with Cloudflare edge[^\r\n]*')
            $detail = if ($edgeError.Success) { " $($edgeError.Value)" } else { '' }
            throw "Cloudflare Tunnel не установил защищённое соединение за 25 секунд.$detail"
          }
          Start-Sleep -Milliseconds 350
          continue
        }

        if ($publicOrigin) {
          Set-TunnelStatus 'waiting' 'Ссылка создана; проверяю загрузку игры и вход телефона в комнату.' $publicOrigin
          $verificationPasses = if ($proxyAvailable) { @('direct','proxy') } else { @('direct') }
          foreach ($route in $verificationPasses) {
            $probeArgs = @()
            if ($route -eq 'proxy') { $probeArgs = @("$socksPort") }
            $checkOutput = & $pythonPath @pythonArgs $checkScript $publicOrigin.Replace('https://','') @probeArgs 2>&1
            $checkExitCode = $LASTEXITCODE
            $lastCheckOutput = ($checkOutput | Out-String).Trim()
            if ($checkExitCode -eq 0) { $publicReady = $true; break }
          }
          if ($publicReady) { break }
          Start-Sleep -Seconds 2
        } else {
          Start-Sleep -Milliseconds 350
        }
      }

      if ($stopping) { return }
      if (!$publicReady) {
        $detail = if ($lastCheckOutput) { " $lastCheckOutput" } else { '' }
        throw "Cloudflare Quick Tunnel не прошёл проверку за 60 секунд.$detail"
      }

      Set-TunnelStatus 'ready' 'Страница, игровые файлы, вход телефона и обмен данными проверены; можно отправить приглашение.' $publicOrigin $true
      while (!$tunnelProcess.HasExited) {
        if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
        Start-Sleep -Milliseconds 400
      }
      if (!$stopping) { throw "Cloudflare Tunnel завершился с кодом $($tunnelProcess.ExitCode)." }
      return
    } catch {
      if ($stopping) { return }
      $cloudflareFailure = $_.Exception.Message
      if ($tunnelProcess -and !$tunnelProcess.HasExited) {
        Stop-Process -Id $tunnelProcess.Id -Force -ErrorAction SilentlyContinue
      }
      $tunnelProcess = $null
      $cloudflareLogSummary = @(
        "Cloudflare: $cloudflareFailure"
        (Get-Content -LiteralPath $stdoutLog -Tail 60 -ErrorAction SilentlyContinue)
        (Get-Content -LiteralPath $stderrLog -Tail 60 -ErrorAction SilentlyContinue)
      ) -join "`r`n"
      Remove-Item -LiteralPath $stdoutLog,$stderrLog -Force -ErrorAction SilentlyContinue
      if ($null -eq $previousHttpProxy) { Remove-Item Env:HTTP_PROXY -ErrorAction SilentlyContinue } else { $env:HTTP_PROXY = $previousHttpProxy }
      if ($null -eq $previousHttpsProxy) { Remove-Item Env:HTTPS_PROXY -ErrorAction SilentlyContinue } else { $env:HTTPS_PROXY = $previousHttpsProxy }
      if ($null -eq $previousAllProxy) { Remove-Item Env:ALL_PROXY -ErrorAction SilentlyContinue } else { $env:ALL_PROXY = $previousAllProxy }
      $publicReady = $false
      $publicOrigin = ''
      Set-TunnelStatus 'waiting' 'Cloudflare недоступен в этой сети; автоматически проверяю резервный бесплатный маршрут.'
    }
  } elseif (!(Test-Path -LiteralPath $cloudflaredPath -PathType Leaf)) {
    $cloudflareFailure = 'в комплекте игры не найден tools\cloudflared.exe'
  } elseif ($proxyAvailable) {
    $cloudflareFailure = 'Cloudflare Tunnel требует прямой TLS, который эта SOCKS-сеть обрывает; переключаюсь на проверенный SSH-туннель через SOCKS5'
    $cloudflareLogSummary = $cloudflareFailure
    Set-TunnelStatus 'waiting' 'Сеть использует прокси; подключаю бесплатный SSH-туннель.'
  } else {
    $cloudflareFailure = 'сеть блокирует исходящий TCP к Cloudflare Tunnel на порту 7844'
    $cloudflareLogSummary = $cloudflareFailure
    Set-TunnelStatus 'waiting' 'Cloudflare недоступен в этой сети; переключаюсь на бесплатный SSH-туннель.'
  }

  if (!$sshPath) {
    throw "Бесплатный HTTPS-туннель не подключился: $cloudflareFailure. Резервный OpenSSH Client Windows не найден."
  }

  # localhost.run is an account-free HTTPS relay over SSH. It avoids the browser screening page
  # shown by Pinggy, but the browser E2E check found that large module downloads can stall when
  # this desktop reaches it through SOCKS. In that network configuration, use Pinggy first; it is
  # the route that previously served the actual game successfully to the phone.
  if (!$proxyAvailable) {
  try {
    Remove-Item -LiteralPath $stdoutLog,$stderrLog -Force -ErrorAction SilentlyContinue
    Set-TunnelStatus 'waiting' 'Подключаю бесплатный HTTPS-туннель без регистрации.'
    $localhostRunConfig = @"
Host apex-localhost-run
  HostName localhost.run
  Port 22
  User nokey
  HostKeyAlias localhost.run
  StrictHostKeyChecking accept-new
  UserKnownHostsFile "$sshKnownHostsPath"
  CheckHostIP no
  ServerAliveInterval 30
  ServerAliveCountMax 3
  ConnectTimeout 15
  ExitOnForwardFailure yes
  PreferredAuthentications none
  PubkeyAuthentication no
  PasswordAuthentication no
  KbdInteractiveAuthentication no$proxyLine
"@
    [System.IO.File]::WriteAllText($sshConfigPath, $localhostRunConfig, [System.Text.Encoding]::ASCII)
    $tunnelProcess = Start-Process -FilePath $sshPath `
      -ArgumentList @('-F', $sshConfigPath, '-tt', '-R', "80:127.0.0.1:$ServerPort", 'apex-localhost-run') `
      -WorkingDirectory $root -WindowStyle Hidden -PassThru `
      -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog

    $publicOrigin = ''
    $lastCheckOutput = ''
    $localRunStartedAt = [DateTime]::UtcNow
    $deadline = $localRunStartedAt.AddSeconds(80)
    $nextCheck = [DateTime]::MinValue
    $lastStatus = [DateTime]::MinValue
    while ([DateTime]::UtcNow -lt $deadline) {
      if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
      if ($tunnelProcess.HasExited) { throw "localhost.run SSH завершился с кодом $($tunnelProcess.ExitCode)." }
      $combinedLogs = ''
      foreach ($logPath in @($stdoutLog,$stderrLog)) {
        if (Test-Path -LiteralPath $logPath) {
          $combinedLogs += "`n" + (Get-Content -LiteralPath $logPath -Raw -ErrorAction SilentlyContinue)
        }
      }
      $match = [regex]::Match($combinedLogs, 'https://[a-z0-9-]+\.lhr\.life')
      if ($match.Success) { $publicOrigin = $match.Value }
      if ($publicOrigin -and [DateTime]::UtcNow -ge $nextCheck) {
        $elapsed = [Math]::Min(80, [int]([DateTime]::UtcNow - $localRunStartedAt).TotalSeconds)
        Set-TunnelStatus 'waiting' "Проверяю загрузку игры и тестовый вход в комнату ($elapsed/80 сек.)." $publicOrigin
        $checkOutput = & $pythonPath @pythonArgs $checkScript $publicOrigin.Replace('https://','') @proxyArgs 2>&1
        $checkExitCode = $LASTEXITCODE
        $lastCheckOutput = ($checkOutput | Out-String).Trim()
        if ($checkExitCode -eq 0) { $publicReady = $true; break }
        $nextCheck = [DateTime]::UtcNow.AddSeconds(3)
      }
      if (([DateTime]::UtcNow - $lastStatus).TotalSeconds -ge 5) {
        $elapsed = [Math]::Min(80, [int]([DateTime]::UtcNow - $localRunStartedAt).TotalSeconds)
        if ($publicOrigin) { Set-TunnelStatus 'waiting' "Жду готовность публичного адреса ($elapsed/80 сек.)." $publicOrigin }
        else { Set-TunnelStatus 'waiting' "Подключаю бесплатный HTTPS-туннель ($elapsed/80 сек.)." }
        $lastStatus = [DateTime]::UtcNow
      }
      Start-Sleep -Milliseconds 350
    }
    if ($stopping) { return }
    if (!$publicReady) {
      $detail = if ($lastCheckOutput) { " $lastCheckOutput" } else { '' }
      throw "localhost.run не прошёл проверку загрузки игры и обмена игровыми данными за 80 секунд.$detail"
    }
    Set-TunnelStatus 'ready' 'Страница, игровые файлы, вход телефона и обмен данными проверены; приглашение готово.' $publicOrigin $true
    while (!$tunnelProcess.HasExited) {
      if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
      Start-Sleep -Milliseconds 400
    }
    if (!$stopping) { throw "localhost.run SSH завершился с кодом $($tunnelProcess.ExitCode)." }
    return
  } catch {
    if ($stopping) { return }
    $localRunFailure = $_.Exception.Message
    if ($tunnelProcess -and !$tunnelProcess.HasExited) {
      Stop-Process -Id $tunnelProcess.Id -Force -ErrorAction SilentlyContinue
    }
    $tunnelProcess = $null
    $localRunLogSummary = @(
      (Get-Content -LiteralPath $stdoutLog -Tail 60 -ErrorAction SilentlyContinue)
      (Get-Content -LiteralPath $stderrLog -Tail 60 -ErrorAction SilentlyContinue)
    ) -join "`r`n"
    Remove-Item -LiteralPath $stdoutLog,$stderrLog -Force -ErrorAction SilentlyContinue
    $publicReady = $false
    $publicOrigin = ''
    Set-TunnelStatus 'waiting' 'Бесплатный HTTPS-маршрут недоступен; проверяю резервное подключение.'
  }
  } else {
    $localRunFailure = 'пропущен: при SOCKS-прокси браузерная загрузка игровых модулей через этот маршрут зависала; сначала пробую Pinggy'
    Set-TunnelStatus 'waiting' 'Прокси-сеть: подключаю Pinggy и проверю загрузку игры из внешнего браузера.'
  }

  $sshConfig = @"
Host apex-pinggy
  HostName free.pinggy.io
  Port 443
  User admin
  HostKeyAlias free.pinggy.io
  StrictHostKeyChecking accept-new
  ServerAliveInterval 30
  ServerAliveCountMax 3
  ConnectTimeout 15
  ExitOnForwardFailure yes
  PreferredAuthentications password
  PubkeyAuthentication no
  KbdInteractiveAuthentication no$proxyLine
"@
  [System.IO.File]::WriteAllText($sshConfigPath, $sshConfig, [System.Text.Encoding]::ASCII)
  [System.IO.File]::WriteAllText($askpassPath, "@echo off`r`nexit /b 0`r`n", [System.Text.Encoding]::ASCII)

  $checkScript = Join-Path $root 'tools\check_public_tunnel.py'
  if (!(Test-Path -LiteralPath $checkScript -PathType Leaf)) { throw 'Не найден сценарий проверки публичной комнаты и игровых файлов.' }
  Remove-Item -LiteralPath $stdoutLog,$stderrLog -Force -ErrorAction SilentlyContinue
  Set-TunnelStatus 'waiting' 'Подключаю бесплатный HTTPS-туннель через SSH/443.'

  $env:SSH_ASKPASS = $askpassPath
  $env:SSH_ASKPASS_REQUIRE = 'force'
  try {
    $tunnelProcess = Start-Process -FilePath $sshPath `
      -ArgumentList @('-F', $sshConfigPath, '-T', '-R', "0:127.0.0.1:$ServerPort", 'apex-pinggy') `
      -WorkingDirectory $root -WindowStyle Hidden -PassThru `
      -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog
  } finally {
    if ($null -eq $previousAskpass) { Remove-Item Env:SSH_ASKPASS -ErrorAction SilentlyContinue }
    else { $env:SSH_ASKPASS = $previousAskpass }
    if ($null -eq $previousAskpassRequire) { Remove-Item Env:SSH_ASKPASS_REQUIRE -ErrorAction SilentlyContinue }
    else { $env:SSH_ASKPASS_REQUIRE = $previousAskpassRequire }
  }

  $publicOrigin = ''
  $lastCheckOutput = ''
  $deadline = [DateTime]::UtcNow.AddSeconds(90)
  $nextCheck = [DateTime]::MinValue
  $lastStatus = [DateTime]::MinValue
  while ([DateTime]::UtcNow -lt $deadline) {
    if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
    if ($tunnelProcess.HasExited) { throw "SSH-туннель завершился с кодом $($tunnelProcess.ExitCode)." }

    $combinedLogs = ''
    foreach ($logPath in @($stdoutLog, $stderrLog)) {
      if (Test-Path -LiteralPath $logPath) {
        $combinedLogs += "`n" + (Get-Content -LiteralPath $logPath -Raw -ErrorAction SilentlyContinue)
      }
    }
    if ($combinedLogs -match 'Allocated port\s+\d+\s+for remote forward') { $remoteForwardAllocated = $true }
    # Pinggy prints both aliases. The .free.pinggy.net hostname is the route already confirmed
    # in the player's phone browser; prefer it over run.pinggy-free.link, which can fail TLS in
    # Chromium behind local SOCKS relays even while a raw HTTPS probe succeeds.
    $match = [regex]::Match($combinedLogs, 'https://[a-z0-9-]+\.free\.pinggy\.net')
    if (!$match.Success) { $match = [regex]::Match($combinedLogs, 'https://[a-z0-9-]+\.run\.pinggy-free\.link') }
    if ($match.Success) { $publicOrigin = $match.Value }

    # Verify the public route the phone will use. Prefer direct HTTPS because the desktop's SOCKS
    # proxy can stall TLS to a newly issued Pinggy hostname even while that public route is live;
    # keep SOCKS as a fallback for networks where direct egress is blocked.
    if ($publicOrigin -and $remoteForwardAllocated -and [DateTime]::UtcNow -ge $nextCheck) {
      $verificationPasses = if ($proxyAvailable) { @('direct', 'proxy') } else { @('direct') }
      foreach ($route in $verificationPasses) {
        $probeArgs = @()
        if ($route -eq 'proxy') { $probeArgs = @("$socksPort") }
        $checkOutput = & $pythonPath @pythonArgs $checkScript $publicOrigin.Replace('https://','') @probeArgs 2>&1
        $checkExitCode = $LASTEXITCODE
        $lastCheckOutput = ($checkOutput | Out-String).Trim()
        if ($checkExitCode -eq 0) { $publicReady = $true; break }
      }
      if ($publicReady) { break }
      $nextCheck = [DateTime]::UtcNow.AddSeconds(2)
    }

    if (([DateTime]::UtcNow - $lastStatus).TotalSeconds -ge 5) {
      if ($publicOrigin) { Set-TunnelStatus 'waiting' 'Проверяю страницу игры, вход в комнату и игровой обмен с телефона.' $publicOrigin }
      else { Set-TunnelStatus 'waiting' 'Ожидаю временный публичный адрес от Pinggy.' }
      $lastStatus = [DateTime]::UtcNow
    }
    Start-Sleep -Milliseconds 250
  }

  if ($stopping) { return }
  if (!$publicReady) {
    $detail = if ($lastCheckOutput) { " $lastCheckOutput" } else { '' }
    if ($cloudflareFailure) { $detail += " Попытка Cloudflare: $cloudflareFailure." }
    if ($localRunFailure) { $detail += " Попытка localhost.run: $localRunFailure." }
    throw "За 90 секунд не удалось подтвердить загрузку игры, вход в комнату и игровой обмен.$detail"
  }

  Set-TunnelStatus 'ready' 'Страница, игровые файлы, вход телефона и обмен данными проверены; создаю приглашение.' $publicOrigin $true
  while (!$tunnelProcess.HasExited) {
    if (Test-Path -LiteralPath $TunnelStopFile) { $stopping = $true; break }
    Start-Sleep -Milliseconds 400
  }
  if (!$stopping) {
    $tunnelOutput = @(
      (Get-Content -LiteralPath $stdoutLog -Tail 40 -ErrorAction SilentlyContinue)
      (Get-Content -LiteralPath $stderrLog -Tail 40 -ErrorAction SilentlyContinue)
    ) -join "`r`n"
    if ($tunnelOutput -match '(?i)time exceeded|will expire in 60 minutes|expires? in 60 minutes') {
      throw 'Бесплатный Pinggy-туннель завершил временную сессию. Старая ссылка больше не работает; создайте новую онлайн-комнату и отправьте новый QR-код.'
    }
    throw "Публичный туннель завершился с кодом $($tunnelProcess.ExitCode)."
  }
} catch {
  $exitCode = 1
  $failureMessage = $_.Exception.Message
  Set-TunnelStatus 'failed' $failureMessage
} finally {
  $finalLogMessage = if ($exitCode -ne 0) { "ошибка: $failureMessage" } elseif ($stopping) { 'остановлен' } else { 'завершён' }
  $savedLog = Save-TunnelLog $finalLogMessage
  if ($exitCode -ne 0 -and $savedLog) {
    Set-TunnelStatus 'failed' "$failureMessage (журнал: $savedLog)"
  }
  if ($tunnelProcess -and !$tunnelProcess.HasExited) {
    Stop-Process -Id $tunnelProcess.Id -Force -ErrorAction SilentlyContinue
  }
  if ($null -eq $previousSocksPort) { Remove-Item Env:APEX_SOCKS_PORT -ErrorAction SilentlyContinue }
  else { $env:APEX_SOCKS_PORT = $previousSocksPort }
  if ($null -eq $previousHttpProxy) { Remove-Item Env:HTTP_PROXY -ErrorAction SilentlyContinue } else { $env:HTTP_PROXY = $previousHttpProxy }
  if ($null -eq $previousHttpsProxy) { Remove-Item Env:HTTPS_PROXY -ErrorAction SilentlyContinue } else { $env:HTTPS_PROXY = $previousHttpsProxy }
  if ($null -eq $previousAllProxy) { Remove-Item Env:ALL_PROXY -ErrorAction SilentlyContinue } else { $env:ALL_PROXY = $previousAllProxy }
  Remove-Item -LiteralPath $stdoutLog,$stderrLog,$sshConfigPath,$sshKnownHostsPath,$askpassPath -Force -ErrorAction SilentlyContinue
  if ($stopping) { Set-TunnelStatus 'stopped' 'Онлайн-туннель остановлен.' }
}

exit $exitCode
