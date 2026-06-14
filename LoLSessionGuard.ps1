Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = "Stop"

$appName = "LoL LCU Session Guard"
$stateDir = Join-Path $env:LOCALAPPDATA "LoLSessionGuard"
$statePath = Join-Path $stateDir "state.json"
$configPath = Join-Path $stateDir "config.json"
$runtimeLogPath = Join-Path $stateDir "runtime.log"
$startupRegistryPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$startupRegistryName = "LoLSessionGuard"

$defaultConfig = [ordered]@{
    MaxGamesPerDay = 2
    PollSeconds = 5
    AutoStartMonitoring = $true
    Language = "en"
    Action = "KillProcess"
    GameProcessNames = @(
        "League of Legends"
    )
    ExtraCloseProcessNames = @(
        "LeagueClient",
        "LeagueClientUx",
        "LeagueClientUxRender",
        "League of Legends",
        "LeagueCrashHandler64",
        "Client",
        "RiotClientServices",
        "tcls_core",
        "wegame",
        "wegame_env",
        "icreateLol",
        "LolAICoach",
        "TQMCenter",
        "TenioDL"
    )
    FirewallRulePrefix = "LoLSessionGuard"
}

function Ensure-AppData {
    if (-not (Test-Path -LiteralPath $stateDir)) {
        New-Item -ItemType Directory -Path $stateDir | Out-Null
    }
}

function Write-RuntimeLog {
    param([string]$Message)

    try {
        Ensure-AppData
        $line = "{0}  {1}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Message
        Add-Content -LiteralPath $runtimeLogPath -Value $line -Encoding UTF8
    }
    catch { }
}

function ConvertTo-Hashtable {
    param([object]$Object)

    if ($null -eq $Object) { return $null }
    if ($Object -is [System.Collections.IDictionary]) {
        $hash = @{}
        foreach ($key in $Object.Keys) {
            $hash[$key] = ConvertTo-Hashtable $Object[$key]
        }
        return $hash
    }
    if ($Object -is [System.Collections.IEnumerable] -and $Object -isnot [string]) {
        $items = @()
        foreach ($item in $Object) {
            $items += ConvertTo-Hashtable $item
        }
        return $items
    }
    if ($Object.PSObject.Properties.Count -gt 0 -and $Object.GetType().Name -eq "PSCustomObject") {
        $hash = @{}
        foreach ($property in $Object.PSObject.Properties) {
            $hash[$property.Name] = ConvertTo-Hashtable $property.Value
        }
        return $hash
    }
    return $Object
}

function Copy-Dictionary {
    param([System.Collections.IDictionary]$Dictionary)

    $copy = @{}
    foreach ($key in $Dictionary.Keys) {
        $copy[$key] = ConvertTo-Hashtable $Dictionary[$key]
    }
    return $copy
}

function Load-JsonFile {
    param(
        [string]$Path,
        [System.Collections.IDictionary]$Fallback
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return Copy-Dictionary $Fallback
    }

    try {
        $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($json)) {
            return Copy-Dictionary $Fallback
        }
        $loaded = ConvertTo-Hashtable ($json | ConvertFrom-Json)
        $merged = Copy-Dictionary $Fallback
        foreach ($key in $loaded.Keys) {
            $merged[$key] = $loaded[$key]
        }
        return $merged
    }
    catch {
        Write-RuntimeLog "Failed to load JSON ${Path}: $($_.Exception.Message)"
        return Copy-Dictionary $Fallback
    }
}

