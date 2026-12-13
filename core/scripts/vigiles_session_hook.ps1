param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

$rawInput = [Console]::In.ReadToEnd()

if ([string]::IsNullOrWhiteSpace($rawInput)) {
    Write-Output "{}"
    exit 0
}

$rawInput = $rawInput.Trim().Trim([char]65279)

try {
    $payload = $rawInput | ConvertFrom-Json
} catch {
    Write-Output "{}"
    exit 0
}

# Multi-turn icinde gereksiz tekrar calismayi engelle (Yalnizca kullanici komutunun ilk adiminda calis)
if ($payload.invocationNum -and [int]$payload.invocationNum -gt 1) {
    Write-Output "{}"
    exit 0
}

$userInput = if ($payload.lastUserInput) { $payload.lastUserInput.Trim() } else { "" }

# Oturum ve dizin bilgilerini cikar
$conversationId = $payload.conversationId
$artifactDir = $payload.artifactDirectoryPath

if ([string]::IsNullOrWhiteSpace($artifactDir) -and -not [string]::IsNullOrWhiteSpace($conversationId)) {
    $artifactDir = Join-Path $HOME ".gemini\antigravity\brain\$conversationId"
}

# Vigiles Izolasyon Filtresi:
# /think, /thinkdeep & /planner salt-okunur modlarinda Vigiles kesinlikle tetiklenmez.
$isThinkMode = ($userInput -match '^\s*/(thinkdeep|think|mind|sor|planner)(\s|$)')
$isProCommand = (-not $isThinkMode) -and (
    $userInput -match '^\s*/(pro|vigiles)(\s|$)' -or
    $userInput -match '\b(pro mode|vigiles mode|vigiles engine|veteran mode|power mode|architect mode)\b'
)
$isLiteCommand = (-not $isThinkMode) -and (
    $userInput -match '^\s*/(vigiles-light|v-light|lite)(\s|$)' -or
    $userInput -match '\bvigiles light\b'
)
$isVigiles = $isProCommand -or $isLiteCommand

if (-not $isVigiles) {
    Write-Output "{}"
    exit 0
}

$defaultConfigDir = Join-Path $HOME ".gemini\config"
$configDir = if (-not [string]::IsNullOrWhiteSpace($env:VIGILES_CONFIG_DIR)) { $env:VIGILES_CONFIG_DIR } else { $defaultConfigDir }
$scriptsDir = if (Test-Path (Join-Path $configDir "scripts")) { Join-Path $configDir "scripts" } else { Join-Path $defaultConfigDir "scripts" }
$missionsStateDir = Join-Path $configDir "state\missions"

$wsPrimaryPath = if ($payload.workspacePaths -and $payload.workspacePaths.Count -gt 0) { [string]$payload.workspacePaths[0] } elseif ($payload.cwd) { [string]$payload.cwd } else { "" }
$wsName = if (-not [string]::IsNullOrWhiteSpace($wsPrimaryPath)) { Split-Path $wsPrimaryPath -Leaf } else { "Antigravity Workspace" }
$cleanInput = ($userInput -replace '[\r\n]+', ' ').Trim()

function Write-IsolatedMissionRecord([string]$missionsDir, [string]$cid, [hashtable]$record) {
    if ([string]::IsNullOrWhiteSpace($missionsDir)) { return }
    try {
        if (-not (Test-Path -LiteralPath $missionsDir)) {
            New-Item -ItemType Directory -Path $missionsDir -Force | Out-Null
        }
        $rawKey = if (-not [string]::IsNullOrWhiteSpace($cid)) { $cid } else { [string]$record.artifactDirectoryPath }
        $safeKey = if (-not [string]::IsNullOrWhiteSpace($rawKey)) { ($rawKey -replace '[^a-zA-Z0-9\-_]', '_') } else { "session_" + [guid]::NewGuid().ToString("N").Substring(0, 8) }
        if ($safeKey.Length -gt 80) { $safeKey = $safeKey.Substring(0, 80) }
        $targetFile = Join-Path $missionsDir "$safeKey.json"
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($targetFile, ($record | ConvertTo-Json -Depth 5), $utf8NoBom)
    } catch {}
}

function Get-FallbackChatTitle([string]$text, [string]$cid) {
    $fallbackClean = ($text -replace '^\s*/[a-zA-Z0-9\-_]+\s*', '').Trim()
    if (-not [string]::IsNullOrWhiteSpace($fallbackClean)) {
        if ($fallbackClean.Length -gt 60) {
            return $fallbackClean.Substring(0, 57) + "..."
        }
        return $fallbackClean
    }
    if ($text -match '^\s*/([a-zA-Z0-9\-_]+)\s*$') {
        return "Komut: /$($matches[1])"
    }
    if (-not [string]::IsNullOrWhiteSpace($text)) {
        return $text
    }
    $shortId = if ($cid -and $cid.Length -ge 8) { $cid.Substring(0, 8) } elseif ($cid) { $cid } else { "oturum" }
    return "Sohbet ($shortId)"
}

