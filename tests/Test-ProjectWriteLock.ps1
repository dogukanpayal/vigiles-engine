# Test-ProjectWriteLock.ps1
# Vigiles Engine - TDD & Chaos Test Suite for Project-Scoped Single-Writer Lock, Queue & Universal Zero Auto-Git

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8
$ErrorActionPreference    = "Continue"

$repoRoot     = Split-Path -Parent $PSScriptRoot
$lockScript   = Join-Path $repoRoot "core\scripts\project_write_lock.ps1"
$watchdogPath = Join-Path $repoRoot "core\scripts\command_watchdog.ps1"
$hooksPath    = Join-Path $repoRoot "core\hooks.json"
$installPath  = Join-Path $repoRoot "install.ps1"
$kurallarPath = Join-Path $repoRoot "KURALLAR.md"
$kurallarTpl  = Join-Path $repoRoot "core\templates\KURALLAR.template.md"

$global:passedCount = 0
$global:failedCount = 0

function Assert-Test([string]$name, [bool]$cond, [string]$detail = "") {
    if ($cond) {
        Write-Host "  [GECTI] $name" -ForegroundColor Green
        if ($detail) { Write-Host "     -> $detail" -ForegroundColor DarkGray }
        $global:passedCount++
    } else {
        Write-Host "  [BASARISIZ] $name" -ForegroundColor Red
        if ($detail) { Write-Host "     -> HATA: $detail" -ForegroundColor Yellow }
        $global:failedCount++
    }
}