function Save-JsonFile {
    param(
        [string]$Path,
        [System.Collections.IDictionary]$Data
    )

    Ensure-AppData
    $Data | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Today-Key {
    return (Get-Date).ToString("yyyy-MM-dd")
}

function New-DefaultState {
    return @{
        Date = Today-Key
        Count = 0
        CountedGameIds = @()
        LastPhase = ""
        CurrentGameId = ""
        LastActionGameId = ""
        LastActionAt = $null
        LimitWarningGameId = ""
        LimitWarningAt = $null
        Logs = @()
    }
}

function Load-State {
    $state = Load-JsonFile -Path $statePath -Fallback (New-DefaultState)
    if ($state.Date -ne (Today-Key)) {
        $state = New-DefaultState
    }
    if ($null -eq $state.CountedGameIds) { $state.CountedGameIds = @() }
    if ($null -eq $state.Logs) { $state.Logs = @() }
    if ($null -eq $state.LastPhase) { $state.LastPhase = "" }
    if ($null -eq $state.CurrentGameId) { $state.CurrentGameId = "" }
    if ($null -eq $state.LastActionGameId) { $state.LastActionGameId = "" }
    if ($null -eq $state.LimitWarningGameId) { $state.LimitWarningGameId = "" }
    return $state
}

function Save-State {
    Save-JsonFile -Path $statePath -Data $script:state
}

function Write-Log {
    param([string]$Message)

    $line = "{0}  {1}" -f (Get-Date).ToString("HH:mm:ss"), $Message
    $script:state.Logs = @($line) + @($script:state.Logs | Select-Object -First 199)
    if ($script:logBox) {
        $script:logBox.Lines = @($script:state.Logs)
    }
    Save-State
    Write-RuntimeLog $Message
}

function T {
    param([string]$Key)

    if ($script:config.Language -eq "zh-CN") {
        switch ($Key) {
            "LimitSettings" { return "LCU 限制设置" }
            "DailyLimit" { return "每日上限" }
            "PollInterval" { return "检测间隔（秒）" }
            "Language" { return "语言" }
            "CloseProcesses" { return "关闭游戏进程" }
            "BlockNetwork" { return "阻断游戏网络" }
            "Log" { return "日志" }
            "Actions" { return "操作" }
            "Start" { return "开始" }
            "Pause" { return "暂停" }
            "ResetToday" { return "重置今日" }
            "SaveSettings" { return "保存设置" }
            "CheckLCU" { return "检查 LCU" }
            "OpenLog" { return "打开日志" }
            "CopyDiag" { return "复制诊断" }
            "CloseNow" { return "立即关闭游戏" }
            "EnableStartup" { return "开机启动" }
            "DisableStartup" { return "关闭开机启动" }
            "Monitoring" { return "监控中" }
            "Paused" { return "已暂停" }
            "Today" { return "今日" }
            "Status" { return "状态" }
            "LcuNotChecked" { return "LCU：尚未检查" }
            "LcuDisconnected" { return "LCU：未连接" }
            "ClosingIn" { return "已达到上限：将在 {0} 秒后关闭" }
            "LimitReachedMessage" { return "已达到每日上限。客户端将在 10 秒后关闭。" }
            default { return $Key }
        }
    }

    switch ($Key) {
        "LimitSettings" { return "LCU Limit Settings" }
        "DailyLimit" { return "Daily limit" }
        "PollInterval" { return "Poll interval (sec)" }
        "Language" { return "Language" }
        "CloseProcesses" { return "Close game processes" }
        "BlockNetwork" { return "Block game network" }
        "Log" { return "Log" }
        "Actions" { return "Actions" }
        "Start" { return "Start" }
        "Pause" { return "Pause" }
        "ResetToday" { return "Reset today" }
        "SaveSettings" { return "Save settings" }
        "CheckLCU" { return "Check LCU" }
        "OpenLog" { return "Open log" }
        "CopyDiag" { return "Copy diag" }
        "CloseNow" { return "Close game now" }
        "EnableStartup" { return "Enable startup" }
        "DisableStartup" { return "Disable startup" }
        "Monitoring" { return "Monitoring" }
        "Paused" { return "Paused" }
        "Today" { return "Today" }
        "Status" { return "Status" }
        "LcuNotChecked" { return "LCU: not checked yet" }
        "LcuDisconnected" { return "LCU: disconnected" }
        "ClosingIn" { return "LIMIT REACHED: closing in {0}s" }
        "LimitReachedMessage" { return "Daily limit reached. The client will be closed in 10 seconds." }
        default { return $Key }
    }
}

function Normalize-ProcessName {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }
    return $Name.Trim() -replace "\.exe$", ""
}

function Parse-ProcessNames {
    param([string]$Text)

    return @(
        $Text -split "[,`r`n]+" |
            ForEach-Object { Normalize-ProcessName $_ } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Select-Object -Unique
    )
}

function Get-MatchingProcesses {
    param([string[]]$Names)

    $normalized = @($Names | ForEach-Object { Normalize-ProcessName $_ } | Where-Object { $_ })
    if ($normalized.Count -eq 0) { return @() }

    $processes = @()
    foreach ($name in $normalized) {
        $processes += @(Get-Process -Name $name -ErrorAction SilentlyContinue)
    }
    return @($processes | Sort-Object Id -Unique)
}

function Get-MatchingProcessIds {
    param([string[]]$Names)

    $ids = @()
    $normalized = @($Names | ForEach-Object { Normalize-ProcessName $_ } | Where-Object { $_ } | Select-Object -Unique)
    if ($normalized.Count -eq 0) { return @() }

    foreach ($process in Get-MatchingProcesses -Names $normalized) {
        $ids += [int]$process.Id
    }

    try {
        $filters = @()
        foreach ($name in $normalized) {
            $exe = $name
            if (-not $exe.EndsWith(".exe", [StringComparison]::OrdinalIgnoreCase)) {
                $exe = "$exe.exe"
            }
            $escaped = $exe.Replace("'", "''")
            $filters += "Name='$escaped'"
        }

        if ($filters.Count -gt 0) {
            $filter = $filters -join " OR "
            $cimProcesses = @(Get-CimInstance Win32_Process -Filter $filter -ErrorAction Stop)
            foreach ($process in $cimProcesses) {
                $ids += [int]$process.ProcessId
            }
        }
    }
    catch {
        Write-Log "CIM process lookup failed while closing game: $($_.Exception.Message)"
    }

    return @($ids | Sort-Object -Unique)
}

function Get-ClientCimProcesses {
    try {
        $processes = @(Get-CimInstance Win32_Process -Filter "Name='LeagueClientUx.exe'" -ErrorAction Stop)
        $script:lastDiag.ProcessCount = $processes.Count
        if ($processes.Count -gt 0) {
            $script:lastDiag.ProcessIds = (($processes | ForEach-Object { $_.ProcessId }) -join ",")
        }
        return $processes
    }
    catch {
        $script:lastDiag.ProcessError = $_.Exception.Message
        Write-Log "Could not query LeagueClientUx.exe through WMI/CIM: $($_.Exception.Message)"
        return @()
    }
}

function Get-CommandLineValue {
    param(
        [string]$CommandLine,
        [string]$Name
    )

    if ([string]::IsNullOrWhiteSpace($CommandLine)) { return $null }
    $pattern = "--" + [regex]::Escape($Name) + "=(?:""([^""]+)""|([^ ]+))"
    $match = [regex]::Match($CommandLine, $pattern)
    if (-not $match.Success) { return $null }
    $value = if ($match.Groups[1].Success) { $match.Groups[1].Value } else { $match.Groups[2].Value }
    return $value.Trim().Trim('"')
}

