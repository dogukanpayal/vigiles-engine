param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$rawInput = [Console]::In.ReadToEnd()

$artifactDir = ""
$conversationId = ""

if (-not [string]::IsNullOrWhiteSpace($rawInput)) {
    $rawInput = $rawInput.Trim().Trim([char]65279)
    try {
        $payload = $rawInput | ConvertFrom-Json
        if ($payload.artifactDirectoryPath) { $artifactDir = $payload.artifactDirectoryPath }
        if ($payload.conversationId) { $conversationId = $payload.conversationId }
    } catch {}
}

if ([string]::IsNullOrWhiteSpace($artifactDir) -and -not [string]::IsNullOrWhiteSpace($conversationId)) {
    $artifactDir = Join-Path $HOME ".gemini\antigravity\brain\$conversationId"
}

# Vigiles Izolasyon Kontrolu:
# Bu oturumda /pro veya /lite komutu calistirilmamissa (artifact dizininde .vigiles_active yoksa)
# kanca hicbir islem yapmadan aninda cikar.
$isVigilesActive = $false
if (-not [string]::IsNullOrWhiteSpace($artifactDir) -and (Test-Path $artifactDir)) {
    $markerFile = Join-Path $artifactDir ".vigiles_active"
    if (Test-Path $markerFile) {
        $isVigilesActive = $true
    }
}

if (-not $isVigilesActive) {
    Write-Output "{}"
    exit 0
}

# Oturum kilidi ve izole mission kaydi guncellemesi (ADR-025)
try {
    $defaultConfigDir = Join-Path $HOME ".gemini\config"
    $cfgRoot = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) { $env:VIGILES_CONFIG_DIR } else { $defaultConfigDir }
    $missionsDir = Join-Path $cfgRoot "state\missions"
    $rawKey = if (-not [string]::IsNullOrWhiteSpace($conversationId)) { $conversationId } else { $artifactDir }
    if (-not [string]::IsNullOrWhiteSpace($rawKey) -and (Test-Path -LiteralPath $missionsDir)) {
        $safeKey = ($rawKey -replace '[^a-zA-Z0-9\-_]', '_')
        if ($safeKey.Length -gt 80) { $safeKey = $safeKey.Substring(0, 80) }
        $mFile = Join-Path $missionsDir "$safeKey.json"
        if (Test-Path -LiteralPath $mFile) {
            $mObj = [System.IO.File]::ReadAllText($mFile, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
            if ($mObj) {
                $mObj | Add-Member -NotePropertyName "status" -NotePropertyValue "COMPLETED" -Force
                $mObj | Add-Member -NotePropertyName "completedAt" -NotePropertyValue ([datetimeoffset]::Now.ToString("o")) -Force
                $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllText($mFile, ($mObj | ConvertTo-Json -Depth 5), $utf8NoBom)
            }
        }
    }
} catch {}

if (-not [string]::IsNullOrWhiteSpace($artifactDir)) {
    $sessPointer = Join-Path $artifactDir ".vigiles_session"
    if (Test-Path -LiteralPath $sessPointer) {
        try {
            $ptr = [System.IO.File]::ReadAllText($sessPointer, [System.Text.Encoding]::UTF8).Trim().Trim([char]65279) | ConvertFrom-Json
            $sessMgr = Join-Path $PSScriptRoot "vigiles_session_manager.ps1"
            if (-not (Test-Path -LiteralPath $sessMgr)) {
                $sessMgr = Join-Path $HOME ".gemini\config\scripts\vigiles_session_manager.ps1"
            }
            if (Test-Path -LiteralPath $sessMgr) {
                $wsHint = if ($ptr -and $ptr.effectiveWorkDir) { [string]$ptr.effectiveWorkDir } elseif ($ptr -and $ptr.repoRoot) { [string]$ptr.repoRoot } else { "" }
                if (-not [string]::IsNullOrWhiteSpace($wsHint)) {
                    $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $sessMgr -Action Complete -ConversationId $conversationId -ArtifactDir $artifactDir -WorkspacePath $wsHint -Json 2>$null
                }
            }
        } catch {}
    }
}

# Watchdog gecici dosya supurmesi (Yalnizca 1 saatten eski yetim payload/exec artıkları)
try {
    $wdTempDir = Join-Path ([System.IO.Path]::GetTempPath()) "vigiles_watchdog"
    if (Test-Path $wdTempDir) {
        $cutoff = (Get-Date).AddHours(-1)
        Get-ChildItem -Path $wdTempDir -File -ErrorAction SilentlyContinue |
            Where-Object { ($_.Name -match '^(cmd_|exec_)') -and ($_.LastWriteTime -lt $cutoff) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
} catch {}

Write-Output "{}"
exit 0