function Test-HasUtf8Bom([string]$filePath) {
    if (-not (Test-Path -LiteralPath $filePath)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($filePath)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

function Read-Utf8Text([string]$path) {
    return [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).TrimStart([char]65279)
}

function Write-Utf8NoBom([string]$path, [string]$text) {
    $parent = Split-Path -Parent $path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-ProjectHashShort([string]$projRoot) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $norm = [System.IO.Path]::GetFullPath($projRoot.Trim().Replace('/', '\')).TrimEnd('\').ToLowerInvariant()
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($norm)
        $h = $sha.ComputeHash($bytes)
        return ([BitConverter]::ToString($h) -replace '-', '').ToLowerInvariant().Substring(0, 16)
    } finally {
        $sha.Dispose()
    }
}

function Invoke-LockHook {
    param(
        [hashtable]$Payload,
        [hashtable]$EnvOverrides = @{}
    )
    $json = $Payload | ConvertTo-Json -Depth 8 -Compress

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$lockScript`""
    $psi.WorkingDirectory = $repoRoot
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    foreach ($k in $EnvOverrides.Keys) {
        $psi.EnvironmentVariables[$k] = [string]$EnvOverrides[$k]
    }

    $p = [System.Diagnostics.Process]::Start($psi)
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $inBytes = $utf8NoBom.GetBytes($json)
    $p.StandardInput.BaseStream.Write($inBytes, 0, $inBytes.Length)
    $p.StandardInput.BaseStream.Flush()
    $p.StandardInput.BaseStream.Close()

    $stdout = $p.StandardOutput.ReadToEnd()
    $stderr = $p.StandardError.ReadToEnd()
    $p.WaitForExit()

    $parsed = $null
    try {
        $clean = $stdout.Trim().Trim([char]65279)
        if (-not [string]::IsNullOrWhiteSpace($clean)) {
            $parsed = $clean | ConvertFrom-Json
        }
    } catch {}

    return @{
        ExitCode = $p.ExitCode
        StdOut   = $stdout.Trim()
        StdErr   = $stderr.Trim()
        Json     = $parsed
    }
}

function Invoke-LockCli {
    param(
        [string[]]$CliArgs,
        [hashtable]$EnvOverrides = @{}
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "powershell.exe"
    $escaped = @($CliArgs | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } })
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$lockScript`" " + ($escaped -join ' ')
    $psi.WorkingDirectory = $repoRoot
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    foreach ($k in $EnvOverrides.Keys) {
        $psi.EnvironmentVariables[$k] = [string]$EnvOverrides[$k]
    }

    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd()
    $stderr = $p.StandardError.ReadToEnd()
    $p.WaitForExit()

    $parsed = $null
    try {
        $clean = $stdout.Trim().Trim([char]65279)
        if (-not [string]::IsNullOrWhiteSpace($clean)) {
            $parsed = $clean | ConvertFrom-Json
        }
    } catch {}

    return @{
        ExitCode = $p.ExitCode
        StdOut   = $stdout.Trim()
        StdErr   = $stderr.Trim()
        Json     = $parsed
    }
}

$tempBase = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_lock_test_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $tempBase -Force | Out-Null

$cfgDir = Join-Path $tempBase "vig_cfg"
$projA  = Join-Path $tempBase "project_alpha"
$projB  = Join-Path $tempBase "project_beta"
$artA   = Join-Path $tempBase "art_a"
$artB   = Join-Path $tempBase "art_b"
$artC   = Join-Path $tempBase "art_c"
New-Item -ItemType Directory -Path $cfgDir, $projA, $projB, $artA, $artB, $artC -Force | Out-Null
& git -C $projA init 2>&1 | Out-Null
& git -C $projB init 2>&1 | Out-Null

$subMapPath = Join-Path $cfgDir "state\project_locks\subagent_map.json"
Write-Utf8NoBom $subMapPath (@{
    "chat-a-sub-1" = "chat-a-root"
    "chat-a-sub-2" = "chat-a-sub-1"
} | ConvertTo-Json -Depth 4)

$baseEnv = @{
    VIGILES_CONFIG_DIR       = $cfgDir
    VIGILES_SKIP_DB          = "1"
    VIGILES_SUBAGENT_MAP_PATH = $subMapPath
    VIGILES_LOCK_ESCALATE_SEC = "180"
    VIGILES_LOCK_USER_WAIT_SEC = "60"
    VIGILES_LOCK_STALE_SEC    = "900"
    VIGILES_QUEUE_STALE_SEC   = "90"
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD & CHAOS: PROJE YAZMA KILIDI VE SIFIR OTO-GIT" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

try {
    # ------------------------------------------------------------------
    # GRUP 1: BOM, hooks.json, Emekli Kalinti Imhasi & Anayasa
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 1: UTF-8 BOM, hooks.json & Legacy Temizligi]" -ForegroundColor Yellow

    Assert-Test "1.1 project_write_lock.ps1 ve Test-ProjectWriteLock.ps1 UTF-8 BOM (EF BB BF) olmali" `
        ((Test-HasUtf8Bom $lockScript) -and (Test-HasUtf8Bom $PSCommandPath)) `
        "LockBOM=$(Test-HasUtf8Bom $lockScript) | TestBOM=$(Test-HasUtf8Bom $PSCommandPath)"

    $hooksObj = Read-Utf8Text $hooksPath | ConvertFrom-Json
    $noLedgerHook = ($null -eq $hooksObj.PSObject.Properties["session-file-ledger"])
    $lockHook = $hooksObj."project-write-lock"
    $preOrder = @($hooksObj.PSObject.Properties.Name | Where-Object { $hooksObj.$_.PSObject.Properties["PreToolUse"] })
    $lockBeforeWatchdog = ($preOrder.IndexOf("project-write-lock") -ge 0) -and
                          ($preOrder.IndexOf("command-watchdog") -gt $preOrder.IndexOf("project-write-lock"))
    $hasStopAndPost = ($null -ne $lockHook.PostToolUse) -and ($null -ne $lockHook.Stop)
    Assert-Test "1.2 core/hooks.json session-file-ledger icermemeli, project-write-lock Pre/Post/Stop ve Watchdog oncesi olmali" `
        ($noLedgerHook -and $null -ne $lockHook -and $lockBeforeWatchdog -and $hasStopAndPost) `
        "NoLedger=$noLedgerHook | Order=$($preOrder -join ',')"

    $retiredRepoItems = @(
        "core\scripts\git_push_manager.ps1",
        "core\scripts\git_pr_manager.ps1",
        "core\scripts\vigiles_merge_manager.ps1",
        "core\scripts\vigiles_session_manager.ps1",
        "core\scripts\session_file_ledger.ps1",
        "core\scripts\chat_diff_viewer.ps1",
        "core\skills\pushprep",
        "core\skills\pushadd",
        "core\skills\pushremove",
        "core\skills\merge",
        "core\skills\chatdiff",
        "tests\Test-GitPushManager.ps1",
        "tests\Test-SessionPushIsolation.ps1",
        "tests\Test-ChatDiffViewer.ps1",
        "tests\Test-MultiSessionWorktree.ps1",
        "tests\Chaos-ParallelProSessions.ps1"
    )
    $leftovers = @($retiredRepoItems | Where-Object { Test-Path (Join-Path $repoRoot $_) })
    $pushSkillPath = Join-Path $repoRoot "core\skills\push\SKILL.md"
    $pushSkillRaw = if (Test-Path -LiteralPath $pushSkillPath) { Read-Utf8Text $pushSkillPath } else { "" }
    $pushSkillOk = (Test-Path -LiteralPath $pushSkillPath) -and
                   ($pushSkillRaw -match '(?s)\A---.*?name:\s*push[ \t]*\r?\n.*?---') -and
                   ($pushSkillRaw -match 'Conventional Commit') -and
                   ($pushSkillRaw -match 'git add -A') -and
                   ($pushSkillRaw -match '--force')
    Assert-Test "1.3 Kaldirilan 16 legacy oge repoda bulunmamali ve yeni sade core/skills/push/SKILL.md mevcut olmali" `
        ($leftovers.Count -eq 0 -and $pushSkillOk) `
        "Leftovers=$($leftovers -join ',') | PushSkillOk=$pushSkillOk"

    $kRaw = Read-Utf8Text $kurallarPath
    $ktRaw = Read-Utf8Text $kurallarTpl
    Assert-Test "1.4 KURALLAR.md ve KURALLAR.template.md senkron olup KURAL-025 Tek Yazici Kuyrugunu icermeli (022/026/027 yok)" `
        (((Get-FileHash $kurallarPath).Hash -eq (Get-FileHash $kurallarTpl).Hash) -and
         ($kRaw -match '\[KURAL-025\].*Tek Yazıcı Kuyruğu') -and
         ($kRaw -notmatch '\[KURAL-022\]|\[KURAL-026\]|\[KURAL-027\]')) `
        "HashSync=$((Get-FileHash $kurallarPath).Hash -eq (Get-FileHash $kurallarTpl).Hash)"

    # ------------------------------------------------------------------
    # GRUP 2: Tek Yazici Kilidi, Alt Ajan Paylasimi & FIFO Kuyrugu
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 2: Tek Yazici Kilidi, Alt Ajan Paylasimi & FIFO Kuyrugu]" -ForegroundColor Yellow

    $fileA1 = Join-Path $projA "app.ps1"
    $resA1 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-a-root"
        lastUserInput         = "Ana gorev A"
        artifactDirectoryPath = $artA
        workspacePaths        = @($projA)
        toolCall              = @{ name = "edit_file"; args = @{ Path = $fileA1 } }
    }
    $hashA = Get-ProjectHashShort $projA
    $lockFileA = Join-Path $cfgDir "state\project_locks\$hashA.json"
    $lockStateA = if (Test-Path $lockFileA) { Read-Utf8Text $lockFileA | ConvertFrom-Json } else { $null }

    Assert-Test "2.1 Ilk yazici (chat-a-root) proje kilidini almali (allow & ownerRootCid=chat-a-root)" `
        ($resA1.Json.decision -eq "allow" -and $null -ne $lockStateA -and $lockStateA.ownerRootCid -eq "chat-a-root") `
        "Decision=$($resA1.Json.decision) Owner=$($lockStateA.ownerRootCid)"

    # Alt ajan ayni ust kilidi paylasmali (zincirleme chat-a-sub-2 -> chat-a-sub-1 -> chat-a-root)
    $resSub = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-a-sub-2"
        artifactDirectoryPath = $artA
        workspacePaths        = @($projA)
        toolCall              = @{ name = "write_file"; args = @{ Path = (Join-Path $projA "worker.ps1") } }
    }
    Assert-Test "2.2 Alt ajan (chat-a-sub-2) ust sohbetin kilidini paylasmali (allow)" `
        ($resSub.Json.decision -eq "allow") `
        "Decision=$($resSub.Json.decision)"

    # Gercek SQLite conversation_summaries.db + ForceFreshDb onbellek tazeleme testi (agy-node.cmd varsa)
    $agyNode = Join-Path $env:APPDATA "Antigravity\bin\agy-node.cmd"
    if (Test-Path -LiteralPath $agyNode) {
        $dbTestDir = Join-Path $tempBase "sqlite_test"
        $dbCfgDir  = Join-Path $dbTestDir "cfg"
        $dbPath    = Join-Path $dbTestDir "conversation_summaries.db"
        $dbProj    = Join-Path $dbTestDir "repo"
        New-Item -ItemType Directory -Path $dbCfgDir, $dbProj -Force | Out-Null

        $dbFwd = $dbPath.Replace('\', '/')
        $seedJs = "const { DatabaseSync } = require('node:sqlite'); const db = new DatabaseSync('$dbFwd'); db.exec('CREATE TABLE IF NOT EXISTS conversation_summaries (conversation_id TEXT PRIMARY KEY, title TEXT, preview TEXT, parent_conversation_id TEXT)'); db.prepare('INSERT OR REPLACE INTO conversation_summaries VALUES (?, ?, ?, ?)').run('db-root-1', 'DB Ana Sohbet', '', '');"
        & $agyNode -e $seedJs 2>&1 | Out-Null

        $dbEnv = @{
            VIGILES_CONFIG_DIR        = $dbCfgDir
            VIGILES_DB_PATH           = $dbPath
            VIGILES_SUBAGENT_MAP_PATH = (Join-Path $dbTestDir "none.json")
        }
        $rDbOwner = Invoke-LockHook -EnvOverrides $dbEnv -Payload @{
            hookEventName = "PreToolUse"; conversationId = "db-root-1"; workspacePaths = @($dbProj)
            toolCall = @{ name = "write_file"; args = @{ Path = (Join-Path $dbProj "a.txt") } }
        }
        # Onbellek 15sn tazeyken veritabanina yepyeni alt ajan ekle -> ForceFreshDb yakalamali!
        $addSubJs = "const { DatabaseSync } = require('node:sqlite'); const db = new DatabaseSync('$dbFwd'); db.prepare('INSERT OR REPLACE INTO conversation_summaries VALUES (?, ?, ?, ?)').run('db-sub-fresh', 'Yeni Alt Ajan', '', 'db-root-1');"
        & $agyNode -e $addSubJs 2>&1 | Out-Null

        $rDbSub = Invoke-LockHook -EnvOverrides $dbEnv -Payload @{
            hookEventName = "PreToolUse"; conversationId = "db-sub-fresh"; workspacePaths = @($dbProj)
            toolCall = @{ name = "edit_file"; args = @{ Path = (Join-Path $dbProj "b.txt") } }
        }
        Assert-Test "2.2b SQLite cache iskasinda ForceFreshDb yeni alt ajani root sohbete baglamali" `
            ($rDbOwner.Json.decision -eq "allow" -and $rDbSub.Json.decision -eq "allow") `
            "Owner=$($rDbOwner.Json.decision) FreshSub=$($rDbSub.Json.decision)"
    }

    # Chat B ve Chat C FIFO kuyruguna girmeli + schedule/read_file yonergesi almali
    $resB1 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-b-root"
        lastUserInput         = "Gorev B"
        artifactDirectoryPath = $artB
        workspacePaths        = @($projA)
        toolCall              = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    $resC1 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-c-root"
        lastUserInput         = "Gorev C"
        artifactDirectoryPath = $artC
        workspacePaths        = @($projA)
        toolCall              = @{ name = "apply_patch"; args = @{ Patch = "*** Update File: $fileA1" } }
    }

    Assert-Test "2.3 Ikinci yazici (chat-b-root) deny + schedule (30s) + read_file uyarisi almali (sira 1)" `
        ($resB1.Json.decision -eq "deny" -and
         ($resB1.Json.reason -match 'schedule') -and
         ($resB1.Json.reason -match 'DurationSeconds:\s*30') -and
         ($resB1.Json.reason -match '\bread_file\b') -and
         ($resB1.Json.reason -match '-Action Status') -and
         ($resB1.Json.reason -match '1/1')) `
        "Reason=$($resB1.Json.reason)"

    Assert-Test "2.4 Ucuncu yazici (chat-c-root) apply_patch ile sira 2/2 kuyruguna girmeli" `
        ($resC1.Json.decision -eq "deny" -and ($resC1.Json.reason -match '2/2')) `
        "Reason=$($resC1.Json.reason)"

    # ------------------------------------------------------------------
    # GRUP 3: Capraz Proje, Salt-Okunur & Artifact Muafiyeti
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 3: Capraz Proje, Salt-Okunur & Artifact Muafiyeti]" -ForegroundColor Yellow

    $resCrossProj = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-b-root"
        artifactDirectoryPath = $artB
        workspacePaths        = @($projB)
        toolCall              = @{ name = "write_file"; args = @{ Path = (Join-Path $projB "beta.ts") } }
    }
    $resReadTool = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-b-root"
        artifactDirectoryPath = $artB
        workspacePaths        = @($projA)
        toolCall              = @{ name = "read_file"; args = @{ Path = $fileA1 } }
    }
    $resReadCmd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-b-root"
        artifactDirectoryPath = $artB
        workspacePaths        = @($projA)
        toolCall              = @{ name = "run_command"; args = @{ CommandLine = "git status --short" } }
    }
    $resArtifactWrite = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName         = "PreToolUse"
        conversationId        = "chat-b-root"
        artifactDirectoryPath = $artB
        workspacePaths        = @($projA)
        toolCall              = @{ name = "write_file"; args = @{ Path = (Join-Path $artB "DURUM.md") } }
    }

    Assert-Test "3.1 Farkli proje yazimi, read_file, AST salt-okunur komut ve artifact yazimi kilitli projede bile allow almali" `
        ($resCrossProj.Json.decision -eq "allow" -and
         $resReadTool.Json.decision -eq "allow" -and
         $resReadCmd.Json.decision -eq "allow" -and
         $resArtifactWrite.Json.decision -eq "allow") `
        "Cross=$($resCrossProj.Json.decision) ReadTool=$($resReadTool.Json.decision) ReadCmd=$($resReadCmd.Json.decision) Art=$($resArtifactWrite.Json.decision)"

    # ------------------------------------------------------------------
    # GRUP 4: ask_question 1dk / Normal 3dk Eskalasyonu & CLI Aksiyonlari
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 4: ask_question Takibi, 1dk/3dk Eskalasyonu & CLI Aksiyonlari]" -ForegroundColor Yellow

    $resAskPre = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName  = "PreToolUse"
        conversationId = "chat-a-root"
        workspacePaths = @($projA)
        toolCall       = @{ name = "ask_question"; args = @{ questions = @() } }
    }
    $lockAfterAskPre = Read-Utf8Text $lockFileA | ConvertFrom-Json
    Assert-Test "4.1 ask_question PreToolUse mevcut kilit sahibini waitingForUser=true olarak isaretlemeli" `
        ($resAskPre.Json.decision -eq "allow" -and $lockAfterAskPre.waitingForUser -eq $true) `
        "Waiting=$($lockAfterAskPre.waitingForUser)"

    # UserWait esigi 1 sn oldugunda 1.2s sonra ask_question eskalasyonu tetiklenmeli
    Start-Sleep -Milliseconds 1200
    $escUserWaitEnv = @{}
    foreach ($k in $baseEnv.Keys) { $escUserWaitEnv[$k] = $baseEnv[$k] }
    $escUserWaitEnv["VIGILES_LOCK_USER_WAIT_SEC"] = "1"
    $escUserWaitEnv["VIGILES_CONVERSATION_ID"] = "chat-b-root"

    $statusEscUser = Invoke-LockCli -CliArgs @("-Action", "Status", "-WorkspacePath", $projA, "-Json") -EnvOverrides $escUserWaitEnv
    Assert-Test "4.2 Sahip ask_question beklerken 1dk (simule 1s) esiginde ask_question zorunlu 3 secenekli eskalasyon vermeli" `
        ($statusEscUser.ExitCode -eq 0 -and
         $statusEscUser.Json.shouldEscalate -eq $true -and
         $statusEscUser.Json.waitingForUser -eq $true -and
         ($statusEscUser.Json.message -match '\[ESKALASYON - ASK_QUESTION ZORUNLU\]') -and
         ($statusEscUser.Json.message -match '-Action ResetWait') -and
         ($statusEscUser.Json.message -match '-Action Takeover') -and
         ($statusEscUser.Json.message -match '-Action LeaveQueue')) `
        "Esc=$($statusEscUser.Json.shouldEscalate) Wait=$($statusEscUser.Json.waitingForUser)"

    # ask_question PostToolUse yaniti -> waitingForUser temizlenmeli
    $resAskPost = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName  = "PostToolUse"
        conversationId = "chat-a-root"
        workspacePaths = @($projA)
        toolCall       = @{ name = "ask_question"; args = @{ questions = @() } }
    }
    $lockAfterAskPost = Read-Utf8Text $lockFileA | ConvertFrom-Json
    Assert-Test "4.3 ask_question PostToolUse waitingForUser bayragini temizlemeli" `
        ($lockAfterAskPost.waitingForUser -eq $false) `
        "Waiting=$($lockAfterAskPost.waitingForUser)"

    # ResetWait -> escalatedAt temizlenmeli ve normal beklemede shouldEscalate false donmeli
    $resReset = Invoke-LockCli -CliArgs @("-Action", "ResetWait", "-WorkspacePath", $projA, "-Json") -EnvOverrides $escUserWaitEnv
    $statusAfterReset = Invoke-LockCli -CliArgs @("-Action", "Status", "-WorkspacePath", $projA, "-Json") -EnvOverrides $escUserWaitEnv
    Assert-Test "4.4 -Action ResetWait eskalasyon sayacini sifirlamali" `
        ($resReset.ExitCode -eq 0 -and $statusAfterReset.Json.shouldEscalate -eq $false) `
        "ShouldEscAfterReset=$($statusAfterReset.Json.shouldEscalate)"

    # Normal 3dk esigi (VIGILES_LOCK_ESCALATE_SEC=1) waitingForUser=false olsa da tetiklenmeli
    Start-Sleep -Milliseconds 1200
    $escNormalEnv = @{}
    foreach ($k in $baseEnv.Keys) { $escNormalEnv[$k] = $baseEnv[$k] }
    $escNormalEnv["VIGILES_LOCK_ESCALATE_SEC"] = "1"
    $resEscNormal = Invoke-LockHook -EnvOverrides $escNormalEnv -Payload @{
        hookEventName  = "PreToolUse"
        conversationId = "chat-b-root"
        workspacePaths = @($projA)
        toolCall       = @{ name = "edit_file"; args = @{ Path = $fileA1 } }
    }
    Assert-Test "4.5 Normal 3dk esiginde (simule 1s) ask_question beklemeden de eskalasyon mesaji donmeli" `
        ($resEscNormal.Json.decision -eq "deny" -and ($resEscNormal.Json.reason -match '\[ESKALASYON - ASK_QUESTION ZORUNLU\]') -and ($resEscNormal.Json.reason -match '\bask_question\b') -and ($resEscNormal.Json.reason -match '\bread_file\b')) `
        "Reason=$($resEscNormal.Json.reason)"

    # Takeover -> chat-b-root kilidi almali ve chat-a-root engellenmeli
    $resTakeover = Invoke-LockCli -CliArgs @("-Action", "Takeover", "-WorkspacePath", $projA, "-Json") -EnvOverrides $escUserWaitEnv
    $resADeniedAfterTakeover = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName  = "PreToolUse"
        conversationId = "chat-a-root"
        workspacePaths = @($projA)
        toolCall       = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    Assert-Test "4.6 -Action Takeover kilidi devralmali ve onceki sahibi engellemeli" `
        ($resTakeover.ExitCode -eq 0 -and $resTakeover.Json.OwnerCid -eq "chat-b-root" -and $resADeniedAfterTakeover.Json.decision -eq "deny") `
        "NewOwner=$($resTakeover.Json.OwnerCid) PrevOwnerDeny=$($resADeniedAfterTakeover.Json.decision)"

    # LeaveQueue -> chat-a-root ve chat-c-root kuyruktan cikabilmeli
    $envLeaveA = @{}
    foreach ($k in $baseEnv.Keys) { $envLeaveA[$k] = $baseEnv[$k] }
    $envLeaveA["VIGILES_CONVERSATION_ID"] = "chat-a-root"
    $resLeaveA = Invoke-LockCli -CliArgs @("-Action", "LeaveQueue", "-WorkspacePath", $projA, "-Json") -EnvOverrides $envLeaveA
    $lockAfterLeave = Read-Utf8Text $lockFileA | ConvertFrom-Json
    $queueCids = @($lockAfterLeave.queue | ForEach-Object { $_.rootCid })
    Assert-Test "4.7 -Action LeaveQueue kuyruktaki kaydi silmeli" `
        ($resLeaveA.ExitCode -eq 0 -and $resLeaveA.Json.Removed -eq $true -and ($queueCids -notcontains "chat-a-root")) `
        "QueueLeft=$($queueCids -join ',')"

    # Kilit sahibinin bosalmasinda FIFO onceligi (sira chat-c-root'a aitken baska yeni chat-d-root araya girememeli!)
    $null = Invoke-LockCli -CliArgs @("-Action", "Release", "-WorkspacePath", $projA, "-Json") -EnvOverrides $escUserWaitEnv
    $resJumpQueue = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName  = "PreToolUse"
        conversationId = "chat-d-jumper"
        workspacePaths = @($projA)
        toolCall       = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    $envStatusC = @{}
    foreach ($k in $baseEnv.Keys) { $envStatusC[$k] = $baseEnv[$k] }
    $envStatusC["VIGILES_CONVERSATION_ID"] = "chat-c-root"
    $statusCReady = Invoke-LockCli -CliArgs @("-Action", "Status", "-WorkspacePath", $projA, "-Json") -EnvOverrides $envStatusC
    Assert-Test "4.8 Kilit bosken kuyruk basindaki chat-c-root FIFO onceligini korumali, chat-d-jumper araya girememeli" `
        ($resJumpQueue.Json.decision -eq "deny" -and $statusCReady.Json.canProceed -eq $true -and $statusCReady.Json.shouldRereadFiles -eq $true) `
        "JumpDeny=$($resJumpQueue.Json.decision) CCanProceed=$($statusCReady.Json.canProceed)"

    # ------------------------------------------------------------------
    # GRUP 5: Stop Semantigi (fullyIdle, Alt Ajan, USER_CANCELED) & Stale Recovery
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 5: Stop Semantigi & Stale Lock/Queue Kurtarmasi]" -ForegroundColor Yellow

    # chat-c-root yazma kilidini devralsin
    $resCClaim = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-c-root"; workspacePaths = @($projA)
        toolCall = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    # Alt ajan Stop kilidi dusurmemeli
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "Stop"; conversationId = "chat-a-sub-1"; workspacePaths = @($projA); fullyIdle = $true
    }
    $subC = Join-Path $cfgDir "state\project_locks\subagent_map.json"
    Write-Utf8NoBom $subC (@{
        "chat-a-sub-1" = "chat-a-root"
        "chat-a-sub-2" = "chat-a-sub-1"
        "chat-c-sub"   = "chat-c-root"
    } | ConvertTo-Json)
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "Stop"; conversationId = "chat-c-sub"; workspacePaths = @($projA); fullyIdle = $true
    }
    $lockAfterSubStop = Read-Utf8Text $lockFileA | ConvertFrom-Json

    # fullyIdle=false iken root Stop kilidi dusurmemeli
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "Stop"; conversationId = "chat-c-root"; workspacePaths = @($projA); fullyIdle = $false
    }
    $lockAfterNotIdle = Read-Utf8Text $lockFileA | ConvertFrom-Json

    # fullyIdle=true iken root Stop kilidi dusurmeli, ancak siradaki chat-d-jumper kuyrugu korunmali
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "Stop"; conversationId = "chat-c-root"; workspacePaths = @($projA); fullyIdle = $true
    }
    $lockAfterIdle = Read-Utf8Text $lockFileA | ConvertFrom-Json
    $qAfterOwnerStop = @($lockAfterIdle.queue | ForEach-Object { $_.rootCid })

    # Siradaki chat-d-jumper USER_CANCELED ile kuyruktan silinmeli
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "Stop"; conversationId = "chat-d-jumper"; workspacePaths = @($projA)
        fullyIdle = $false; terminationReason = "USER_CANCELED"
    }
    $lockAfterCancel = Read-Utf8Text $lockFileA | ConvertFrom-Json

    Assert-Test "5.1 Alt ajan Stop & fullyIdle=false kilidi korumali; fullyIdle=true kilidi acip sirayi korumali; USER_CANCELED silmeli" `
        ($resCClaim.Json.decision -eq "allow" -and
         $lockAfterSubStop.ownerRootCid -eq "chat-c-root" -and
         $lockAfterNotIdle.ownerRootCid -eq "chat-c-root" -and
         [string]::IsNullOrWhiteSpace([string]$lockAfterIdle.ownerRootCid) -and
         ($qAfterOwnerStop -contains "chat-d-jumper") -and
         (@($lockAfterCancel.queue).Count -eq 0)) `
        "SubOwner=$($lockAfterSubStop.ownerRootCid) NotIdle=$($lockAfterNotIdle.ownerRootCid) Idle=$($lockAfterIdle.ownerRootCid) QCancel=$(@($lockAfterCancel.queue).Count)"

    # Stale lock (15dk simule 1s) & Stale queue (90s simule 1s) temizligi
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-stale-owner"; workspacePaths = @($projA)
        toolCall = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    $null = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-stale-waiter"; workspacePaths = @($projA)
        toolCall = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    Start-Sleep -Milliseconds 1200
    $staleEnv = @{}
    foreach ($k in $baseEnv.Keys) { $staleEnv[$k] = $baseEnv[$k] }
    $staleEnv["VIGILES_LOCK_STALE_SEC"] = "1"
    $staleEnv["VIGILES_QUEUE_STALE_SEC"] = "1"
    $resFreshClaim = Invoke-LockHook -EnvOverrides $staleEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-fresh-new"; workspacePaths = @($projA)
        toolCall = @{ name = "write_file"; args = @{ Path = $fileA1 } }
    }
    $lockAfterStale = Read-Utf8Text $lockFileA | ConvertFrom-Json
    Assert-Test "5.2 Suresi dolan sahip kilidi (15dk/1s) ve kuyruk kaydi (90s/1s) otomatik temizlenmeli" `
        ($resFreshClaim.Json.decision -eq "allow" -and $lockAfterStale.ownerRootCid -eq "chat-fresh-new" -and @($lockAfterStale.queue).Count -eq 0) `
        "Owner=$($lockAfterStale.ownerRootCid) QCount=$(@($lockAfterStale.queue).Count)"

    # ------------------------------------------------------------------
    # GRUP 6: Evrensel Sifir Oto-Git, Tek Turluk /push Kapisi & Guvenlik Suzgeci
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 6: Evrensel Sifir Otomatik Git, /push Kapisi & Guvenlik Suzgeci]" -ForegroundColor Yellow

    $plainArt = Join-Path $tempBase "plain_no_vigiles_art"
    New-Item -ItemType Directory -Path $plainArt -Force | Out-Null

    $denyAdd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "degisiklikleri ekle"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add ." } }
    }
    $denyCommit = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "/pro yeni ozellik"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git -C `"$projA`" commit -m `"auto`"" } }
    }
    $denyPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "/lite ufak fix"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push origin main" } }
    }
    $denyNonStartPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "lutfen /push yap"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    $denyPushPrep = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "/pushprep"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    $denyThinkPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "/think /push"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    $denySubshellPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "normal sohbet"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -NoProfile -Command git push origin main" } }
    }
    $encBypass = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes("git push --force origin main"))
    $bypassCmds = @(
        'powershell -NoProfile "git push origin main"',
        'powershell git add -A',
        'powershell -NoProfile -Com "git push --force origin main"',
        "powershell -NoProfile -En $encBypass",
        'powershell /c "git push origin main"',
        'powershell -Command:"git push --force"',
        'cmd /c "  git push origin main"',
        'cmd /c "(git push origin main)"',
        'cmd /c "call git push origin main"',
        'cmd /c"git push origin main"',
        '"git push origin main" | iex',
        'iex -Command "git push origin main"',
        'Start-Process git -ArgumentList "push","--force"'
    )
    $bypassLeaks = @()
    foreach ($bc in $bypassCmds) {
        $br = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
            hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "normal sohbet"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
            toolCall = @{ name = "run_command"; args = @{ CommandLine = $bc } }
        }
        if ($br.Json.decision -ne "deny") { $bypassLeaks += $bc }
    }
    $allowSelectStrNoFalsePos = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "plain-chat-99"; lastUserInput = "arama yap"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "Select-String -Path .\README.md -Pattern 'KURAL-007|git add'" } }
    }
    $allowPureTest = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-fresh-new"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -NoProfile -File .\tests\Test-VisualReportSystem.ps1" } }
    }
    $cliOverwrite = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "chat-a-sub-1"; artifactDirectoryPath = $plainArt; workspacePaths = @($projA)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -NoProfile -File `"$lockScript`" -Action Takeover -ConversationId spoofed-id" } }
    }
    $ovCmd = if ($cliOverwrite.Json.overwrite) { [string]$cliOverwrite.Json.overwrite.CommandLine } else { "" }

    Assert-Test "6.1 /push disi tum turlarda (/think /push ve 13 subshell/wrapper bypass dahil) deny; Select-String yanlis pozitif yok; saf test ve CLI allow" `
        ($denyAdd.Json.decision -eq "deny" -and
         $denyCommit.Json.decision -eq "deny" -and
         $denyPush.Json.decision -eq "deny" -and
         $denyNonStartPush.Json.decision -eq "deny" -and
         $denyPushPrep.Json.decision -eq "deny" -and
         $denyThinkPush.Json.decision -eq "deny" -and
         $denySubshellPush.Json.decision -eq "deny" -and
         $bypassLeaks.Count -eq 0 -and
         ($denyAdd.Json.reason -match 'SIFIR OTOMATIK GIT ENGELI') -and
         $allowSelectStrNoFalsePos.Json.decision -eq "allow" -and
         $allowPureTest.Json.decision -eq "allow" -and
         $cliOverwrite.Json.decision -eq "allow" -and
         ($ovCmd -match "VIGILES_CONVERSATION_ID='chat-a-root'") -and
         ($ovCmd -notmatch 'spoofed-id')) `
        "Add=$($denyAdd.Json.decision) ThinkPush=$($denyThinkPush.Json.decision) BypassLeaks=$($bypassLeaks -join ' | ') SelStr=$($allowSelectStrNoFalsePos.Json.decision)"

    # Gercek izole Git deposu (+ bare origin) uzerinde /push mutlu yol + zincirleme + evrensel guvenlik testleri
    $pushBare = Join-Path $tempBase "push_bare.git"
    $pushRepo = Join-Path $tempBase "push_work"
    New-Item -ItemType Directory -Path $pushBare, $pushRepo -Force | Out-Null
    & git init --bare $pushBare 2>&1 | Out-Null
    & git -C $pushRepo init -b main 2>&1 | Out-Null
    & git -C $pushRepo config user.email "push@vigiles.local" 2>&1 | Out-Null
    & git -C $pushRepo config user.name "Vigiles Push Tester" 2>&1 | Out-Null
    & git -C $pushRepo remote add origin $pushBare 2>&1 | Out-Null
    Write-Utf8NoBom (Join-Path $pushRepo "README.md") "# Sample Repo`n"
    & git -C $pushRepo add README.md 2>&1 | Out-Null
    & git -C $pushRepo commit -m "chore: initial commit" 2>&1 | Out-Null
    & git -C $pushRepo push -u origin main 2>&1 | Out-Null

    # Temiz yeni dosya + .env.example -> /push turunda ayri adimlar allow, zincirleme deny
    Write-Utf8NoBom (Join-Path $pushRepo "app.js") "console.log('clean');`n"
    Write-Utf8NoBom (Join-Path $pushRepo ".env.example") "API_URL=https://example.com`n"

    $allowPushAdd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    & git -C $pushRepo add -A 2>&1 | Out-Null
    $allowPushCommit = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git commit -m 'feat: add app and env example'" } }
    }
    & git -C $pushRepo commit -m "feat: add app and env example" 2>&1 | Out-Null
    $allowPushRemote = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "  /push  clean release"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push" } }
    }
    & git -C $pushRepo push 2>&1 | Out-Null

    $denyChained1 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A; git commit -m 'feat: chained'" } }
    }
    $denyChained2 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git commit -m 'feat: chained'; git push" } }
    }

    Assert-Test "6.2 Aktif /push turunda (.env.example dahil) ayri add/commit/push allow; zincirlenmis git adimlari deny almali" `
        ($allowPushAdd.Json.decision -eq "allow" -and
         $allowPushCommit.Json.decision -eq "allow" -and
         $allowPushRemote.Json.decision -eq "allow" -and
         $denyChained1.Json.decision -eq "deny" -and
         $denyChained2.Json.decision -eq "deny") `
        "Add=$($allowPushAdd.Json.decision) Commit=$($allowPushCommit.Json.decision) Push=$($allowPushRemote.Json.decision) Chain1=$($denyChained1.Json.decision) Chain2=$($denyChained2.Json.decision)"

    # 6.3 Evrensel guvenlik suzgeci (.vigiles_active OLMADAN aktif /push turunda)
    $denyForce1 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push --force origin main" } }
    }
    $denyForce2 = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push -f origin main" } }
    }
    $denyForceLease = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push --force-with-lease origin main" } }
    }
    $denyForceRef = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push origin +main" } }
    }
    $denyForceAdd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -f ." } }
    }

    # Unignored .env dosyasi varken git add -A -> deny
    $leakEnvFile = Join-Path $pushRepo ".env.local"
    Write-Utf8NoBom $leakEnvFile "DB_PASS=secret123`n"
    $denyEnvBulkAdd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    Remove-Item -LiteralPath $leakEnvFile -Force

    # Unignored .vigiles-raporlar/rapor.vigiles-rapor.html varken git add -A -> deny
    $leakRaporDir = Join-Path $pushRepo ".vigiles-raporlar"
    $leakRaporFile = Join-Path $leakRaporDir "rapor-1.vigiles-rapor.html"
    Write-Utf8NoBom $leakRaporFile "<html>report</html>"
    $denyRaporBulkAdd = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    Remove-Item -LiteralPath $leakRaporDir -Recurse -Force

    # Sahnelenmis dosyada sentetik API anahtari varken git commit -> deny (ZERO-LEAK)
    $synApiKey = ("sk-proj-" + ("a1b2c3d4e5" * 3))
    $secretSrcFile = Join-Path $pushRepo "config.js"
    Write-Utf8NoBom $secretSrcFile "export const k = '$synApiKey';`n"
    & git -C $pushRepo add config.js 2>&1 | Out-Null
    $denySecretCommit = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git commit -m 'feat: add config'" } }
    }
    # Commit zaten yerelde yapilmis olsa bile git push sirasinda outgoing commit taramasi -> deny
    & git -C $pushRepo commit -m "feat: synthetic leak commit" 2>&1 | Out-Null
    $denySecretPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push" } }
    }
    & git -C $pushRepo reset --hard HEAD~1 2>&1 | Out-Null

    Assert-Test "6.3 Aktif /push turunda (.vigiles_active olmadan) --force/-f/+ref, add -f, .env, .vigiles-raporlar, gizli anahtar commit ve push deny almali" `
        ($denyForce1.Json.decision -eq "deny" -and
         $denyForce2.Json.decision -eq "deny" -and
         $denyForceLease.Json.decision -eq "deny" -and
         $denyForceRef.Json.decision -eq "deny" -and
         $denyForceAdd.Json.decision -eq "deny" -and
         $denyEnvBulkAdd.Json.decision -eq "deny" -and
         ($denyEnvBulkAdd.Json.reason -match 'ZERO-LEAK PUSH ENGELI') -and
         $denyRaporBulkAdd.Json.decision -eq "deny" -and
         ($denyRaporBulkAdd.Json.reason -match 'RAPOR PUSH ENGELI') -and
         $denySecretCommit.Json.decision -eq "deny" -and
         ($denySecretCommit.Json.reason -match 'ZERO-LEAK PUSH ENGELI') -and
         $denySecretPush.Json.decision -eq "deny" -and
         ($denySecretPush.Json.reason -match 'ZERO-LEAK PUSH ENGELI')) `
        "F1=$($denyForce1.Json.decision) F2=$($denyForce2.Json.decision) FL=$($denyForceLease.Json.decision) FR=$($denyForceRef.Json.decision) AddF=$($denyForceAdd.Json.decision) Env=$($denyEnvBulkAdd.Json.decision) Rapor=$($denyRaporBulkAdd.Json.decision) SecCom=$($denySecretCommit.Json.decision) SecPush=$($denySecretPush.Json.decision)"

    # 6.3b Red-Loop regresyonlari: git commit -s/-m pipe cokmesi, -s -a, acik pathspec, git add -- .env / :(top) / alt dizin, --work-tree, coklu commit & ekle-sil push gecmisi
    # (a) git commit -s -m "fix: a|b" temiz sahnede cokmeden allow almali
    Write-Utf8NoBom (Join-Path $pushRepo "clean_sign.txt") "ok`n"
    & git -C $pushRepo add clean_sign.txt 2>&1 | Out-Null
    $allowSignoffPipeMsg = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = 'git commit -s -m "fix: a|b"' } }
    }
    & git -C $pushRepo reset HEAD clean_sign.txt 2>&1 | Out-Null
    Remove-Item -LiteralPath (Join-Path $pushRepo "clean_sign.txt") -Force

    # (b) git commit -s -a ve acik pathspec git commit -m "msg" app.js ile gizli anahtar -> deny
    $synAwsKey = ("AKIA" + "IOSFODNN" + "7EXAMPLE")
    Write-Utf8NoBom (Join-Path $pushRepo "app.js") "console.log('$synAwsKey');`n"
    $denySignoffAuto = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = 'git commit -s -a -m "feat: signoff auto"' } }
    }
    $denyExplicitPathCommit = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = 'git commit -m "feat: explicit path" app.js' } }
    }
    & git -C $pushRepo checkout -- app.js 2>&1 | Out-Null

    # (c) git add -- .env, git add :(top), alt dizinden git add subdir, --work-tree kirli depo hedefi -> deny
    $subSrc = Join-Path $pushRepo "src"
    $subNested = Join-Path $subSrc "subdir"
    New-Item -ItemType Directory -Path $subNested -Force | Out-Null
    Write-Utf8NoBom (Join-Path $subNested ".env") "X=1`n"
    $denyAddDoubleDash = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -- .env" } }
    }
    $denyAddTopMagic = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add :(top)" } }
    }
    $denyAddTopMagicQuoted = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add ':(top)'" } }
    }
    $denyAddSubdirRel = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; cwd = $subSrc; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add subdir" } }
    }
    $denyWorkTreeEnv = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; cwd = $projB; workspacePaths = @($projB)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git --git-dir=`"$pushRepo\.git`" --work-tree=`"$pushRepo`" add -A" } }
    }
    Remove-Item -LiteralPath $subSrc -Recurse -Force

    # (d) Upstream'li dalda "Commit 1 secret ekle + Commit 2 sil" -> net diff temiz olsa da push gecmisi taramasi deny etmeli
    $synGhTok = ("ghp_" + ("AbCdEf123456" * 3))
    Write-Utf8NoBom (Join-Path $pushRepo "temp_tok.js") "const t = '$synGhTok';`n"
    & git -C $pushRepo add temp_tok.js 2>&1 | Out-Null
    & git -C $pushRepo commit -m "feat: add temp tok" 2>&1 | Out-Null
    Remove-Item -LiteralPath (Join-Path $pushRepo "temp_tok.js") -Force
    & git -C $pushRepo add -A 2>&1 | Out-Null
    & git -C $pushRepo commit -m "chore: remove temp tok" 2>&1 | Out-Null
    $denyAddDelHistoryPush = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push" } }
    }
    & git -C $pushRepo reset --hard origin/main 2>&1 | Out-Null

    # (e) Upstream'siz yeni dalda 2 yerel commit (Commit 1 secret, Commit 2 temiz README) -> git push -u origin feature-leak deny almali
    & git -C $pushRepo checkout -b feature-leak 2>&1 | Out-Null
    Write-Utf8NoBom (Join-Path $pushRepo "leak_branch.js") "const s = '$synApiKey';`n"
    & git -C $pushRepo add leak_branch.js 2>&1 | Out-Null
    & git -C $pushRepo commit -m "feat: first commit with leak" 2>&1 | Out-Null
    Write-Utf8NoBom (Join-Path $pushRepo "README.md") "# Sample Repo updated`n"
    & git -C $pushRepo add README.md 2>&1 | Out-Null
    & git -C $pushRepo commit -m "docs: second clean commit" 2>&1 | Out-Null
    $denyMultiCommitNoUpstream = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-1"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git push -u origin feature-leak" } }
    }
    & git -C $pushRepo checkout main 2>&1 | Out-Null
    & git -C $pushRepo branch -D feature-leak 2>&1 | Out-Null

    Assert-Test "6.3b Red-Loop regresyonlari: -s -m pipe allow; -s -a, acik pathspec, add --/.env/:(top)/subdir/--work-tree, ekle-sil ve 2-commit upstream'siz push deny" `
        ($allowSignoffPipeMsg.ExitCode -eq 0 -and
         $allowSignoffPipeMsg.Json.decision -eq "allow" -and
         $denySignoffAuto.Json.decision -eq "deny" -and
         $denyExplicitPathCommit.Json.decision -eq "deny" -and
         $denyAddDoubleDash.Json.decision -eq "deny" -and
         $denyAddTopMagic.Json.decision -eq "deny" -and
         $denyAddTopMagicQuoted.Json.decision -eq "deny" -and
         $denyAddSubdirRel.Json.decision -eq "deny" -and
         $denyWorkTreeEnv.Json.decision -eq "deny" -and
         $denyAddDelHistoryPush.Json.decision -eq "deny" -and
         $denyMultiCommitNoUpstream.Json.decision -eq "deny") `
        "SignPipe=$($allowSignoffPipeMsg.Json.decision) SignAuto=$($denySignoffAuto.Json.decision) ExpCommit=$($denyExplicitPathCommit.Json.decision) DD=$($denyAddDoubleDash.Json.decision) Top=$($denyAddTopMagic.Json.decision) Sub=$($denyAddSubdirRel.Json.decision) WT=$($denyWorkTreeEnv.Json.decision) HistAddDel=$($denyAddDelHistoryPush.Json.decision) MultiNoUp=$($denyMultiCommitNoUpstream.Json.decision)"

    # 6.4 Proje yazma kilidi uyumu: baska sohbet kilidi tutarken /push kuyruga girmeli
    $denyPushLocked = Invoke-LockHook -EnvOverrides $baseEnv -Payload @{
        hookEventName = "PreToolUse"; conversationId = "push-chat-2-waiter"; lastUserInput = "/push"; artifactDirectoryPath = $plainArt; workspacePaths = @($pushRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -A" } }
    }
    Assert-Test "6.4 Baska sohbet proje kilidini tutarken /push turundaki git add yazma kilidi kuyruguna girmeli (deny)" `
        ($denyPushLocked.Json.decision -eq "deny" -and ($denyPushLocked.Json.reason -match 'PROJE YAZMA KILIDI')) `
        "Decision=$($denyPushLocked.Json.decision)"

    # ------------------------------------------------------------------
    # GRUP 7: 4 Surecli Paralel Mutex Yaris Kaosu & install.ps1 Izole Kurulum
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 7: 4 Surecli Paralel Mutex Yaris Kaosu & install.ps1 Temizligi]" -ForegroundColor Yellow

    $chaosProj = Join-Path $tempBase "chaos_proj"
    $chaosCfg  = Join-Path $tempBase "chaos_cfg"
    New-Item -ItemType Directory -Path $chaosProj, $chaosCfg -Force | Out-Null
    & git -C $chaosProj init 2>&1 | Out-Null
    $chaosHash = Get-ProjectHashShort $chaosProj
    $chaosLockFile = Join-Path $chaosCfg "state\project_locks\$chaosHash.json"

    $procs = [System.Collections.Generic.List[object]]::new()
    for ($idx = 1; $idx -le 4; $idx++) {
        $pJson = @{
            hookEventName  = "PreToolUse"
            conversationId = "chaos-writer-$idx"
            lastUserInput  = "Chaos Writer $idx"
            workspacePaths = @($chaosProj)
            toolCall       = @{ name = "write_file"; args = @{ Path = (Join-Path $chaosProj "race_$idx.txt") } }
        } | ConvertTo-Json -Depth 6 -Compress

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "powershell.exe"
        $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$lockScript`""
        $psi.WorkingDirectory = $repoRoot
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.EnvironmentVariables["VIGILES_CONFIG_DIR"] = $chaosCfg
        $psi.EnvironmentVariables["VIGILES_SKIP_DB"] = "1"
        $proc = [System.Diagnostics.Process]::Start($psi)
        $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($pJson)
        $proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $proc.StandardInput.BaseStream.Flush()
        $proc.StandardInput.BaseStream.Close()
        $procs.Add($proc)
    }

    $allowHits = 0
    $denyHits  = 0
    foreach ($pr in $procs) {
        $out = $pr.StandardOutput.ReadToEnd().Trim()
        $pr.WaitForExit()
        try {
            $obj = $out | ConvertFrom-Json
            if ($obj.decision -eq "allow") { $allowHits++ }
            elseif ($obj.decision -eq "deny") { $denyHits++ }
        } catch {}
    }

    $chaosObj = $null
    try { $chaosObj = Read-Utf8Text $chaosLockFile | ConvertFrom-Json } catch {}
    $chaosQueueCount = if ($chaosObj -and $chaosObj.queue) { @($chaosObj.queue).Count } else { -1 }

    Assert-Test "7.1 4 paralel yazici yarisinda yalnizca 1'i allow, 3'u deny + kuyruk almali ve JSON bozulmamali" `
        ($allowHits -eq 1 -and $denyHits -eq 3 -and $null -ne $chaosObj -and -not [string]::IsNullOrWhiteSpace([string]$chaosObj.ownerRootCid) -and $chaosQueueCount -eq 3) `
        "Allow=$allowHits Deny=$denyHits Owner=$($chaosObj.ownerRootCid) Queue=$chaosQueueCount"

    # Izole temp config uzerinde install.ps1 kalinti silme + yeni /push kurulumu + kisisel kanca koruma testi
    $instCfg = Join-Path $tempBase "install_iso_cfg"
    New-Item -ItemType Directory -Path (Join-Path $instCfg "scripts"), (Join-Path $instCfg "skills\pushprep"), (Join-Path $instCfg "skills\merge"), (Join-Path $instCfg "skills\chatdiff") -Force | Out-Null
    Write-Utf8NoBom (Join-Path $instCfg "scripts\git_push_manager.ps1") "# old"
    Write-Utf8NoBom (Join-Path $instCfg "scripts\session_file_ledger.ps1") "# old"
    Write-Utf8NoBom (Join-Path $instCfg "scripts\vigiles_session_manager.ps1") "# old"
    Write-Utf8NoBom (Join-Path $instCfg "skills\pushprep\SKILL.md") "old"
    Write-Utf8NoBom (Join-Path $instCfg "skills\merge\SKILL.md") "old"
    $seedHooks = @{
        "session-file-ledger" = @{ PreToolUse = @() }
        "custom-user-hook"    = @{ PreToolUse = @(@{ matcher = "read_file"; hooks = @(@{ type = "command"; command = "echo ok" }) }) }
    } | ConvertTo-Json -Depth 6
    Write-Utf8NoBom (Join-Path $instCfg "hooks.json") $seedHooks

    $prevCfg = $env:VIGILES_CONFIG_DIR
    try {
        $env:VIGILES_CONFIG_DIR = $instCfg
        & { param($p) & $p } $installPath 6>$null | Out-Null
    } finally {
        $env:VIGILES_CONFIG_DIR = $prevCfg
    }

    $instHooks = Read-Utf8Text (Join-Path $instCfg "hooks.json") | ConvertFrom-Json
    $instPushSkill = Join-Path $instCfg "skills\push\SKILL.md"
    $pushInstalledSync = (Test-Path -LiteralPath $instPushSkill) -and
                         ((Get-FileHash $instPushSkill -Algorithm SHA256).Hash -eq (Get-FileHash (Join-Path $repoRoot "core\skills\push\SKILL.md") -Algorithm SHA256).Hash)
    $legacyCleaned = (-not (Test-Path (Join-Path $instCfg "scripts\git_push_manager.ps1"))) -and
                     (-not (Test-Path (Join-Path $instCfg "scripts\session_file_ledger.ps1"))) -and
                     (-not (Test-Path (Join-Path $instCfg "scripts\vigiles_session_manager.ps1"))) -and
                     (-not (Test-Path (Join-Path $instCfg "skills\pushprep"))) -and
                     (-not (Test-Path (Join-Path $instCfg "skills\merge"))) -and
                     (-not (Test-Path (Join-Path $instCfg "skills\chatdiff")))
    $hooksSynced = ($null -eq $instHooks.PSObject.Properties["session-file-ledger"]) -and
                   ($null -ne $instHooks.PSObject.Properties["project-write-lock"]) -and
                   ($null -ne $instHooks.PSObject.Properties["custom-user-hook"]) -and
                   (Test-Path (Join-Path $instCfg "scripts\project_write_lock.ps1"))

    Assert-Test "7.2 install.ps1 legacy dosyalari silip yeni skills/push/SKILL.md, project_write_lock ve custom-user-hook'u kurmali" `
        ($legacyCleaned -and $pushInstalledSync -and $hooksSynced) `
        "LegacyCleaned=$legacyCleaned PushSynced=$pushInstalledSync HooksSynced=$hooksSynced"

} catch {
    Assert-Test "Beklenmeyen Test Hatasi Olmamali" $false "$($_.Exception.Message)"
} finally {
    if (Test-Path $tempBase) {
        Remove-Item -LiteralPath $tempBase -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "`n==========================================================" -ForegroundColor Cyan
$resColor = if ($global:failedCount -eq 0) { "Green" } else { "Red" }
Write-Host "SONUC: $global:passedCount Gecti | $global:failedCount Basarisiz" -ForegroundColor $resColor
Write-Host "==========================================================" -ForegroundColor Cyan

exit $global:failedCount
