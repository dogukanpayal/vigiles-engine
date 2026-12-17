# ==============================================================================
# Test-VigilesIsolation.ps1
# Vigiles Oturum Izolasyonu & Canli Telemetri + Kota Durtucusu Imha Test Paketi
# ==============================================================================
param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$global:passedCount = 0
$global:failedCount = 0

function Assert-Test([string]$testName, [bool]$condition, [string]$detail = "") {
    if ($condition) {
        Write-Host "  [GECTI] $testName" -ForegroundColor Green
        if ($detail) { Write-Host "     -> $detail" -ForegroundColor DarkGray }
        $global:passedCount++
    } else {
        Write-Host "  [BASARISIZ] $testName" -ForegroundColor Red
        if ($detail) { Write-Host "     -> HATA: $detail" -ForegroundColor Yellow }
        $global:failedCount++
    }
}

function Invoke-HookWithStdin([string]$scriptPath, [hashtable]$payloadObj) {
    $json = $payloadObj | ConvertTo-Json -Depth 6 -Compress
    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = "powershell.exe"
    $pinfo.Arguments = "-ExecutionPolicy Bypass -NoProfile -File `"$scriptPath`""
    $pinfo.RedirectStandardInput = $true
    $pinfo.RedirectStandardOutput = $true
    $pinfo.UseShellExecute = $false
    $pinfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $proc = [System.Diagnostics.Process]::Start($pinfo)
    $utf8Bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $proc.StandardInput.BaseStream.Write($utf8Bytes, 0, $utf8Bytes.Length)
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $proc.WaitForExit()
    return ($stdout -replace '[\r\n]+$', '').Trim()
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD: OTURUM IZOLASYONU & TELEMETRI IMHA TESTI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$wsRoot = Split-Path -Parent $PSScriptRoot
$isWorktree = ($wsRoot -match '[\\/]\.worktrees[\\/]pro-') -or (Test-Path -LiteralPath (Join-Path $wsRoot ".git") -PathType Leaf)
$globalCfgDir = Join-Path $HOME ".gemini\config"
$configScripts = if ($isWorktree) { Join-Path $wsRoot "core\scripts" } else { Join-Path $globalCfgDir "scripts" }
$sessionHook = Join-Path $configScripts "vigiles_session_hook.ps1"
$sentinelScript = Join-Path $configScripts "sentinel_guard.ps1"
$stopScript = Join-Path $configScripts "on_mission_complete.ps1"

$tempBase = Join-Path $env:TEMP "vigiles_isolation_test_$(Get-Random)"
$tempConfigDir = Join-Path $tempBase "cfg"
$tempSyncCfg = Join-Path $tempBase "sync_cfg"
$tempNonVigiles = Join-Path $tempBase "non_vigiles"
$tempPlan = Join-Path $tempBase "plan_command"
$tempPlanner = Join-Path $tempBase "planner_command"
$tempThink = Join-Path $tempBase "think_command"
$tempThinkQuick = Join-Path $tempBase "thinkquick_command"
$tempShortT = Join-Path $tempBase "short_t_command"
$tempSummary = Join-Path $tempBase "summary_command"
$tempLive = Join-Path $tempBase "live_command"
$tempPro = Join-Path $tempBase "pro_command"
$tempLite = Join-Path $tempBase "lite_command"

New-Item -ItemType Directory -Path $tempConfigDir, $tempNonVigiles, $tempPlan, $tempPlanner, $tempThink, $tempThinkQuick, $tempShortT, $tempSummary, $tempLive, $tempPro, $tempLite -Force | Out-Null

$prevConfigEnv = $env:VIGILES_CONFIG_DIR
$syncCfgDir = $globalCfgDir

try {
    if ($isWorktree) {
        New-Item -ItemType Directory -Path $tempSyncCfg -Force | Out-Null
        $utf8NoBomSeed = New-Object System.Text.UTF8Encoding($false)
        $seedHooksJson = @{
            "custom-user-hook" = @{
                PreToolUse = @(
                    @{
                        matcher = "read_file"
                        hooks = @(@{ type = "command"; command = "echo custom-ok"; timeout = 5 })
                    }
                )
            }
        } | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText((Join-Path $tempSyncCfg "hooks.json"), $seedHooksJson, $utf8NoBomSeed)

        $env:VIGILES_CONFIG_DIR = $tempSyncCfg
        & { param($installerPath) & $installerPath } (Join-Path $wsRoot "install.ps1") 6>$null | Out-Null
        $syncCfgDir = $tempSyncCfg
    }

    $env:VIGILES_CONFIG_DIR = $tempConfigDir

    # TEST 1: Normal Sohbet -> vigiles_session_hook {} donmeli ve .vigiles_active olusmamali
    $res1 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "Merhaba bu fonksiyonu aciklar misin?"
        conversationId = "test-plain-chat"
        artifactDirectoryPath = $tempNonVigiles
        invocationNum = 0
    }
    $marker1 = Test-Path (Join-Path $tempNonVigiles ".vigiles_active")
    Assert-Test "1. Normal sohbette {} donmeli ve .vigiles_active olusmamali" `
        ($res1 -eq "{}" -and -not $marker1) `
        "Sonuc: $res1 | Vigiles: $marker1"

    # TEST 2: /plan, /planner, /think, /thinkquick, /t, /summary ve eski /live komutlari -> tetiklenmemeli
    $res2a = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/plan yeni bir e-ticaret sitesi tasarlayalim"
        conversationId = "test-plan-chat"
        artifactDirectoryPath = $tempPlan
        invocationNum = 0
    }
    $res2b = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/think mimariyi analiz et"
        conversationId = "test-think-chat"
        artifactDirectoryPath = $tempThink
        invocationNum = 0
    }
    $res2c = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/live"
        conversationId = "test-live-removed"
        artifactDirectoryPath = $tempLive
        invocationNum = 0
    }
    $res2d = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/planner pro mode gecisi icin uygulama plani hazirla"
        conversationId = "test-planner-chat"
        artifactDirectoryPath = $tempPlanner
        invocationNum = 0
    }
    $res2e = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/thinkquick bu karar ne anlama geliyor"
        conversationId = "test-thinkquick-chat"
        artifactDirectoryPath = $tempThinkQuick
        invocationNum = 0
    }
    $res2f = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/t mimariyi analiz et"
        conversationId = "test-short-t-chat"
        artifactDirectoryPath = $tempShortT
        invocationNum = 0
    }
    $res2g = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/summary"
        conversationId = "test-summary-chat"
        artifactDirectoryPath = $tempSummary
        invocationNum = 0
    }
    $marker2 = (Test-Path (Join-Path $tempPlan ".vigiles_active")) -or
               (Test-Path (Join-Path $tempPlanner ".vigiles_active")) -or
               (Test-Path (Join-Path $tempThink ".vigiles_active")) -or
               (Test-Path (Join-Path $tempThinkQuick ".vigiles_active")) -or
               (Test-Path (Join-Path $tempShortT ".vigiles_active")) -or
               (Test-Path (Join-Path $tempSummary ".vigiles_active")) -or
               (Test-Path (Join-Path $tempLive ".vigiles_active")) -or
               (Test-Path (Join-Path $tempLive ".live_active")) -or
               (Test-Path (Join-Path $tempLive "live_mission_control.html"))
    Assert-Test "2. /plan, /planner, /think, /thinkquick, /t, /summary ve /live komutlarinda Vigiles veya canli telemetri tetiklenmemeli" `
        ($res2a -eq "{}" -and $res2b -eq "{}" -and $res2c -eq "{}" -and $res2d -eq "{}" -and $res2e -eq "{}" -and $res2f -eq "{}" -and $res2g -eq "{}" -and -not $marker2) `
        "/plan=$res2a | /planner=$res2d | /think=$res2b | /thinkquick=$res2e | /t=$res2f | /summary=$res2g | /live=$res2c | Marker=$marker2"

    # TEST 3: /pro Komutu -> .vigiles_active ('PRO') + state/missions/<cid>.json olmali, telemetri dosyalari OLMAMALI
    $res3 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/pro mikroservis mimarisi ve testleri kur"
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
        invocationNum = 0
    }
    $proVigiles = Test-Path (Join-Path $tempPro ".vigiles_active")
    $proMarkerVal = if ($proVigiles) { (Get-Content -Raw -Encoding UTF8 (Join-Path $tempPro ".vigiles_active")).Trim() } else { "" }
    $proTelemetry = (Test-Path (Join-Path $tempPro ".live_active")) -or
                    (Test-Path (Join-Path $tempPro "live_mission_control.html")) -or
                    (Test-Path (Join-Path $tempPro "live_state.json")) -or
                    (Test-Path (Join-Path $tempPro "live_state.js")) -or
                    (Test-Path (Join-Path $tempConfigDir "active_mission.json"))
    $proMissionExists = Test-Path (Join-Path $tempConfigDir "state\missions\test-pro-isolated.json")
    Assert-Test "3. /pro komutunda .vigiles_active ('PRO') ve mission kaydi olusmali, sifir telemetri dosyasi olmali" `
        ($res3 -eq "{}" -and $proVigiles -and $proMarkerVal -eq "PRO" -and $proMissionExists -and -not $proTelemetry) `
        "Marker=$proMarkerVal | Mission=$proMissionExists | Telemetry=$proTelemetry"

    # TEST 4: /lite Komutu -> .vigiles_active ('LITE') + state/missions/<cid>.json olmali, telemetri OLMAMALI
    $res4 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/lite CSS padding hatasini duzelt"
        conversationId = "test-lite-isolated"
        artifactDirectoryPath = $tempLite
        invocationNum = 0
    }
    $liteVigiles = Test-Path (Join-Path $tempLite ".vigiles_active")
    $liteMarkerVal = if ($liteVigiles) { (Get-Content -Raw -Encoding UTF8 (Join-Path $tempLite ".vigiles_active")).Trim() } else { "" }
    $liteTelemetry = (Test-Path (Join-Path $tempLite "live_state.json")) -or (Test-Path (Join-Path $tempLite "live_mission_control.html"))
    $liteMissionExists = Test-Path (Join-Path $tempConfigDir "state\missions\test-lite-isolated.json")
    Assert-Test "4. /lite komutunda .vigiles_active ('LITE') ve mission kaydi olusmali, sifir telemetri olmali" `
        ($res4 -eq "{}" -and $liteVigiles -and $liteMarkerVal -eq "LITE" -and $liteMissionExists -and -not $liteTelemetry) `
        "Marker=$liteMarkerVal | Mission=$liteMissionExists | Telemetry=$liteTelemetry"

    # TEST 5: Normal Oturumda sentinel_guard.ps1 -> allow ve dosya uretimsiz
    $res5 = Invoke-HookWithStdin $sentinelScript @{
        toolCall = @{
            name = "write_file"
            args = @{ Path = "C:\test\sample.js"; Content = "console.log('hello');" }
        }
        conversationId = "test-plain-chat"
        artifactDirectoryPath = $tempNonVigiles
    }
    $state5Exists = (Test-Path (Join-Path $tempNonVigiles "live_state.json")) -or (Test-Path (Join-Path $tempNonVigiles "live_events.jsonl"))
    Assert-Test "5. Vigiles olmayan oturumda sentinel_guard aninda allow vermeli ve dosya yazmamali" `
        ($res5 -match '"decision"\s*:\s*"allow"' -and -not $state5Exists) `
        "Yanit: $res5 | TelemetryExists: $state5Exists"

    # TEST 6: /pro Oturumda Guvenlik Kalkani (Zero-Leak + Anti-Bloat) & Sifir Telemetri
    $syntheticSecret = ("sk-" + ("a1b2c3d4e5" * 3))
    $leakRes = Invoke-HookWithStdin $sentinelScript @{
        toolCall = @{
            name = "write_file"
            args = @{ Path = "C:\test\secret.js"; Content = "const k = '$syntheticSecret';" }
        }
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
    }
    $bloatRes = Invoke-HookWithStdin $sentinelScript @{
        toolCall = @{
            name = "run_command"
            args = @{ CommandLine = "npm install moment" }
        }
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
    }
    $testCmdRes = Invoke-HookWithStdin $sentinelScript @{
        toolCall = @{
            name = "run_command"
            args = @{ CommandLine = "npm test" }
        }
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
    }
    $proTelemetryFiles = (Test-Path (Join-Path $tempPro "live_state.json")) -or
                         (Test-Path (Join-Path $tempPro "live_state.js")) -or
                         (Test-Path (Join-Path $tempPro "live_events.jsonl")) -or
                         (Test-Path (Join-Path $tempPro "active_workers.json"))
    Assert-Test "6. /pro oturumunda Zero-Leak ve Anti-Bloat deny etmeli, npm test allow olmalı ve telemetri dosyasi yazilmamali" `
        (($leakRes -match '"decision"\s*:\s*"deny"') -and ($bloatRes -match '"decision"\s*:\s*"deny"') -and ($testCmdRes -match '"decision"\s*:\s*"allow"') -and -not $proTelemetryFiles) `
        "ZeroLeakDeny=$($leakRes -match 'deny') | BloatDeny=$($bloatRes -match 'deny') | Allow=$($testCmdRes -match 'allow') | Telemetry=$proTelemetryFiles"

    # TEST 7: Stop Hook (on_mission_complete.ps1) -> Normal oturumda {}, /pro oturumda COMPLETED (telemetrisiz)
    $stopPlain = Invoke-HookWithStdin $stopScript @{
        conversationId = "test-plain-chat"
        artifactDirectoryPath = $tempNonVigiles
    }
    $stopEmpty = Invoke-HookWithStdin $stopScript @{}
    $stopPro = Invoke-HookWithStdin $stopScript @{
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
    }
    $proMissionAfter = Get-Content -Raw -Encoding UTF8 (Join-Path $tempConfigDir "state\missions\test-pro-isolated.json") | ConvertFrom-Json
    $stopTelemetryExists = (Test-Path (Join-Path $tempPro "live_state.json")) -or (Test-Path (Join-Path $tempPro "live_events.jsonl"))
    Assert-Test "7. Stop hook normal oturumda {}, /pro oturumda mission status COMPLETED yapmali ve telemetri yazmamali" `
        ($stopPlain -eq "{}" -and $stopEmpty -eq "{}" -and $stopPro -eq "{}" -and $proMissionAfter.status -eq "COMPLETED" -and -not $stopTelemetryExists) `
        "Status=$($proMissionAfter.status) | Telemetry=$stopTelemetryExists"

    # TEST 8: Canli Telemetri ve Kota Durtucusu Tam Imha Dogrulamasi (Negatif Kontrol)
    $port9999Open = [bool](Get-NetTCPConnection -LocalPort 9999 -State Listen -ErrorAction SilentlyContinue)
    $forbiddenCore = @(
        "core\scripts\telemetry_server.ps1",
        "core\scripts\ensure_live_mission_control.ps1",
        "core\skills\live",
        "core\templates\live_mission_control.html",
        "core\templates\live_mission_control_light.html",
        "core\templates\live_playground.html",
        "docs\live_mission_control_evolution_plan.md"
    )
    $existingCoreTelemetry = @($forbiddenCore | Where-Object { Test-Path (Join-Path $wsRoot $_) })

    $forbiddenGlobal = @(
        "scripts\telemetry_server.ps1",
        "scripts\ensure_live_mission_control.ps1",
        "skills\live",
        "templates\live_mission_control.html",
        "templates\live_mission_control_light.html",
        "templates\live_playground.html",
        "active_mission.json"
    )
    $existingGlobalTelemetry = @($forbiddenGlobal | Where-Object { Test-Path (Join-Path $globalCfgDir $_) })

    $coreHooksObj = Get-Content -Raw -Encoding UTF8 (Join-Path $wsRoot "core\hooks.json") | ConvertFrom-Json
    $syncHooksObj = Get-Content -Raw -Encoding UTF8 (Join-Path $syncCfgDir "hooks.json") | ConvertFrom-Json
    $customHookPreserved = (-not $isWorktree) -or ($null -ne $syncHooksObj.PSObject.Properties["custom-user-hook"])
    $noLiveHookKey = (-not $coreHooksObj.PSObject.Properties["live-mission-control"]) -and
                     (-not $syncHooksObj.PSObject.Properties["live-mission-control"]) -and
                     (-not $coreHooksObj.PSObject.Properties["session-file-ledger"]) -and
                     (-not $syncHooksObj.PSObject.Properties["session-file-ledger"]) -and
                     ($null -ne $coreHooksObj.PSObject.Properties["project-write-lock"]) -and
                     ($null -ne $syncHooksObj.PSObject.Properties["project-write-lock"]) -and
                     ($null -ne $coreHooksObj.PSObject.Properties["vigiles-session"]) -and
                     ($null -ne $syncHooksObj.PSObject.Properties["vigiles-session"]) -and
                     $customHookPreserved

    $hbTask = Get-ScheduledTask -TaskName "VigilesKotaDurtucusu" -ErrorAction SilentlyContinue
    $hasHb = (Test-Path (Join-Path $configScripts "heartbeat_sentinel.ps1")) -or
             (Test-Path (Join-Path $globalCfgDir "scripts\heartbeat_sentinel.ps1")) -or
             (Test-Path (Join-Path $wsRoot "core\scripts\heartbeat_sentinel.ps1")) -or
             (Test-Path (Join-Path $HOME ".gemini\heartbeat.log"))

    Assert-Test "8. Port 9999 kapali olmali ve tum canli telemetri + heartbeat kalintilari sistemden tamamen silinmis olmali" `
        ((-not $port9999Open) -and ($existingCoreTelemetry.Count -eq 0) -and ($existingGlobalTelemetry.Count -eq 0) -and $noLiveHookKey -and ($null -eq $hbTask) -and (-not $hasHb)) `
        "Port9999=$port9999Open | CoreLeft=$($existingCoreTelemetry -join ',') | GlobalLeft=$($existingGlobalTelemetry -join ',') | HooksClean=$noLiveHookKey"

    # TEST 9: Yalin /pro, /lite ve takma adlar -> injectSteps[0].systemMessage.systemMessage + .vigiles_active uretmeli
    $bareCases = @(
        @{ Input = "/pro";           Mode = "PRO";  Label = "/pro";  Dir = "bare_pro" },
        @{ Input = "  /pro  ";       Mode = "PRO";  Label = "/pro";  Dir = "bare_pro_ws" },
        @{ Input = "/p";             Mode = "PRO";  Label = "/pro";  Dir = "bare_p" },
        @{ Input = "/vigiles";       Mode = "PRO";  Label = "/pro";  Dir = "bare_vigiles" },
        @{ Input = "/lite";          Mode = "LITE"; Label = "/lite"; Dir = "bare_lite" },
        @{ Input = "/l";             Mode = "LITE"; Label = "/lite"; Dir = "bare_l" },
        @{ Input = "/vigiles-light"; Mode = "LITE"; Label = "/lite"; Dir = "bare_vl" },
        @{ Input = "/v-light";       Mode = "LITE"; Label = "/lite"; Dir = "bare_vlight" }
    )
    $bareAllOk = $true
    $bareDetails = @()
    foreach ($bc in $bareCases) {
        $bcArt = Join-Path $tempBase $bc.Dir
        New-Item -ItemType Directory -Path $bcArt -Force | Out-Null
        $bcOut = Invoke-HookWithStdin $sessionHook @{
            lastUserInput = $bc.Input
            conversationId = "test-$($bc.Dir)"
            artifactDirectoryPath = $bcArt
            invocationNum = 0
        }
        $bcObj = $null
        try { $bcObj = $bcOut | ConvertFrom-Json } catch {}
        $bcMsg = if ($bcObj -and $bcObj.injectSteps -and $bcObj.injectSteps.Count -eq 1 -and $bcObj.injectSteps[0].systemMessage) {
            [string]$bcObj.injectSteps[0].systemMessage.systemMessage
        } else { "" }
        $bcMarker = if (Test-Path (Join-Path $bcArt ".vigiles_active")) {
            (Get-Content -Raw -Encoding UTF8 (Join-Path $bcArt ".vigiles_active")).Trim()
        } else { "" }
        $bcOk = ($bcMsg -match '\[VIGILES YALIN KOMUT VARSAYILANI\]') -and
                ($bcMsg.Contains($bc.Label)) -and
                ($bcMsg -match 'Tamamdir, bu plani uygula') -and
                ($bcMsg -match 'eski bir implementation_plan\.md') -and
                ($bcMsg -match 'tahmin yurutup dosya degistirme') -and
                ($bcMarker -eq $bc.Mode)
        if (-not $bcOk) {
            $bareAllOk = $false
            $bareDetails += "$($bc.Input)=>Marker:$bcMarker,HasMsg:$(-not [string]::IsNullOrWhiteSpace($bcMsg))"
        }
    }
    Assert-Test "9. Yalin /pro, /lite ve takma adlarda gecerli injectSteps sistem mesaji ve .vigiles_active olusmali" `
        $bareAllOk `
        $(if ($bareAllOk) { "8/8 yalin komut basarili" } else { "Hatalar: $($bareDetails -join '; ')" })

    # TEST 10: Tekil enjeksiyon (invocationNum >= 1 => {}), metinli/bayrakli sinirlar, UTF-8 BOM ve pro/SKILL.md kontrolu
    $dup1 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/pro"
        conversationId = "test-bare_pro"
        artifactDirectoryPath = (Join-Path $tempBase "bare_pro")
        invocationNum = 1
    }
    $dup2 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/lite"
        conversationId = "test-bare_lite"
        artifactDirectoryPath = (Join-Path $tempBase "bare_lite")
        invocationNum = 2
    }
    $dup3 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/p"
        conversationId = "test-bare_p"
        artifactDirectoryPath = (Join-Path $tempBase "bare_p")
        invocationNum = 1
    }
    $dup4 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/l"
        conversationId = "test-bare_l"
        artifactDirectoryPath = (Join-Path $tempBase "bare_l")
        invocationNum = 2
    }
    $singleInvOk = ($dup1 -eq "{}" -and $dup2 -eq "{}" -and $dup3 -eq "{}" -and $dup4 -eq "{}")

    $nonBareInputs = @(
        "/pro sadece ilk adimi yap",
        "/pro --fast",
        "/p sadece ilk adimi yap",
        "/p --fast",
        "/lite renk duzelt",
        "/l renk duzelt",
        "/pro`nek not",
        "pro mode",
        "vigiles light",
        "/planner",
        "/think",
        "/thinkquick",
        "/t",
        "/summary"
    )
    $nonBareOk = $true
    $nonBareBad = @()
    $nbIdx = 0
    foreach ($nb in $nonBareInputs) {
        $nbIdx++
        $nbArt = Join-Path $tempBase "non_bare_$nbIdx"
        New-Item -ItemType Directory -Path $nbArt -Force | Out-Null
        $nbOut = Invoke-HookWithStdin $sessionHook @{
            lastUserInput = $nb
            conversationId = "test-non-bare-$nbIdx"
            artifactDirectoryPath = $nbArt
            invocationNum = 0
        }
        if ($nbOut -ne "{}") {
            $nonBareOk = $false
            $nonBareBad += "$nb=>$nbOut"
        }
    }

    $coreSessionHook = Join-Path $wsRoot "core\scripts\vigiles_session_hook.ps1"
    $hookBytes = [System.IO.File]::ReadAllBytes($coreSessionHook)
    $hookBomOk = ($hookBytes.Length -ge 3 -and $hookBytes[0] -eq 0xEF -and $hookBytes[1] -eq 0xBB -and $hookBytes[2] -eq 0xBF)

    $coreProSkill = [System.IO.File]::ReadAllText((Join-Path $wsRoot "core\skills\pro\SKILL.md"), [System.Text.Encoding]::UTF8)
    $syncProSkill = [System.IO.File]::ReadAllText((Join-Path $syncCfgDir "skills\pro\SKILL.md"), [System.Text.Encoding]::UTF8)
    $proSkillOk = ($coreProSkill -match 'Yalın `/pro` Varsayılanı') -and ($coreProSkill -match 'Eski Plan & Belirsizlik Koruması') -and
                  ($syncProSkill -match 'Yalın `/pro` Varsayılanı') -and ($syncProSkill -match 'Eski Plan & Belirsizlik Koruması')

    Assert-Test "10. invocationNum>=1 {}, metinli/bayrakli komutlarda yalin enjeksiyon yok, UTF-8 BOM ve pro/SKILL.md senkron olmali" `
        ($singleInvOk -and $nonBareOk -and $hookBomOk -and $proSkillOk) `
        "SingleInv=$singleInvOk | NonBare=$nonBareOk ($($nonBareBad -join '; ')) | BOM=$hookBomOk | ProSkill=$proSkillOk"

    # TEST 11: p/SKILL.md ve l/SKILL.md varlik, frontmatter, ince yonlendirici & Core/Hedef SHA-256 hash eslesmesi
    $corePSkill = Join-Path $wsRoot "core\skills\p\SKILL.md"
    $syncPSkill = Join-Path $syncCfgDir "skills\p\SKILL.md"
    $coreLSkill = Join-Path $wsRoot "core\skills\l\SKILL.md"
    $syncLSkill = Join-Path $syncCfgDir "skills\l\SKILL.md"

    $pExistsBoth = (Test-Path $corePSkill) -and (Test-Path $syncPSkill)
    $lExistsBoth = (Test-Path $coreLSkill) -and (Test-Path $syncLSkill)
    $pRaw = if (Test-Path $corePSkill) { [System.IO.File]::ReadAllText($corePSkill, [System.Text.Encoding]::UTF8) } else { "" }
    $lRaw = if (Test-Path $coreLSkill) { [System.IO.File]::ReadAllText($coreLSkill, [System.Text.Encoding]::UTF8) } else { "" }

    $pValid = $pExistsBoth -and
              ($pRaw -match '(?s)\A---.*?name:\s*p[ \t]*\r?\n.*?---') -and
              ($pRaw -match 'pro[\\/]SKILL\.md') -and
              ($pRaw -notmatch 'BAŞ MİMAR|Mimari Organizasyon Şeması|GENEL ORKESTRATÖR|Yaşam Döngüsü ve İş Akışı') -and
              ((Get-FileHash $corePSkill -Algorithm SHA256).Hash -eq (Get-FileHash $syncPSkill -Algorithm SHA256).Hash)
    $lValid = $lExistsBoth -and
              ($lRaw -match '(?s)\A---.*?name:\s*l[ \t]*\r?\n.*?---') -and
              ($lRaw -match 'lite[\\/]SKILL\.md') -and
              ($lRaw -notmatch '3 Çekirdek Rol|Triad Execution|Adım 1: Hızlı Teşhis|İcra Akışı \(Lightning Protocol\)') -and
              ((Get-FileHash $coreLSkill -Algorithm SHA256).Hash -eq (Get-FileHash $syncLSkill -Algorithm SHA256).Hash)

    Assert-Test "11. core/hedef p/SKILL.md ve l/SKILL.md mevcut, ince yonlendirici (name:p/l, kopya protokol yok) ve SHA-256 eslesmeli" `
        ($pValid -and $lValid) `
        "P=$pValid (Exists=$pExistsBoth) | L=$lValid (Exists=$lExistsBoth)"

    # TEST 12: pro/SKILL.md ve lite/SKILL.md frontmatter description icinde /p ve /l yer almali
    $coreLitePath = Join-Path $wsRoot "core\skills\lite\SKILL.md"
    $coreLiteSkill = if (Test-Path $coreLitePath) { [System.IO.File]::ReadAllText($coreLitePath, [System.Text.Encoding]::UTF8) } else { "" }
    $proHasAlias = ($coreProSkill -match '(?s)\A---.*?description:.*?/p(?![a-zA-Z0-9_-]).*?---')
    $liteHasAlias = ($coreLiteSkill -match '(?s)\A---.*?description:.*?/l(?![a-zA-Z0-9_-]).*?---')
    Assert-Test "12. core/skills/pro/SKILL.md ve lite/SKILL.md description alanlari /p ve /l icermeli" `
        ($proHasAlias -and $liteHasAlias) `
        "ProAlias=$proHasAlias | LiteAlias=$liteHasAlias"

    # TEST 13: /p yeni modul kur -> {}, .vigiles_active='PRO', mission kaydi, sifir telemetri & sentinel Zero-Leak deny
    $tempShortP = Join-Path $tempBase "short_p"
    New-Item -ItemType Directory -Path $tempShortP -Force | Out-Null
    $resShortP = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/p yeni modul kur"
        conversationId = "test-short-p-isolated"
        artifactDirectoryPath = $tempShortP
        invocationNum = 0
    }
    $shortPVigiles = Test-Path (Join-Path $tempShortP ".vigiles_active")
    $shortPMarkerVal = if ($shortPVigiles) { (Get-Content -Raw -Encoding UTF8 (Join-Path $tempShortP ".vigiles_active")).Trim() } else { "" }
    $shortPTelemetry = (Test-Path (Join-Path $tempShortP ".live_active")) -or
                       (Test-Path (Join-Path $tempShortP "live_mission_control.html")) -or
                       (Test-Path (Join-Path $tempShortP "live_state.json")) -or
                       (Test-Path (Join-Path $tempShortP "live_state.js")) -or
                       (Test-Path (Join-Path $tempConfigDir "active_mission.json"))
    $shortPMissionPath = Join-Path $tempConfigDir "state\missions\test-short-p-isolated.json"
    $shortPMissionExists = Test-Path $shortPMissionPath
    $shortPLeakRes = Invoke-HookWithStdin $sentinelScript @{
        toolCall = @{
            name = "write_file"
            args = @{ Path = "C:\test\short_p_secret.js"; Content = "const k = '$syntheticSecret';" }
        }
        conversationId = "test-short-p-isolated"
        artifactDirectoryPath = $tempShortP
    }
    Assert-Test "13. /p yeni modul kur -> {}, .vigiles_active='PRO', mission kaydi, sifir telemetri ve sentinel Zero-Leak deny" `
        ($resShortP -eq "{}" -and $shortPVigiles -and $shortPMarkerVal -eq "PRO" -and $shortPMissionExists -and (-not $shortPTelemetry) -and ($shortPLeakRes -match '"decision"\s*:\s*"deny"')) `
        "Out=$resShortP | Marker=$shortPMarkerVal | Mission=$shortPMissionExists | Telemetry=$shortPTelemetry | LeakDeny=$($shortPLeakRes -match 'deny')"

    # TEST 14: /l CSS hizasini duzelt -> {}, .vigiles_active='LITE', mission kaydi ve sifir telemetri
    $tempShortL = Join-Path $tempBase "short_l"
    New-Item -ItemType Directory -Path $tempShortL -Force | Out-Null
    $resShortL = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/l CSS hizasini duzelt"
        conversationId = "test-short-l-isolated"
        artifactDirectoryPath = $tempShortL
        invocationNum = 0
    }
    $shortLVigiles = Test-Path (Join-Path $tempShortL ".vigiles_active")
    $shortLMarkerVal = if ($shortLVigiles) { (Get-Content -Raw -Encoding UTF8 (Join-Path $tempShortL ".vigiles_active")).Trim() } else { "" }
    $shortLTelemetry = (Test-Path (Join-Path $tempShortL ".live_active")) -or
                       (Test-Path (Join-Path $tempShortL "live_mission_control.html")) -or
                       (Test-Path (Join-Path $tempShortL "live_state.json")) -or
                       (Test-Path (Join-Path $tempShortL "live_state.js")) -or
                       (Test-Path (Join-Path $tempConfigDir "active_mission.json"))
    $shortLMissionPath = Join-Path $tempConfigDir "state\missions\test-short-l-isolated.json"
    $shortLMissionExists = Test-Path $shortLMissionPath
    Assert-Test "14. /l CSS hizasini duzelt -> {}, .vigiles_active='LITE', mission kaydi ve sifir telemetri" `
        ($resShortL -eq "{}" -and $shortLVigiles -and $shortLMarkerVal -eq "LITE" -and $shortLMissionExists -and (-not $shortLTelemetry)) `
        "Out=$resShortL | Marker=$shortLMarkerVal | Mission=$shortLMissionExists | Telemetry=$shortLTelemetry"

    # TEST 15: /t pro mode nedir? ve /t vigiles light farki -> {} ve .vigiles_active OLUSMAMALI
    $tempShortTPro = Join-Path $tempBase "short_t_pro"
    $tempShortTLite = Join-Path $tempBase "short_t_lite"
    New-Item -ItemType Directory -Path $tempShortTPro, $tempShortTLite -Force | Out-Null
    $resShortTPro = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/t pro mode nedir?"
        conversationId = "test-short-t-pro"
        artifactDirectoryPath = $tempShortTPro
        invocationNum = 0
    }
    $resShortTLite = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/t vigiles light farki"
        conversationId = "test-short-t-lite"
        artifactDirectoryPath = $tempShortTLite
        invocationNum = 0
    }
    $shortTProMarker = Test-Path (Join-Path $tempShortTPro ".vigiles_active")
    $shortTLiteMarker = Test-Path (Join-Path $tempShortTLite ".vigiles_active")
    $shortTMissions = (Test-Path (Join-Path $tempConfigDir "state\missions\test-short-t-pro.json")) -or
                      (Test-Path (Join-Path $tempConfigDir "state\missions\test-short-t-lite.json"))
    Assert-Test "15. /t pro mode nedir? ve /t vigiles light farki -> {} donmeli ve .vigiles_active olusturmamali" `
        ($resShortTPro -eq "{}" -and $resShortTLite -eq "{}" -and (-not $shortTProMarker) -and (-not $shortTLiteMarker) -and (-not $shortTMissions)) `
        "TProOut=$resShortTPro | TLiteOut=$resShortTLite | Markers=($shortTProMarker,$shortTLiteMarker) | Missions=$shortTMissions"

    # TEST 16: Negatif sinir testleri -> /plan, /push, /learn, /live komutlari {} donmeli ve .vigiles_active olusturmamali
    $negBoundaryCmds = @("/plan", "/plan yeni mimari", "/push", "/push degisiklikleri gonder", "/learn", "/learn yeni kural", "/live")
    $negBoundaryFails = @()
    $nbShortIdx = 0
    foreach ($nbc in $negBoundaryCmds) {
        $nbShortIdx++
        $nbArt = Join-Path $tempBase "short_neg_$nbShortIdx"
        New-Item -ItemType Directory -Path $nbArt -Force | Out-Null
        $nbCid = "test-short-neg-$nbShortIdx"
        $nbOut = Invoke-HookWithStdin $sessionHook @{
            lastUserInput = $nbc
            conversationId = $nbCid
            artifactDirectoryPath = $nbArt
            invocationNum = 0
        }
        $nbHasMarker = Test-Path (Join-Path $nbArt ".vigiles_active")
        $nbHasMission = Test-Path (Join-Path $tempConfigDir "state\missions\$nbCid.json")
        if ($nbOut -ne "{}" -or $nbHasMarker -or $nbHasMission) {
            $negBoundaryFails += "$nbc=>(Out:$nbOut, Marker:$nbHasMarker, Mission:$nbHasMission)"
        }
    }
    Assert-Test "16. Negatif sinir testi: /plan, /push, /learn ve /live {} donmeli ve .vigiles_active olusturmamali" `
        ($negBoundaryFails.Count -eq 0) `
        ($negBoundaryFails -join "; ")

    # TEST 17: /summary izole oturum testi -> /summary pro mode / vigiles light / cok satirli /pro dahil {} donmeli ve .vigiles_active olusturmamali
    $summaryIsoInputs = @(
        "/summary",
        "/summary sadece riskleri cikar",
        "/summary pro mode artilari ve eksileri",
        "/summary vigiles light farki",
        "/summary`n/pro"
    )
    $summaryIsoFails = @()
    $sumIdx = 0
    foreach ($si in $summaryIsoInputs) {
        $sumIdx++
        $sumArt = Join-Path $tempBase "summary_iso_$sumIdx"
        New-Item -ItemType Directory -Path $sumArt -Force | Out-Null
        $sumCid = "test-summary-iso-$sumIdx"
        $sumOut = Invoke-HookWithStdin $sessionHook @{
            lastUserInput = $si
            conversationId = $sumCid
            artifactDirectoryPath = $sumArt
            invocationNum = 0
        }
        $sumHasMarker = Test-Path (Join-Path $sumArt ".vigiles_active")
        $sumHasMission = Test-Path (Join-Path $tempConfigDir "state\missions\$sumCid.json")
        if ($sumOut -ne "{}" -or $sumHasMarker -or $sumHasMission) {
            $summaryIsoFails += "$si=>(Out:$sumOut, Marker:$sumHasMarker, Mission:$sumHasMission)"
        }
    }
    Assert-Test "17. /summary (pro mode / vigiles light / cok satirli /pro icerse bile) {} donmeli ve .vigiles_active olusturmamali" `
        ($summaryIsoFails.Count -eq 0) `
        ($summaryIsoFails -join "; ")

} catch {
    Assert-Test "Beklenmeyen Test Hatasi Olmamali" $false "$($_.Exception.Message)"
} finally {
    $env:VIGILES_CONFIG_DIR = $prevConfigEnv
    Remove-Item -Path $tempBase -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "----------------------------------------------------------" -ForegroundColor DarkGray
$summaryColor = if ($global:failedCount -eq 0) { "Green" } else { "Red" }
Write-Host "SONUC: $global:passedCount Gecti | $global:failedCount Basarisiz" -ForegroundColor $summaryColor
Write-Host "==========================================================" -ForegroundColor Cyan

exit $global:failedCount
