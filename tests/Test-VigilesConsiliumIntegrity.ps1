# Test-VigilesConsiliumIntegrity.ps1
# Vigiles Think (/think), ThinkDeep (/thinkdeep) & Planner (/planner) Butunluk, Salt-Okunur Kanca ve 19-Eleman Senkron Testi

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$ws = Split-Path -Parent $PSScriptRoot
$globalConfig = Join-Path $HOME ".gemini\config\skills"
$globalScripts = Join-Path $HOME ".gemini\config\scripts"
$coreSkills = Join-Path $ws "core\skills"
$coreScripts = Join-Path $ws "core\scripts"

$failures = 0

function Assert-Condition([bool]$condition, [string]$testName, [string]$detail) {
    if ($condition) {
        Write-Host "  [OK] $testName" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] $testName - $detail" -ForegroundColor Red
        $script:failures++
    }
}

function Invoke-GuardWithStdin([string]$scriptPath, [hashtable]$payloadObj) {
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
Write-Host "VIGILES THINK, THINKDEEP & PLANNER BUTUNLUK TESTI" -ForegroundColor Yellow
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Dosya Varlik Testleri
$coreThink = Join-Path $coreSkills "think\SKILL.md"
$coreThinkDeep = Join-Path $coreSkills "thinkdeep\SKILL.md"
$corePlanner = Join-Path $coreSkills "planner\SKILL.md"
$globalThink = Join-Path $globalConfig "think\SKILL.md"
$globalThinkDeep = Join-Path $globalConfig "thinkdeep\SKILL.md"
$globalPlanner = Join-Path $globalConfig "planner\SKILL.md"
$coreGuard = Join-Path $coreScripts "think_readonly_guard.ps1"
$globalGuard = Join-Path $globalScripts "think_readonly_guard.ps1"
$coreHooks = Join-Path $ws "core\hooks.json"
$globalHooks = Join-Path $HOME ".gemini\config\hooks.json"

Assert-Condition (Test-Path $coreThink) "1. Core think/SKILL.md varligi" "Dosya bulunamadi: $coreThink"
Assert-Condition (Test-Path $coreThinkDeep) "2. Core thinkdeep/SKILL.md varligi" "Dosya bulunamadi: $coreThinkDeep"
Assert-Condition (Test-Path $corePlanner) "3. Core planner/SKILL.md varligi" "Dosya bulunamadi: $corePlanner"
Assert-Condition (Test-Path $globalThink) "4. Global think/SKILL.md varligi" "Dosya bulunamadi: $globalThink"
Assert-Condition (Test-Path $globalThinkDeep) "5. Global thinkdeep/SKILL.md varligi" "Dosya bulunamadi: $globalThinkDeep"
Assert-Condition (Test-Path $globalPlanner) "6. Global planner/SKILL.md varligi" "Dosya bulunamadi: $globalPlanner"
Assert-Condition (Test-Path $coreGuard) "7. Core think_readonly_guard.ps1 varligi" "Dosya bulunamadi: $coreGuard"
Assert-Condition (Test-Path $globalGuard) "8. Global think_readonly_guard.ps1 varligi" "Dosya bulunamadi: $globalGuard"

# 2. Hızlı Düşünme (/think) Denetimi
if (Test-Path $coreThink) {
    $thinkContent = Get-Content -Raw -Encoding UTF8 $coreThink
    Assert-Condition ($thinkContent -match 'name:\s*think') "9. /think frontmatter name: think" "Frontmatter'da name: think yok"
    Assert-Condition ($thinkContent -match '/think' -and $thinkContent -match '/thinkdeep' -and $thinkContent -match '/planner') "10. /think -> /thinkdeep & /planner yonlendirmesi" "/think, /thinkdeep veya /planner tanimi eksik"
    Assert-Condition ($thinkContent -match 'think-readonly-guard') "11. /think salt-okunur kanca korumasi" "think-readonly-guard referansi eksik"
    Assert-Condition ($thinkContent -match '/pro' -and $thinkContent -match '/lite') "12. /think -> /pro ve /lite devir koprusu" "/pro veya /lite yonlendirmesi eksik"
}

# 3. Vigiles ThinkDeep / Consilium (/thinkdeep) Plansiz Analiz Denetimi
if (Test-Path $coreThinkDeep) {
    $content = Get-Content -Raw -Encoding UTF8 $coreThinkDeep

    Assert-Condition ($content -match 'name:\s*thinkdeep') "13. /thinkdeep frontmatter name: thinkdeep" "Frontmatter'da name: thinkdeep yok"
    Assert-Condition ($content -match 'Strict Read-Only' -or $content -match 'SIFIR DOSYA YAZMA') "14. Anayasa: Sifir Dosya Yazma & Kod Dokunulmazligi" "Strict Read-Only ilkesi eksik"
    Assert-Condition ($content -match 'think-readonly-guard') "15. /thinkdeep think-readonly-guard kancasi" "think-readonly-guard belirtilmemis"

    # 4 Cekirdek Dusunce Rolu (Bas Stratejist /thinkdeep'ten cikarilmis olmali)
    Assert-Condition ($content -match 'SOKRATES' -or $content -match 'Sokrates') "16. Rol: Sokrates (Dugum Cozucu)" "Sokrates rolu eksik"
    Assert-Condition ($content -match 'Deep Scout' -or $content -match 'ARASTIRMACI' -or $content -match 'Archaeologist') "17. Rol: Bas Arastirmaci (Deep Scout)" "Arastirmaci rolu eksik"
    Assert-Condition ($content -match "Adversary" -or $content -match "Devil" -or $content -match "AVUKAT") "18. Rol: Seytanin Avukati (Adversary)" "Seytanin Avukati rolu eksik"
    Assert-Condition ($content -match 'FEYNMAN' -or $content -match 'Feynman') "19. Rol: Feynman (Gorsellestirici)" "Feynman rolu eksik"
    Assert-Condition ($content -notmatch 'BAŞ STRATEJİST|Roadmap Crafter') "20. /thinkdeep icinde Bas Stratejist / Yol Haritasi rolu olmamali" "thinkdeep icinde hala Stratejist/Roadmap rolu bulundu"

    # Uygulama Plani Yasagi & /planner Yonlendirmesi
    $hasNoPlanRule = ($content -match 'UYGULAMA PLANI YASAĞI|No Unsolicited Implementation Plan') -and ($content -match '/planner')
    $noHandoffSpecInThinkDeep = ($content -notmatch '\*\*Vites:\*\*') -and ($content -notmatch '\*\*Model:\*\*') -and ($content -notmatch 'Faz 1 \(İlk Adım\)')
    Assert-Condition ($hasNoPlanRule -and $noHandoffSpecInThinkDeep) "21. /thinkdeep plan yasagi & /planner koprusu (Vites/Model/Faz1 yok)" "Plan yasagi eksik veya thinkdeep icinde hala teslimat plani sablonu var"

    # 3 Temel Dusunce Senaryosu & 19 Elemanlı Kadro
    Assert-Condition ($content -match 'Kafa Kar' -and $content -match 'Kıyaslama|Artı / Eksi' -and $content -match 'Röntgen|Sensemaking') "22. 3 Temel Dusunce Senaryosu" "Senaryolardan biri eksik"
    Assert-Condition ($content -match '19 Elemanlı Kadro' -and $content -notmatch '20 Elemanlı Kadro') "23. 19 Elemanlı Kadro guncellemesi" "thinkdeep/SKILL.md hala 20 Elemanli Kadro iceriyor"

    # Sade Sunum, Sifir Jargon & Kisa Turlar
    Assert-Condition ($content -match 'Önce 3–5 Satır Özet' -and $content -match 'Katmanlı Sunum') "24. Kural: Once 3-5 satir ozet ve satir butcesi" "Katmanli sunum ve ozet kurali eksik"
    Assert-Condition ($content -match 'Sıfır Jargon' -and $content -match 'Sade Türkçe') "25. Kural: Sifir Jargon ve Sade Turkce" "Sifir jargon veya sade Turkce kurali eksik"
    Assert-Condition ($content -match 'Kısa Turlarla İlerleme' -and $content -match 'Kaçış Vanası' -and $content -match 'Format A' -and $content -match 'Format B') "26. Kural: Kisa turlar, kacis vanasi ve cift format" "Kisa tur, kacis vanasi veya Format A/B sablonu eksik"
}

# 4. Vigiles Planner (/planner) Icerik ve Devir Koprusu Denetimi
if (Test-Path $corePlanner) {
    $pContent = Get-Content -Raw -Encoding UTF8 $corePlanner

    Assert-Condition ($pContent -match 'name:\s*planner') "27. /planner frontmatter name: planner" "Frontmatter'da name: planner yok"
    Assert-Condition ($pContent -match 'Strict Read-Only' -or $pContent -match 'SIFIR DOSYA YAZMA') "28. /planner Anayasa: Strict Read-Only" "Strict Read-Only ilkesi eksik"
    Assert-Condition ($pContent -match 'think-readonly-guard') "29. /planner think-readonly-guard kancasi" "think-readonly-guard belirtilmemis"
    Assert-Condition (($pContent -match 'KURALLAR\.md') -and ($pContent -match 'AGENTS\.md') -and ($pContent -match 'Select')) "30. /planner KURALLAR.md ve Select AGENTS.md zorunlulugu" "KURALLAR/AGENTS Select zorunlulugu eksik"
    Assert-Condition (($pContent -match 'Etkilenecek Dosyalar') -and ($pContent -match 'Uygulama Adımları') -and ($pContent -match 'Faz 1') -and ($pContent -match 'Faz 2') -and ($pContent -match 'Kabul Kriter')) "31. /planner zorunlu uygulama plani bolumleri" "Etkilenecek Dosyalar, Faz 1/2 veya Kabul Kriteri eksik"
    Assert-Condition ($pContent -match '/pro' -and $pContent -match '/lite' -and $pContent -match '19 Elemanlı Kadro') "32. /planner -> /pro ve /lite devir koprusu" "/pro, /lite veya 19 Elemanli Kadro referansi eksik"
    Assert-Condition ($pContent -match 'Carbon' -and $pContent -match 'Argon' -and $pContent -match 'Hydrogen' -and $pContent -match 'XHigh') "33. /planner Gemini 4 Model & Efor Matrisi" "Carbon/Argon/Hydrogen veya XHigh tanimi eksik"
    Assert-Condition (($pContent -match '\*\*Vites:\*\*') -and ($pContent -match '\*\*Model:\*\*') -and ($pContent -notmatch 'Seçenek B|\*\*Alternatif:\*\*|Alternatif \(Seçenek B\)')) "34. /planner Minimal Teslimat Sablonu (Alternatifsiz)" "Vites/Model satiri eksik veya yasakli Alternatif/Secenek B kalintisi var"
}

# 5. Hooks ve Dosya Senkronizasyonu
if ((Test-Path $coreHooks) -and (Test-Path $globalHooks)) {
    $coreHooksRaw = Get-Content -Raw -Encoding UTF8 $coreHooks
    $globalHooksRaw = Get-Content -Raw -Encoding UTF8 $globalHooks
    Assert-Condition (($coreHooksRaw -match 'think-readonly-guard') -and ($globalHooksRaw -match 'think-readonly-guard')) "35. hooks.json think-readonly-guard kaydi" "core veya global hooks.json icinde think-readonly-guard eksik"
}

if ((Test-Path $coreThink) -and (Test-Path $globalThink) -and
    (Test-Path $coreThinkDeep) -and (Test-Path $globalThinkDeep) -and
    (Test-Path $corePlanner) -and (Test-Path $globalPlanner) -and
    (Test-Path $coreGuard) -and (Test-Path $globalGuard)) {
    $hashMatch = ((Get-FileHash $coreThink).Hash -eq (Get-FileHash $globalThink).Hash) -and
                 ((Get-FileHash $coreThinkDeep).Hash -eq (Get-FileHash $globalThinkDeep).Hash) -and
                 ((Get-FileHash $corePlanner).Hash -eq (Get-FileHash $globalPlanner).Hash) -and
                 ((Get-FileHash $coreGuard).Hash -eq (Get-FileHash $globalGuard).Hash)
    Assert-Condition $hashMatch "36. Core ve Global think/thinkdeep/planner/guard dosya eslesmesi" "core ve global dosyalar farkli (install.ps1 calistirilmali)"
}

# 6. Fonksiyonel Salt-Okunur Kanca Testi (/planner modu dahil, izole temp config ile)
$tempCfg = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_consilium_guard_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
$prevVigilesCfg = $env:VIGILES_CONFIG_DIR
$env:VIGILES_CONFIG_DIR = $tempCfg
try {
    New-Item -ItemType Directory -Path $tempCfg -Force | Out-Null
    $cid = "test-planner-guard-001"

    # /planner ilk cagri (PreInvocation) -> .mode = planner yazilmali ve allow donmeli
    $preOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
    }
    $modeFile = Join-Path $tempCfg "state\think_readonly\$cid.mode"
    $modeVal = if (Test-Path $modeFile) { (Get-Content -Raw -Encoding UTF8 $modeFile).Trim() } else { "" }
    Assert-Condition ($preOut -eq "{}" -and $modeVal -eq "planner") "37. /planner PreInvocation salt-okunur .mode durumunu baslatmali" "PreOut=$preOut | Mode=$modeVal"

    # write_file -> DENY
    $writeDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "plan" } }
    }
    Assert-Condition ($writeDeny -match '"decision"\s*:\s*"deny"') "38. /planner oturumunda write_file engellenmeli (deny)" "Stdout=$writeDeny"

    # invoke_subagent (self vs research)
    $subSelfDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "self"; Prompt = "kod yaz" } }
    }
    $subResearchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
    }
    Assert-Condition (($subSelfDeny -match '"decision"\s*:\s*"deny"') -and ($subResearchAllow -match '"decision"\s*:\s*"allow"')) "39. /planner oturumunda yazabilen subagent (self) deny, research allow olmali" "Self=$subSelfDeny | Research=$subResearchAllow"

    # run_command (git status allow vs Set-Content deny)
    $cmdAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    $cmdDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "Set-Content -Path a.txt -Value hi" } }
    }
    Assert-Condition (($cmdAllow -match '"decision"\s*:\s*"allow"') -and ($cmdDeny -match '"decision"\s*:\s*"deny"')) "40. /planner oturumunda salt-okunur git status allow, Set-Content deny olmali" "Allow=$cmdAllow | Deny=$cmdDeny"

    # /pro komutuyla mod cikisi -> .mode silinmeli ve write_file allow olmali
    $exitPre = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/pro plani uygula"
    }
    $writeAfterExit = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/pro plani uygula"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition ((-not (Test-Path $modeFile)) -and ($writeAfterExit -match '"decision"\s*:\s*"allow"')) "41. /pro gecisinde /planner salt-okunur kilidi temizlenmeli" "ModeExists=$(Test-Path $modeFile) | WriteAllow=$writeAfterExit"
} finally {
    $env:VIGILES_CONFIG_DIR = $prevVigilesCfg
    Remove-Item -Path $tempCfg -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "----------------------------------------------------------" -ForegroundColor Cyan
if ($failures -eq 0) {
    Write-Host "TUM TESTLER BASARIYLA GECTI! (0 Hata)" -ForegroundColor Green
    exit 0
} else {
    Write-Host "$failures TEST BASARISIZ OLDU!" -ForegroundColor Red
    exit 1
}
