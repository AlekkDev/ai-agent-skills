[CmdletBinding()]
param(
    [string]$StatsPath = '',
    [string]$LogPath = '',
    [string]$DonePath = '',
    [long]$StartMs = 0,
    [string]$Title = 'dsh-worker',
    [string]$Profile = 'openkodo',
    [int]$PollMs = 500
)

# Live throughput watcher for dsh-plugin-stats and/or a dsh worker log.
# - Standalone:  ./watch_tps.ps1 [-StatsPath <samples.jsonl>] [-Title '<name>']
# - Tab viewer:  ./watch_tps.ps1 -LogPath <log> -DonePath <done> -StatsPath <samples.jsonl> -StartMs <epochMs>
# Reads only step samples with kind == "step" and time >= StartMs from samples.jsonl.
# Portable: defaults derive from $env:USERPROFILE, no hardcoded usernames or paths.

$ErrorActionPreference = 'Continue'

if ([string]::IsNullOrWhiteSpace($StatsPath)) {
    if (-not [string]::IsNullOrWhiteSpace($env:DSH_STATS_PATH)) {
        $StatsPath = $env:DSH_STATS_PATH
    } else {
        $StatsPath = Join-Path (Join-Path $env:USERPROFILE '.dsh\stats') 'samples.jsonl'
    }
}

$nowMs = [long]((([DateTime]::UtcNow) - ([DateTime]'1970-01-01T00:00:00Z')).TotalMilliseconds)
if ($StartMs -le 0) { $StartMs = $nowMs }
if ($PollMs -lt 100) { $PollMs = 100 }

function Format-Elapsed {
    param([TimeSpan]$Span)
    return ('{0:00}:{1:00}' -f [int][Math]::Floor($Span.TotalMinutes), $Span.Seconds)
}

function Show-Status {
    param(
        [int]$StepCount,
        $Tps,
        [long]$OutputTokens,
        [TimeSpan]$Elapsed
    )
    $tpsText = if ($null -ne $Tps) { ('{0:0.0}' -f [double]$Tps) } else { 'n/a' }
    Write-Host ('[STATUS] step {0} | live {1} tok/s | {2} output tokens | elapsed {3}' -f $StepCount, $tpsText, $OutputTokens, (Format-Elapsed $Elapsed)) -ForegroundColor DarkCyan
}

Write-Host ('[dsh_tab] {0} | profile: {1} | start: {2}' -f $Title, $Profile, (Get-Date -Format 'HH:mm:ss')) -ForegroundColor Cyan
Write-Host ('[dsh_tab] stats: {0}' -f $StatsPath) -ForegroundColor DarkGray
if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
    Write-Host ('[dsh_tab] log: {0}' -f $LogPath) -ForegroundColor DarkGray
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$logFs = $null
$logPendingBuilder = New-Object System.Text.StringBuilder
$statsFs = $null
$statsPendingBuilder = New-Object System.Text.StringBuilder
$buffer = New-Object byte[] 8192
$statsNextPollMs = 0
$stepCount = 0
$totalOutTokens = [long]0
$lastTps = $null
$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$done = $false
$exitCode = 0