# Oturum icin .vigiles_active isaretcisini yerlestir (/pro ve /lite icin)
$modeName = if ($isProCommand) { "PRO" } else { "LITE" }
if (-not [string]::IsNullOrWhiteSpace($artifactDir)) {
    if (-not (Test-Path $artifactDir)) {
        try { New-Item -ItemType Directory -Path $artifactDir -Force | Out-Null } catch {}
    }
    $vigilesMarker = Join-Path $artifactDir ".vigiles_active"
    try {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($vigilesMarker, $modeName, $utf8NoBom)
    } catch {}
}

$sessionTitle = Get-FallbackChatTitle -text $cleanInput -cid $conversationId
$isolatedMission = @{
    conversationId        = $conversationId
    chatTitle             = $sessionTitle
    workspaceName         = $wsName
    artifactDirectoryPath = $artifactDir
    workspacePaths        = $payload.workspacePaths
    lastCommand           = $userInput
    mode                  = $modeName
    status                = "ACTIVE"
    updatedAt             = (Get-Date).ToString("o")
}

$proInjectMessage = ""
if ($isProCommand -and -not [string]::IsNullOrWhiteSpace($wsPrimaryPath) -and (Test-Path -LiteralPath $wsPrimaryPath)) {
    $sessMgr = Join-Path $scriptsDir "vigiles_session_manager.ps1"
    if (-not (Test-Path $sessMgr)) {
        $sessMgr = Join-Path $PSScriptRoot "vigiles_session_manager.ps1"
    }
    if (Test-Path $sessMgr) {
        try {
            $forceWtArg = if ($userInput -match '(--isolated|--worktree)\b') { @("-ForceWorktree") } else { @() }
            $mgrArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $sessMgr, "-Action", "Start", "-ConversationId", $conversationId, "-ArtifactDir", $artifactDir, "-WorkspacePath", $wsPrimaryPath, "-Json") + $forceWtArg
            $mgrOut = (& powershell.exe @mgrArgs 2>$null | Out-String).Trim()
            if (-not [string]::IsNullOrWhiteSpace($mgrOut)) {
                $sessInfo = $mgrOut | ConvertFrom-Json
                if ($sessInfo -and $sessInfo.isGitRepo) {
                    $isolatedMission["sessionMode"] = $sessInfo.mode
                    $isolatedMission["effectiveWorkDir"] = $sessInfo.effectiveWorkDir
                    $isolatedMission["worktreePath"] = $sessInfo.worktreePath
                    $isolatedMission["branchName"] = $sessInfo.branchName
                    $durumPath = if (-not [string]::IsNullOrWhiteSpace($artifactDir)) { (Join-Path $artifactDir "DURUM.md").Replace('\', '/') } else { "<artifactDirectoryPath>/DURUM.md" }

                    if ($sessInfo.mode -eq "WORKTREE" -and -not [string]::IsNullOrWhiteSpace($sessInfo.worktreePath)) {
                        $wtForward = $sessInfo.worktreePath.Replace('\', '/')
                        $repoForward = $sessInfo.repoRoot.Replace('\', '/')
                        $proInjectMessage = "[VIGILES PARALEL SANTIYE IZOLASYONU - WORKTREE AKTIF]: Bu depoda eszamanli baska bir /pro oturumu aktif oldugu icin cakismasiz izole Git worktree santiyesi acildi (shortId: $($sessInfo.shortId), branch: $($sessInfo.branchName)). ZORUNLU CALISMA KURALLARI: (1) Tum dosya okuma, write_file, edit_file, run_command ve invoke_subagent hedeflerini YALNIZCA su izole klasor uzerinden calistirin: $wtForward . Ana klasore ($repoForward) kesinlikle yazmayin (Path Guard tarafindan reddedilir). (2) DURUM.md dosyanizi proje kokune degil YALNIZCA su artifact yoluna yazin: $durumPath . (3) Is bitip Bagimsiz Yargic onayladiginda ana klasore yazmadan veya install.ps1 / git push calistirmadan kullaniciya /merge ile ana klasore birlestirebilecegini bildirin."
                    } elseif ($sessInfo.mode -eq "MAIN_TREE" -and $sessInfo.preExistingDirty -and $sessInfo.preExistingDirty.Count -gt 0) {
                        $repoForward = $sessInfo.repoRoot.Replace('\', '/')
                        $proInjectMessage = "[VIGILES SANTIYE BILGISI - MAIN_TREE]: Ana klasorde ($repoForward) calisiyorsunuz. DURUM.md dosyanizi proje kokune degil YALNIZCA su artifact yoluna yazin: $durumPath . Bilgilendirme: Klasorde onceki gorevlerden kalan $($sessInfo.preExistingDirty.Count) adet commitlenmemis dosya mevcut; bunlar aktif paralel cakisma degildir, durup beklemeyin, onlara dokunmadan kendi gorevinize odaklanin."
                    }
                }
            }
        } catch {}
    }
}

Write-IsolatedMissionRecord -missionsDir $missionsStateDir -cid $conversationId -record $isolatedMission

if (-not [string]::IsNullOrWhiteSpace($proInjectMessage)) {
    $proResp = @{
        injectSteps = @(
            @{
                systemMessage = @{
                    systemMessage = $proInjectMessage
                }
            }
        )
    }
    Write-Output ($proResp | ConvertTo-Json -Depth 5 -Compress)
    exit 0
}

Write-Output "{}"
exit 0