function Get-LcuConnection {
    foreach ($process in Get-ClientCimProcesses) {
        $port = Get-CommandLineValue -CommandLine $process.CommandLine -Name "app-port"
        $token = Get-CommandLineValue -CommandLine $process.CommandLine -Name "remoting-auth-token"
        $script:lastDiag.CommandLineSeen = -not [string]::IsNullOrWhiteSpace($process.CommandLine)
        $script:lastDiag.Port = if ($port) { [string]$port } else { "" }
        $script:lastDiag.TokenFound = -not [string]::IsNullOrWhiteSpace($token)
        if ($port -and $token) {
            $parsedPort = 0
            if (-not [int]::TryParse($port, [ref]$parsedPort)) {
                $script:lastDiag.Error = "Invalid LCU app-port value: $port"
                Write-Log "Invalid LCU app-port value: $port"
                continue
            }

            return @{
                Source = "process:$($process.ProcessId)"
                Port = $parsedPort
                Token = $token
                Protocol = "https"
            }
        }
    }

    return $null
}

function New-DiagnosticState {
    return [ordered]@{
        CheckedAt = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        IsAdmin = Test-IsAdministrator
        ProcessCount = 0
        ProcessIds = ""
        ProcessError = ""
        CommandLineSeen = $false
        Port = ""
        TokenFound = $false
        Endpoint = ""
        HttpOk = $false
        Phase = ""
        GameId = ""
        Error = ""
    }
}

function Format-DiagnosticState {
    $diag = $script:lastDiag
    if (-not $diag) { return "No LCU diagnostic yet." }

    return @(
        "CheckedAt=$($diag.CheckedAt)"
        "IsAdmin=$($diag.IsAdmin)"
        "LeagueClientUxCount=$($diag.ProcessCount)"
        "Pids=$($diag.ProcessIds)"
        "CommandLineSeen=$($diag.CommandLineSeen)"
        "Port=$($diag.Port)"
        "TokenFound=$($diag.TokenFound)"
        "Endpoint=$($diag.Endpoint)"
        "HttpOk=$($diag.HttpOk)"
        "Phase=$($diag.Phase)"
        "GameId=$($diag.GameId)"
        "Error=$($diag.Error)"
    ) -join "; "
}

function Enable-SelfSignedHttps {
    if (-not ([System.Management.Automation.PSTypeName]"TrustAllCertsPolicy").Type) {
        Add-Type @"
using System.Net;
using System.Security.Cryptography.X509Certificates;
public class TrustAllCertsPolicy : ICertificatePolicy {
    public bool CheckValidationResult(ServicePoint srvPoint, X509Certificate certificate, WebRequest request, int certificateProblem) {
        return true;
    }
}
"@
    }

    [System.Net.ServicePointManager]::CertificatePolicy = New-Object TrustAllCertsPolicy
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
}

function Invoke-LcuGet {
    param(
        [hashtable]$Connection,
        [string]$Path
    )

    Enable-SelfSignedHttps
    $pair = "riot:$($Connection.Token)"
    $bytes = [Text.Encoding]::ASCII.GetBytes($pair)
    $basic = [Convert]::ToBase64String($bytes)
    $headers = @{ Authorization = "Basic $basic" }
    $protocol = if ($Connection.Protocol) { $Connection.Protocol } else { "https" }
    $uri = "{0}://127.0.0.1:{1}{2}" -f $protocol, $Connection.Port, $Path
    $script:lastDiag.Endpoint = $Path

    return Invoke-RestMethod -Uri $uri -Headers $headers -Method Get -TimeoutSec 3
}