function Read-TextLines {
    param($Stream, [System.Text.StringBuilder]$Pending, [switch]$Live)
    if ($null -eq $Stream) { return }
    while (($n = $Stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
        [void]$Pending.Append($utf8.GetString($buffer, 0, $n))
        $text = $Pending.ToString()
        $lastNl = $text.LastIndexOf("`n")
        if ($lastNl -lt 0) { continue }
        $complete = $text.Substring(0, $lastNl + 1)
        $rest = $text.Substring($lastNl + 1)
        [void]$Pending.Clear()
        [void]$Pending.Append($rest)
        foreach ($rawLine in $complete.Split("`n")) {
            if ($rawLine.Length -eq 0) { continue }
            if ($Live) { Write-Host ($rawLine.TrimEnd("`r")) }
        }
    }
}

function Invoke-StatsPoll {
    # Tails samples.jsonl and reports completed step entries with time >= StartMs.
    param([System.Text.StringBuilder]$Pending, [ref]$StepCount, [ref]$OutputTokens, [ref]$Tps)
    if (-not (Test-Path -LiteralPath $StatsPath)) { return }
    if ($null -eq $script:statsFs) {
        try {
            $script:statsFs = New-Object System.IO.FileStream($StatsPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
        } catch {
            $script:statsFs = $null
            return
        }
    }
    try {
        while (($n = $script:statsFs.Read($buffer, 0, $buffer.Length)) -gt 0) {
            [void]$Pending.Append($utf8.GetString($buffer, 0, $n))
            $text = $Pending.ToString()
            $lastNl = $text.LastIndexOf("`n")
            if ($lastNl -lt 0) { continue }
            $complete = $text.Substring(0, $lastNl + 1)
            $rest = $text.Substring($lastNl + 1)
            [void]$Pending.Clear()
            [void]$Pending.Append($rest)
            foreach ($rawLine in $complete.Split("`n")) {
                $line = $rawLine.Trim()
                if ($line.Length -eq 0) { continue }
                try { $entry = $line | ConvertFrom-Json } catch { continue }
                if ($null -eq $entry) { continue }
                if ($entry.kind -ne 'step') { continue }
                if ($null -eq $entry.time) { continue }
                if ([long]$entry.time -lt $StartMs) { continue }
                $StepCount.Value = $StepCount.Value + 1
                if ($null -ne $entry.outputTokens) {
                    $OutputTokens.Value = $OutputTokens.Value + [long]$entry.outputTokens
                }
                if ($null -ne $entry.tps) {
                    $Tps.Value = $entry.tps
                }
                Show-Status -StepCount $StepCount.Value -Tps $Tps.Value -OutputTokens $OutputTokens.Value -Elapsed $stopwatch.Elapsed
            }
        }
    } catch {
        # Ignore transient read errors and retry on the next poll.
    }
}

while (-not $done) {
    # 1) Stream new log lines live when attached to a worker log.
    if (-not [string]::IsNullOrWhiteSpace($LogPath)) {
        if ($null -eq $logFs -and (Test-Path -LiteralPath $LogPath)) {
            try {
                $logFs = New-Object System.IO.FileStream($LogPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete))
            } catch {
                $logFs = $null
            }
        }
        if ($null -ne $logFs) {
            try { Read-TextLines -Stream $logFs -Pending $logPendingBuilder -Live } catch { }
        }
    }

    # 2) Poll samples.jsonl for new completed step entries.
    $elapsedMs = $stopwatch.Elapsed.TotalMilliseconds
    if ($elapsedMs -ge $statsNextPollMs) {
        $statsNextPollMs = $elapsedMs + $PollMs
        $null = Invoke-StatsPoll -Pending $statsPendingBuilder -StepCount ([ref]$stepCount) -OutputTokens ([ref]$totalOutTokens) -Tps ([ref]$lastTps)
    }

    # 3) Completion check (only when launched as a tab viewer with a .done sentinel).
    if (-not [string]::IsNullOrWhiteSpace($DonePath) -and (Test-Path -LiteralPath $DonePath)) {
        Start-Sleep -Milliseconds 150
        if ($null -ne $logFs) {
            for ($pass = 0; $pass -lt 3; $pass++) {
                try { Read-TextLines -Stream $logFs -Pending $logPendingBuilder -Live } catch { }
                Start-Sleep -Milliseconds 60
            }
        }
        $remainder = $logPendingBuilder.ToString()
        if ($remainder.Length -gt 0) {
            Write-Host ($remainder.TrimEnd("`r", "`n"))
            [void]$logPendingBuilder.Clear()
        }
        try { $rawDone = [System.IO.File]::ReadAllText($DonePath).Trim() } catch { $rawDone = '' }
        $parsed = 0
        if ([int]::TryParse($rawDone, [ref]$parsed)) { $exitCode = $parsed }
        $null = Invoke-StatsPoll -Pending $statsPendingBuilder -StepCount ([ref]$stepCount) -OutputTokens ([ref]$totalOutTokens) -Tps ([ref]$lastTps)
        $done = $true
        break
    }

    Start-Sleep -Milliseconds 150
}

$elapsed = $stopwatch.Elapsed
$avgTps = 0.0
if ($elapsed.TotalSeconds -gt 0.001) {
    $avgTps = [double]$totalOutTokens / $elapsed.TotalSeconds
}
Write-Host ''
Write-Host '============================================================' -ForegroundColor Green
Write-Host ('DONE | ExitCode={0} | Elapsed={1} | Avg tok/s={2:0.0} | Total output tokens={3}' -f $exitCode, (Format-Elapsed $elapsed), $avgTps, $totalOutTokens) -ForegroundColor Green
Write-Host '============================================================' -ForegroundColor Green

if ($null -ne $logFs) { try { $logFs.Dispose() } catch { } }
if ($null -ne $statsFs) { try { $statsFs.Dispose() } catch { } }
