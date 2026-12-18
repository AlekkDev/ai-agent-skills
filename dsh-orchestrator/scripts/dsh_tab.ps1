[CmdletBinding()]
param(
    [string]$Title = 'dsh-worker',
    [Parameter(Mandatory = $true)][string]$Prompt,
    [ValidateSet('openkodo', 'headless')]
    [string]$Profile = 'openkodo',
    [string]$StatsPath = '',
    [string]$LogDir = '',
    [string]$PermissionMode = 'danger-full-access'
)

# Launches a dsh worker, streams its output to stdout and a UTF-8 log file, and opens
# a live watcher tab in the reusable Windows Terminal window "dsh-agents".
# Portable: no hardcoded usernames or machine-specific paths.

$ErrorActionPreference = 'Stop'

$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
}

if ([string]::IsNullOrWhiteSpace($LogDir)) {
    if (-not [string]::IsNullOrWhiteSpace($env:DSH_LOG_DIR)) {
        $LogDir = $env:DSH_LOG_DIR
    } elseif (-not [string]::IsNullOrWhiteSpace($env:DSH_WORKSPACE)) {
        $LogDir = Join-Path $env:DSH_WORKSPACE '.dsh\logs'
    } else {
        $LogDir = Join-Path (Get-Location).Path '.dsh\logs'
    }
}
if (-not (Test-Path -LiteralPath $LogDir)) {
    New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
}

if ([string]::IsNullOrWhiteSpace($StatsPath)) {
    if (-not [string]::IsNullOrWhiteSpace($env:DSH_STATS_PATH)) {
        $StatsPath = $env:DSH_STATS_PATH
    } else {
        $StatsPath = Join-Path (Join-Path $env:USERPROFILE '.dsh\stats') 'samples.jsonl'
    }
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
$safeTitle = ($Title -replace '[^A-Za-z0-9._-]+', '_').Trim('_')
if ([string]::IsNullOrWhiteSpace($safeTitle)) { $safeTitle = 'worker' }
$baseName = '{0}_{1}_{2}' -f $stamp, $safeTitle, $PID
$logPath = Join-Path $LogDir ($baseName + '.log')
$donePath = Join-Path $LogDir ($baseName + '.done')
$viewerScript = Join-Path $scriptDir 'watch_tps.ps1'
$startMs = [long]((([DateTime]::UtcNow) - ([DateTime]'1970-01-01T00:00:00Z')).TotalMilliseconds)

function ConvertTo-ArgText {
    param([string]$Value)
    # Escape embedded double quotes for command-line forwarding to powershell.exe.
    return ('"' + ($Value -replace '"', '\"') + '"')
}

# Open the live viewer tab in a single reusable Windows Terminal window (best effort).
$wt = Get-Command wt.exe -ErrorAction SilentlyContinue
if ($null -eq $wt) {
    [Console]::Out.WriteLine('[dsh_tab] wt.exe not found; skipping Windows Terminal tab.')
    [Console]::Out.Flush()
} elseif (-not (Test-Path -LiteralPath $viewerScript)) {
    [Console]::Out.WriteLine('[dsh_tab] watch_tps.ps1 not found next to dsh_tab.ps1; skipping Windows Terminal tab.')
    [Console]::Out.Flush()
} else {
    $safeCmdTitle = $Title -replace '"', "'"
    $safeProfile = $Profile -replace '"', "'"
    $launchArgs = '-w dsh-agents new-tab --title {0} --suppressApplicationTitle powershell -NoExit -ExecutionPolicy Bypass -File {1} -LogPath {2} -DonePath {3} -StatsPath {4} -StartMs {5} -Title {6} -Profile {7}' -f `
        (ConvertTo-ArgText $safeCmdTitle), (ConvertTo-ArgText $viewerScript), (ConvertTo-ArgText $logPath), (ConvertTo-ArgText $donePath), (ConvertTo-ArgText $StatsPath), $startMs, (ConvertTo-ArgText $safeCmdTitle), (ConvertTo-ArgText $safeProfile)
    try {
        Start-Process -FilePath $wt.Source -ArgumentList $launchArgs | Out-Null
    } catch {
        [Console]::Out.WriteLine('[dsh_tab] Could not open Windows Terminal tab: ' + $_.Exception.Message)
        [Console]::Out.Flush()
    }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$logWriter = $null
$exitCode = 1

try {
    $logWriter = New-Object System.IO.StreamWriter($logPath, $false, $utf8)
    $logWriter.AutoFlush = $true

    $env:DSH_PERMISSION_MODE = $PermissionMode
    $cleanPrompt = ($Prompt -replace '[\r\n]+', ' ').Trim()

    $dshCmd = Get-Command dsh -ErrorAction SilentlyContinue
    if ($null -eq $dshCmd) {
        throw 'dsh command not found on PATH.'
    }

    # Stream each output line to the log file (flushed) and to stdout unchanged.
    $ErrorActionPreference = 'Continue'
    & $dshCmd.Source --profile $Profile $cleanPrompt 2>&1 | ForEach-Object {
        $line = if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.Exception.Message } else { $_.ToString() }
        $logWriter.WriteLine($line)
        $logWriter.Flush()
        [Console]::Out.WriteLine($line)
        [Console]::Out.Flush()
    }
    $exitCode = $LASTEXITCODE
    if ($null -eq $exitCode) { $exitCode = 0 }
} catch {
    $exitCode = 1
    $msg = '[dsh_tab] ERROR: ' + $_.Exception.Message
    if ($null -ne $logWriter) {
        try { $logWriter.WriteLine($msg); $logWriter.Flush() } catch { }
    }
    [Console]::Out.WriteLine($msg)
    [Console]::Out.Flush()
} finally {
    if ($null -ne $logWriter) {
        try { $logWriter.Dispose() } catch { }
    }
    try {
        [System.IO.File]::WriteAllText($donePath, [string]$exitCode, $utf8)
    } catch { }
}

exit $exitCode