function Get-LcuGameflow {
    $script:lastDiag = New-DiagnosticState
    $connection = Get-LcuConnection
    if (-not $connection) {
        $script:lastDiag.Error = "LCU command line not found or missing port/token."
        return @{
            Connected = $false
            Source = ""
            Phase = ""
            GameId = ""
            Error = "LCU command line not found. Start the League client and make sure LeagueClientUx.exe is running."
        }
    }

    try {
        $phase = Invoke-LcuGet -Connection $connection -Path "/lol-gameflow/v1/gameflow-phase"
        $script:lastDiag.HttpOk = $true
        $script:lastDiag.Phase = [string]$phase
        $gameId = ""
        try {
            $session = Invoke-LcuGet -Connection $connection -Path "/lol-gameflow/v1/session"
            if ($session -and $session.gameData -and $session.gameData.gameId) {
                $gameId = [string]$session.gameData.gameId
                $script:lastDiag.GameId = $gameId
            }
        }
        catch { }

        return @{
            Connected = $true
            Source = $connection.Source
            Phase = [string]$phase
            GameId = $gameId
            Error = ""
        }
    }
    catch {
        $script:lastDiag.Error = $_.Exception.Message
        return @{
            Connected = $false
            Source = $connection.Source
            Phase = ""
            GameId = ""
            Error = $_.Exception.Message
        }
    }
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-ProcessPath {
    param([System.Diagnostics.Process]$Process)

    try {
        if ($Process.Path) { return $Process.Path }
    }
    catch { }

    try {
        $cim = Get-CimInstance Win32_Process -Filter "ProcessId = $($Process.Id)" -ErrorAction Stop
        return $cim.ExecutablePath
    }
    catch {
        return $null
    }
}

function Stop-LoLProcesses {
    $targetIds = @(Get-MatchingProcessIds -Names $script:config.ExtraCloseProcessNames)
    if ($targetIds.Count -eq 0) {
        Write-Log "No configured League processes found to stop."
        return
    }

    Write-Log "Close request found target PIDs: $($targetIds -join ', ')"

    foreach ($targetPid in $targetIds) {
        try {
            $process = Get-Process -Id $targetPid -ErrorAction Stop
            Stop-Process -Id $targetPid -Force -ErrorAction Stop
            Write-Log "Stopped process: $($process.ProcessName) (PID $targetPid)"
        }
        catch {
            Write-Log "Failed to stop PID ${targetPid}: $($_.Exception.Message)"
        }
    }
}

function Block-LoLNetwork {
    if (-not (Test-IsAdministrator)) {
        Write-Log "Firewall blocking requires administrator rights; falling back to stopping processes."
        Stop-LoLProcesses
        return
    }

    $gameProcesses = @(Get-MatchingProcesses -Names $script:config.GameProcessNames)
    $paths = @()
    foreach ($process in $gameProcesses) {
        $path = Get-ProcessPath -Process $process
        if ($path -and (Test-Path -LiteralPath $path)) {
            $paths += $path
        }
    }

    $paths = @($paths | Select-Object -Unique)
    if ($paths.Count -eq 0) {
        Write-Log "Could not resolve game executable path; falling back to stopping processes."
        Stop-LoLProcesses
        return
    }

    foreach ($path in $paths) {
        $ruleName = "{0} {1}" -f $script:config.FirewallRulePrefix, ([IO.Path]::GetFileName($path))
        try {
            $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
            if ($existing) {
                Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction Stop
            }
            New-NetFirewallRule -DisplayName $ruleName -Direction Outbound -Action Block -Program $path -Profile Any | Out-Null
            Write-Log "Added outbound block rule: $ruleName"
        }
        catch {
            Write-Log "Failed to add firewall rule: $($_.Exception.Message)"
        }
    }
}

function Invoke-LimitAction {
    param([string]$GameId)

    if ($script:state.LastActionGameId -eq $GameId) {
        return
    }

    $script:state.LastActionGameId = $GameId
    $script:state.LastActionAt = (Get-Date).ToString("o")
    Save-State

    if ($script:config.Action -eq "BlockNetwork") {
        Block-LoLNetwork
    }
    else {
        Stop-LoLProcesses
    }
}

function Schedule-LimitAction {
    param(
        [string]$GameId,
        [string]$Reason = "Daily limit reached"
    )

    if ([string]::IsNullOrWhiteSpace($GameId)) { return }
    if (-not [string]::IsNullOrWhiteSpace($script:pendingLimitGameId)) { return }
    if ($script:state.LastActionGameId -eq $GameId) { return }
    if ($script:state.LimitWarningGameId -eq $GameId) { return }

    $script:state.LimitWarningGameId = $GameId
    $script:state.LimitWarningAt = (Get-Date).ToString("o")
    $script:pendingLimitGameId = $GameId
    $script:pendingLimitCloseAt = (Get-Date).AddSeconds(10)
    Save-State

    Write-Log "$Reason. Warning user; closing client in 10 seconds. Trigger=$GameId"
    Update-Ui

    if ($script:limitCloseTimer) {
        $script:limitCloseTimer.Stop()
        $script:limitCloseTimer.Start()
    }

    [Windows.Forms.MessageBox]::Show(
        (T "LimitReachedMessage"),
        $appName,
        [Windows.Forms.MessageBoxButtons]::OK,
        [Windows.Forms.MessageBoxIcon]::Warning
    ) | Out-Null
}

function Process-PendingLimitAction {
    if ([string]::IsNullOrWhiteSpace($script:pendingLimitGameId)) { return }
    if ($null -eq $script:pendingLimitCloseAt) { return }
    if ((Get-Date) -lt $script:pendingLimitCloseAt) { return }

    $gameId = $script:pendingLimitGameId
    $script:pendingLimitGameId = ""
    $script:pendingLimitCloseAt = $null
    if ($script:limitCloseTimer) {
        $script:limitCloseTimer.Stop()
    }

    Write-Log "Daily limit countdown finished. Closing game $gameId now."
    Invoke-LimitAction -GameId $gameId
    Update-Ui
}

function Check-LcuGameflow {
    if ($script:state.Date -ne (Today-Key)) {
        $script:state = New-DefaultState
        Write-Log "Date changed; today count was reset."
    }

    $flow = Get-LcuGameflow
    $script:lastFlow = $flow
    Write-Log ("LCU diag: " + (Format-DiagnosticState))

    if (-not $flow.Connected) {
        if ($script:state.LastPhase -ne "Disconnected") {
            Write-Log "LCU disconnected: $($flow.Error)"
        }
        $script:state.LastPhase = "Disconnected"
        Save-State
        Update-Ui
        return
    }

    if ($flow.Phase -ne $script:state.LastPhase) {
        Write-Log "LCU GET /lol-gameflow/v1/gameflow-phase OK: phase=$($flow.Phase) source=$($flow.Source)"
    }

    $previousPhase = $script:state.LastPhase
    $previousGameId = $script:state.CurrentGameId

    if ($flow.Phase -eq "InProgress") {
        $gameId = $flow.GameId
        if ([string]::IsNullOrWhiteSpace($gameId)) {
            if (-not [string]::IsNullOrWhiteSpace($script:state.CurrentGameId)) {
                $gameId = $script:state.CurrentGameId
            }
            else {
                $gameId = "inprogress-" + (Get-Date).ToString("yyyyMMdd-HHmmss")
            }
        }
        $alreadyCounted = @($script:state.CountedGameIds) -contains $gameId
        $phaseEntered = $script:state.LastPhase -ne "InProgress"

        if (-not $alreadyCounted -and $phaseEntered) {
            $script:state.Count = [int]$script:state.Count + 1
            $script:state.CountedGameIds = @($script:state.CountedGameIds) + $gameId
            $script:state.CurrentGameId = $gameId
            Write-Log "Counted game $gameId. Today: $($script:state.Count)/$($script:config.MaxGamesPerDay)"
        }
    }

    if ($flow.Phase -ne "InProgress") {
        if ($previousPhase -eq "InProgress" -and -not [string]::IsNullOrWhiteSpace($previousGameId)) {
            Write-Log "Game ended: $previousGameId. Today: $($script:state.Count)/$($script:config.MaxGamesPerDay)"
            if ([int]$script:state.Count -ge [int]$script:config.MaxGamesPerDay) {
                Schedule-LimitAction -GameId $previousGameId -Reason "Daily limit reached after game ended"
            }
        }
        elseif ([int]$script:state.Count -ge [int]$script:config.MaxGamesPerDay) {
            $clientTriggerId = "client-$($flow.Source)-$(Today-Key)"
            Schedule-LimitAction -GameId $clientTriggerId -Reason "Daily limit already reached and League client is open"
        }
        $script:state.CurrentGameId = ""
    }

    $script:state.LastPhase = $flow.Phase
    Save-State
    Update-Ui
}

function Update-ConfigFromUi {
    $script:config.MaxGamesPerDay = [int]$script:maxGamesInput.Value
    $script:config.PollSeconds = [int]$script:pollInput.Value
    if ($script:languageCombo) {
        $script:config.Language = if ($script:languageCombo.SelectedIndex -eq 1) { "zh-CN" } else { "en" }
    }
    $script:config.Action = if ($script:blockNetworkRadio.Checked) { "BlockNetwork" } else { "KillProcess" }
    $script:config.GameProcessNames = @(Parse-ProcessNames $script:gameNamesBox.Text)
    $script:config.ExtraCloseProcessNames = @(Parse-ProcessNames $script:extraNamesBox.Text)
    Save-JsonFile -Path $configPath -Data $script:config
}

function Update-Language {
    if ($script:limitsGroup) { $script:limitsGroup.Text = T "LimitSettings" }
    if ($script:maxGamesLabel) { $script:maxGamesLabel.Text = T "DailyLimit" }
    if ($script:pollLabel) { $script:pollLabel.Text = T "PollInterval" }
    if ($script:languageLabel) { $script:languageLabel.Text = T "Language" }
    if ($script:killRadio) { $script:killRadio.Text = T "CloseProcesses" }
    if ($script:blockNetworkRadio) { $script:blockNetworkRadio.Text = T "BlockNetwork" }
    if ($script:logGroup) { $script:logGroup.Text = T "Log" }
    if ($script:actionsGroup) { $script:actionsGroup.Text = T "Actions" }
    if ($script:startButton) { $script:startButton.Text = T "Start" }
    if ($script:stopButton) { $script:stopButton.Text = T "Pause" }
    if ($script:resetButton) { $script:resetButton.Text = T "ResetToday" }
    if ($script:saveButton) { $script:saveButton.Text = T "SaveSettings" }
    if ($script:checkButton) { $script:checkButton.Text = T "CheckLCU" }
    if ($script:openLogButton) { $script:openLogButton.Text = T "OpenLog" }
    if ($script:copyDiagButton) { $script:copyDiagButton.Text = T "CopyDiag" }
    if ($script:manualCloseButton) { $script:manualCloseButton.Text = T "CloseNow" }
    if ($script:enableStartupButton) { $script:enableStartupButton.Text = T "EnableStartup" }
    if ($script:disableStartupButton) { $script:disableStartupButton.Text = T "DisableStartup" }
    Update-Ui
}

function Update-Ui {
    if (-not $script:countLabel) { return }

    $date = Today-Key
    $status = if ($script:monitoring) { T "Monitoring" } else { T "Paused" }
    $flowText = T "LcuNotChecked"

    if ($script:lastFlow) {
        if ($script:lastFlow.Connected) {
            $game = if ($script:lastFlow.GameId) { ", game $($script:lastFlow.GameId)" } else { "" }
            $flowText = "LCU: $($script:lastFlow.Phase)$game via $($script:lastFlow.Source)"
        }
        else {
            $flowText = "$(T "LcuDisconnected") - $($script:lastFlow.Error)"
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($script:pendingLimitGameId) -and $script:pendingLimitCloseAt) {
        $remaining = [Math]::Max(0, [int][Math]::Ceiling(($script:pendingLimitCloseAt - (Get-Date)).TotalSeconds))
        $flowText = "$flowText | $([string]::Format((T "ClosingIn"), $remaining))"
    }

    $script:countLabel.Text = "$(T "Today") ${date}: $($script:state.Count) / $($script:config.MaxGamesPerDay)"
    $script:statusLabel.Text = "$(T "Status"): $status"
    $script:flowLabel.Text = $flowText
    $script:startButton.Enabled = -not $script:monitoring
    $script:stopButton.Enabled = $script:monitoring
}

function Reset-TodayCount {
    $script:state = New-DefaultState
    Save-State
    Write-Log "Today count has been reset."
    Update-Ui
}

function Get-StartupCommand {
    $launcherPath = Join-Path $PSScriptRoot "Start-LoLSessionGuard.vbs"
    return "wscript.exe `"$launcherPath`""
}

function Test-StartupEnabled {
    try {
        $value = (Get-ItemProperty -LiteralPath $startupRegistryPath -Name $startupRegistryName -ErrorAction Stop).$startupRegistryName
        return ($value -eq (Get-StartupCommand))
    }
    catch {
        return $false
    }
}

function Enable-Startup {
    New-Item -Path $startupRegistryPath -Force | Out-Null
    New-ItemProperty -LiteralPath $startupRegistryPath -Name $startupRegistryName -Value (Get-StartupCommand) -PropertyType String -Force | Out-Null
    Write-Log "Startup enabled via HKCU Run."
}

function Disable-Startup {
    Remove-ItemProperty -LiteralPath $startupRegistryPath -Name $startupRegistryName -ErrorAction SilentlyContinue
    Write-Log "Startup disabled."
}

function Update-StartupButtons {
    if (-not $script:enableStartupButton -or -not $script:disableStartupButton) { return }
    $enabled = Test-StartupEnabled
    $script:enableStartupButton.Enabled = -not $enabled
    $script:disableStartupButton.Enabled = $enabled
}

try {
    Ensure-AppData
    $script:config = Load-JsonFile -Path $configPath -Fallback $defaultConfig
    $script:state = Load-State
    $script:monitoring = $false
    $script:lastFlow = $null
    $script:lastDiag = New-DiagnosticState
    $script:pendingLimitGameId = ""
    $script:pendingLimitCloseAt = $null

    $form = [Windows.Forms.Form]::new()
    $form.Text = $appName
    $form.Size = [Drawing.Size]::new(900, 640)
    $form.MinimumSize = [Drawing.Size]::new(820, 560)
    $form.StartPosition = "CenterScreen"
    $form.Font = [Drawing.Font]::new("Microsoft YaHei UI", 9)

    $main = [Windows.Forms.TableLayoutPanel]::new()
    $main.Dock = "Fill"
    $main.ColumnCount = 1
    $main.RowCount = 4
    $main.Padding = [Windows.Forms.Padding]::new(12)
    $main.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Absolute, 92)) | Out-Null
    $main.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Absolute, 112)) | Out-Null
    $main.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Percent, 100)) | Out-Null
    $main.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Absolute, 132)) | Out-Null
    $form.Controls.Add($main)

    $statusPanel = [Windows.Forms.TableLayoutPanel]::new()
    $statusPanel.Dock = "Fill"
    $statusPanel.ColumnCount = 2
    $statusPanel.RowCount = 1
    $statusPanel.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 100)) | Out-Null
    $statusPanel.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute, 220)) | Out-Null

    $statusTextPanel = [Windows.Forms.Panel]::new()
    $statusTextPanel.Dock = "Fill"
    $script:countLabel = [Windows.Forms.Label]::new()
    $script:countLabel.AutoSize = $true
    $script:countLabel.Font = [Drawing.Font]::new("Microsoft YaHei UI", 18, [Drawing.FontStyle]::Bold)
    $script:countLabel.Location = [Drawing.Point]::new(0, 0)
    $script:statusLabel = [Windows.Forms.Label]::new()
    $script:statusLabel.AutoSize = $true
    $script:statusLabel.Location = [Drawing.Point]::new(4, 42)
    $script:flowLabel = [Windows.Forms.Label]::new()
    $script:flowLabel.AutoSize = $true
    $script:flowLabel.Location = [Drawing.Point]::new(4, 66)
    $statusTextPanel.Controls.AddRange(@($script:countLabel, $script:statusLabel, $script:flowLabel))

    $languagePanel = [Windows.Forms.TableLayoutPanel]::new()
    $languagePanel.Dock = "Top"
    $languagePanel.Height = 32
    $languagePanel.ColumnCount = 2
    $languagePanel.RowCount = 1
    $languagePanel.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute, 78)) | Out-Null
    $languagePanel.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 100)) | Out-Null
    $script:languageLabel = [Windows.Forms.Label]::new()
    $script:languageLabel.Text = "Language"
    $script:languageLabel.AutoSize = $true
    $script:languageLabel.Anchor = "Left"
    $script:languageCombo = [Windows.Forms.ComboBox]::new()
    $script:languageCombo.DropDownStyle = "DropDownList"
    [void]$script:languageCombo.Items.Add("English")
    [void]$script:languageCombo.Items.Add("中文")
    $script:languageCombo.SelectedIndex = if ($script:config.Language -eq "zh-CN") { 1 } else { 0 }
    $script:languageCombo.Dock = "Fill"
    $languagePanel.Controls.Add($script:languageLabel, 0, 0)
    $languagePanel.Controls.Add($script:languageCombo, 1, 0)

    $statusPanel.Controls.Add($statusTextPanel, 0, 0)
    $statusPanel.Controls.Add($languagePanel, 1, 0)
    $main.Controls.Add($statusPanel, 0, 0)

    $script:limitsGroup = [Windows.Forms.GroupBox]::new()
    $script:limitsGroup.Text = "LCU Limit Settings"
    $script:limitsGroup.Dock = "Fill"
    $main.Controls.Add($script:limitsGroup, 0, 1)

    $limitsGrid = [Windows.Forms.TableLayoutPanel]::new()
    $limitsGrid.Dock = "Fill"
    $limitsGrid.ColumnCount = 4
    $limitsGrid.RowCount = 2
    $limitsGrid.Padding = [Windows.Forms.Padding]::new(10)
    $limitsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute, 132)) | Out-Null
    $limitsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute, 112)) | Out-Null
    $limitsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute, 148)) | Out-Null
    $limitsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 100)) | Out-Null
    $limitsGrid.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Absolute, 32)) | Out-Null
    $limitsGrid.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Absolute, 32)) | Out-Null
    $script:limitsGroup.Controls.Add($limitsGrid)

    $script:maxGamesLabel = [Windows.Forms.Label]::new()
    $script:maxGamesLabel.Text = "Daily limit"
    $script:maxGamesLabel.AutoSize = $true
    $script:maxGamesLabel.Anchor = "Left"
    $script:maxGamesInput = [Windows.Forms.NumericUpDown]::new()
    $script:maxGamesInput.Minimum = 0
    $script:maxGamesInput.Maximum = 20
    $script:maxGamesInput.Value = [decimal]$script:config.MaxGamesPerDay
    $script:maxGamesInput.Anchor = "Left"

    $script:pollLabel = [Windows.Forms.Label]::new()
    $script:pollLabel.Text = "Poll interval (sec)"
    $script:pollLabel.AutoSize = $true
    $script:pollLabel.Anchor = "Left"
    $script:pollInput = [Windows.Forms.NumericUpDown]::new()
    $script:pollInput.Minimum = 2
    $script:pollInput.Maximum = 60
    $script:pollInput.Value = [decimal]$script:config.PollSeconds
    $script:pollInput.Anchor = "Left"

    $actionPanel = [Windows.Forms.FlowLayoutPanel]::new()
    $actionPanel.Dock = "Fill"
    $script:killRadio = [Windows.Forms.RadioButton]::new()
    $script:killRadio.Text = "Close game processes"
    $script:killRadio.AutoSize = $true
    $script:blockNetworkRadio = [Windows.Forms.RadioButton]::new()
    $script:blockNetworkRadio.Text = "Block game network"
    $script:blockNetworkRadio.AutoSize = $true
    if ($script:config.Action -eq "BlockNetwork") {
        $script:blockNetworkRadio.Checked = $true
    }
    else {
        $script:killRadio.Checked = $true
    }
    $actionPanel.Controls.AddRange(@($script:killRadio, $script:blockNetworkRadio))

    $limitsGrid.Controls.Add($script:maxGamesLabel, 0, 0)
    $limitsGrid.Controls.Add($script:maxGamesInput, 1, 0)
    $limitsGrid.Controls.Add($script:pollLabel, 2, 0)
    $limitsGrid.Controls.Add($script:pollInput, 3, 0)
    $limitsGrid.Controls.Add($actionPanel, 1, 1)
    $limitsGrid.SetColumnSpan($actionPanel, 3)

    $script:gameNamesBox = [Windows.Forms.TextBox]::new()
    $script:gameNamesBox.Text = (@($script:config.GameProcessNames) -join [Environment]::NewLine)

    $script:extraNamesBox = [Windows.Forms.TextBox]::new()
    $script:extraNamesBox.Text = (@($script:config.ExtraCloseProcessNames) -join [Environment]::NewLine)

    $script:logGroup = [Windows.Forms.GroupBox]::new()
    $script:logGroup.Text = "Log"
    $script:logGroup.Dock = "Fill"
    $main.Controls.Add($script:logGroup, 0, 2)

    $script:logBox = [Windows.Forms.TextBox]::new()
    $script:logBox.Multiline = $true
    $script:logBox.ReadOnly = $true
    $script:logBox.ScrollBars = "Vertical"
    $script:logBox.Dock = "Fill"
    $script:logBox.Font = [Drawing.Font]::new("Consolas", 9)
    $script:logBox.Lines = @($script:state.Logs)
    $script:logGroup.Controls.Add($script:logBox)

    $script:actionsGroup = [Windows.Forms.GroupBox]::new()
    $script:actionsGroup.Text = "Actions"
    $script:actionsGroup.Dock = "Fill"
    $main.Controls.Add($script:actionsGroup, 0, 3)

    $actionsGrid = [Windows.Forms.TableLayoutPanel]::new()
    $actionsGrid.Dock = "Fill"
    $actionsGrid.ColumnCount = 5
    $actionsGrid.RowCount = 2
    $actionsGrid.Padding = [Windows.Forms.Padding]::new(10)
    $actionsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 20)) | Out-Null
    $actionsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 20)) | Out-Null
    $actionsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 20)) | Out-Null
    $actionsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 20)) | Out-Null
    $actionsGrid.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent, 20)) | Out-Null
    $actionsGrid.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Percent, 50)) | Out-Null
    $actionsGrid.RowStyles.Add([Windows.Forms.RowStyle]::new([Windows.Forms.SizeType]::Percent, 50)) | Out-Null
    $script:actionsGroup.Controls.Add($actionsGrid)

    $script:startButton = [Windows.Forms.Button]::new()
    $script:startButton.Text = "Start"
    $script:startButton.Dock = "Fill"
    $script:stopButton = [Windows.Forms.Button]::new()
    $script:stopButton.Text = "Pause"
    $script:stopButton.Dock = "Fill"
    $resetButton = [Windows.Forms.Button]::new()
    $resetButton.Text = "Reset today"
    $resetButton.Dock = "Fill"
    $script:resetButton = $resetButton
    $saveButton = [Windows.Forms.Button]::new()
    $saveButton.Text = "Save settings"
    $saveButton.Dock = "Fill"
    $script:saveButton = $saveButton
    $checkButton = [Windows.Forms.Button]::new()
    $checkButton.Text = "Check LCU"
    $checkButton.Dock = "Fill"
    $script:checkButton = $checkButton
    $openLogButton = [Windows.Forms.Button]::new()
    $openLogButton.Text = "Open log"
    $openLogButton.Dock = "Fill"
    $script:openLogButton = $openLogButton
    $copyDiagButton = [Windows.Forms.Button]::new()
    $copyDiagButton.Text = "Copy diag"
    $copyDiagButton.Dock = "Fill"
    $script:copyDiagButton = $copyDiagButton
    $manualCloseButton = [Windows.Forms.Button]::new()
    $manualCloseButton.Text = "Close game now"
    $manualCloseButton.Dock = "Fill"
    $script:manualCloseButton = $manualCloseButton
    $script:enableStartupButton = [Windows.Forms.Button]::new()
    $script:enableStartupButton.Text = "Enable startup"
    $script:enableStartupButton.Dock = "Fill"
    $script:disableStartupButton = [Windows.Forms.Button]::new()
    $script:disableStartupButton.Text = "Disable startup"
    $script:disableStartupButton.Dock = "Fill"

    $actionsGrid.Controls.Add($script:startButton, 0, 0)
    $actionsGrid.Controls.Add($script:stopButton, 1, 0)
    $actionsGrid.Controls.Add($saveButton, 2, 0)
    $actionsGrid.Controls.Add($checkButton, 3, 0)
    $actionsGrid.Controls.Add($manualCloseButton, 4, 0)
    $actionsGrid.Controls.Add($resetButton, 0, 1)
    $actionsGrid.Controls.Add($openLogButton, 1, 1)
    $actionsGrid.Controls.Add($copyDiagButton, 2, 1)
    $actionsGrid.Controls.Add($script:enableStartupButton, 3, 1)
    $actionsGrid.Controls.Add($script:disableStartupButton, 4, 1)

    $timer = [Windows.Forms.Timer]::new()
    $timer.Interval = [int]$script:config.PollSeconds * 1000
    $timer.Add_Tick({
        try {
            Check-LcuGameflow
        }
        catch {
            Write-Log "Check failed: $($_.Exception.Message)"
        }
    })

    $script:limitCloseTimer = [Windows.Forms.Timer]::new()
    $script:limitCloseTimer.Interval = 1000
    $script:limitCloseTimer.Add_Tick({
        try {
            Process-PendingLimitAction
            Update-Ui
        }
        catch {
            Write-Log "Limit countdown failed: $($_.Exception.Message)"
        }
    })

    $script:startButton.Add_Click({
        Update-ConfigFromUi
        $timer.Interval = [int]$script:config.PollSeconds * 1000
        $script:monitoring = $true
        $timer.Start()
        Write-Log "Monitoring started."
        Check-LcuGameflow
    })

    $script:stopButton.Add_Click({
        $script:monitoring = $false
        $timer.Stop()
        Write-Log "Monitoring paused."
        Update-Ui
    })

    $saveButton.Add_Click({
        Update-ConfigFromUi
        $timer.Interval = [int]$script:config.PollSeconds * 1000
        Write-Log "Settings saved."
        Update-Language
        Update-Ui
    })

    $script:languageCombo.Add_SelectedIndexChanged({
        if (-not $script:languageReady) { return }
        Update-ConfigFromUi
        Update-Language
        Write-Log "Language changed: $($script:config.Language)"
    })

    $resetButton.Add_Click({
        Reset-TodayCount
    })

    $checkButton.Add_Click({
        Update-ConfigFromUi
        Check-LcuGameflow
    })

    $openLogButton.Add_Click({
        try {
            Ensure-AppData
            if (-not (Test-Path -LiteralPath $runtimeLogPath)) {
                Set-Content -LiteralPath $runtimeLogPath -Value "" -Encoding UTF8
            }
            Start-Process notepad.exe -ArgumentList "`"$runtimeLogPath`""
        }
        catch {
            Write-Log "Failed to open runtime log: $($_.Exception.Message)"
        }
    })

    $copyDiagButton.Add_Click({
        try {
            [Windows.Forms.Clipboard]::SetText((Format-DiagnosticState))
            Write-Log "Copied latest LCU diagnostic to clipboard."
        }
        catch {
            Write-Log "Failed to copy diagnostic: $($_.Exception.Message)"
        }
    })

    $manualCloseButton.Add_Click({
        try {
            Update-ConfigFromUi
            Write-Log "Manual close requested."
            Stop-LoLProcesses
        }
        catch {
            Write-Log "Manual close failed: $($_.Exception.Message)"
        }
    })

    $script:enableStartupButton.Add_Click({
        try {
            Enable-Startup
            Update-StartupButtons
        }
        catch {
            Write-Log "Failed to enable startup: $($_.Exception.Message)"
        }
    })

    $script:disableStartupButton.Add_Click({
        try {
            Disable-Startup
            Update-StartupButtons
        }
        catch {
            Write-Log "Failed to disable startup: $($_.Exception.Message)"
        }
    })

    $form.Add_FormClosing({
        Save-State
    })

    $script:languageReady = $true
    Update-Language
    Update-Ui
    Update-StartupButtons

    if ($script:config.AutoStartMonitoring) {
        $script:monitoring = $true
        $timer.Start()
        Write-Log "App started; monitoring automatically enabled."
        Check-LcuGameflow
    }

    [void]$form.ShowDialog()
}
catch {
    Write-RuntimeLog "Fatal: $($_.Exception.Message)"
    [Windows.Forms.MessageBox]::Show($_.Exception.Message, "$appName failed to start", "OK", "Error") | Out-Null
    throw
}

