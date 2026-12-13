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
$globalCfgDir = Join-Path $HOME ".gemini\config"
$configScripts = Join-Path $globalCfgDir "scripts"
$sessionHook = Join-Path $configScripts "vigiles_session_hook.ps1"
$sentinelScript = Join-Path $configScripts "sentinel_guard.ps1"
$stopScript = Join-Path $configScripts "on_mission_complete.ps1"

$tempBase = Join-Path $env:TEMP "vigiles_isolation_test_$(Get-Random)"
$tempConfigDir = Join-Path $tempBase "cfg"
$tempNonVigiles = Join-Path $tempBase "non_vigiles"
$tempPlan = Join-Path $tempBase "plan_command"
$tempPlanner = Join-Path $tempBase "planner_command"
$tempThinkDeep = Join-Path $tempBase "thinkdeep_command"
$tempLive = Join-Path $tempBase "live_command"
$tempPro = Join-Path $tempBase "pro_command"
$tempLite = Join-Path $tempBase "lite_command"

New-Item -ItemType Directory -Path $tempConfigDir, $tempNonVigiles, $tempPlan, $tempPlanner, $tempThinkDeep, $tempLive, $tempPro, $tempLite -Force | Out-Null

$prevConfigEnv = $env:VIGILES_CONFIG_DIR
$env:VIGILES_CONFIG_DIR = $tempConfigDir

try {
    # TEST 1: Normal Sohbet -> vigiles_session_hook {} donmeli ve .vigiles_active olusmamali
    $res1 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "Merhaba bu fonksiyonu aciklar misin?"
        conversationId = "test-plain-chat"
        artifactDirectoryPath = $tempNonVigiles
        invocationNum = 1
    }
    $marker1 = Test-Path (Join-Path $tempNonVigiles ".vigiles_active")
    Assert-Test "1. Normal sohbette {} donmeli ve .vigiles_active olusmamali" `
        ($res1 -eq "{}" -and -not $marker1) `
        "Sonuc: $res1 | Vigiles: $marker1"

    # TEST 2: /plan, /planner, /thinkdeep ve eski /live komutlari -> tetiklenmemeli
    $res2a = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/plan yeni bir e-ticaret sitesi tasarlayalim"
        conversationId = "test-plan-chat"
        artifactDirectoryPath = $tempPlan
        invocationNum = 1
    }
    $res2b = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/thinkdeep mimariyi analiz et"
        conversationId = "test-thinkdeep-chat"
        artifactDirectoryPath = $tempThinkDeep
        invocationNum = 1
    }
    $res2c = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/live"
        conversationId = "test-live-removed"
        artifactDirectoryPath = $tempLive
        invocationNum = 1
    }
    $res2d = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/planner pro mode gecisi icin uygulama plani hazirla"
        conversationId = "test-planner-chat"
        artifactDirectoryPath = $tempPlanner
        invocationNum = 1
    }
    $marker2 = (Test-Path (Join-Path $tempPlan ".vigiles_active")) -or
               (Test-Path (Join-Path $tempPlanner ".vigiles_active")) -or
               (Test-Path (Join-Path $tempThinkDeep ".vigiles_active")) -or
               (Test-Path (Join-Path $tempLive ".vigiles_active")) -or
               (Test-Path (Join-Path $tempLive ".live_active")) -or
               (Test-Path (Join-Path $tempLive "live_mission_control.html"))
    Assert-Test "2. /plan, /planner, /thinkdeep ve /live komutlarinda Vigiles veya canli telemetri tetiklenmemeli" `
        ($res2a -eq "{}" -and $res2b -eq "{}" -and $res2c -eq "{}" -and $res2d -eq "{}" -and -not $marker2) `
        "/plan=$res2a | /planner=$res2d | /thinkdeep=$res2b | /live=$res2c | Marker=$marker2"

    # TEST 3: /pro Komutu -> .vigiles_active ('PRO') + state/missions/<cid>.json olmali, telemetri dosyalari OLMAMALI
    $res3 = Invoke-HookWithStdin $sessionHook @{
        lastUserInput = "/pro mikroservis mimarisi ve testleri kur"
        conversationId = "test-pro-isolated"
        artifactDirectoryPath = $tempPro
        invocationNum = 1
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
        invocationNum = 1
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
    $globalHooksObj = Get-Content -Raw -Encoding UTF8 (Join-Path $globalCfgDir "hooks.json") | ConvertFrom-Json
    $noLiveHookKey = (-not $coreHooksObj.PSObject.Properties["live-mission-control"]) -and
                     (-not $globalHooksObj.PSObject.Properties["live-mission-control"]) -and
                     ($null -ne $coreHooksObj.PSObject.Properties["vigiles-session"]) -and
                     ($null -ne $globalHooksObj.PSObject.Properties["vigiles-session"])

    $hbTask = Get-ScheduledTask -TaskName "VigilesKotaDurtucusu" -ErrorAction SilentlyContinue
    $hasHb = (Test-Path (Join-Path $configScripts "heartbeat_sentinel.ps1")) -or
             (Test-Path (Join-Path $wsRoot "core\scripts\heartbeat_sentinel.ps1")) -or
             (Test-Path (Join-Path $HOME ".gemini\heartbeat.log"))

    Assert-Test "8. Port 9999 kapali olmali ve tum canli telemetri + heartbeat kalintilari sistemden tamamen silinmis olmali" `
        ((-not $port9999Open) -and ($existingCoreTelemetry.Count -eq 0) -and ($existingGlobalTelemetry.Count -eq 0) -and $noLiveHookKey -and ($null -eq $hbTask) -and (-not $hasHb)) `
        "Port9999=$port9999Open | CoreLeft=$($existingCoreTelemetry -join ',') | GlobalLeft=$($existingGlobalTelemetry -join ',') | HooksClean=$noLiveHookKey"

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
