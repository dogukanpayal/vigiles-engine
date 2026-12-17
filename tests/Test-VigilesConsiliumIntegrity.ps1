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

    # Sabit Sablon / Kota Kaldirma, Kritik Risk, Esnek Mermaid, Zorunlu ask_question & Tek Tur Kilit
    $noRigidTemplates = ($content -notmatch 'Format A|Format B|Katmanlı Sunum|Kaçış Vanası|15–25 satır|Önce 3–5 Satır Özet')
    $hasNaturalFlow = ($content -match 'Sabit Şablon ve Kota Yok|Şablonsuz Doğal Sunum') -and ($content -match 'Yalnızca Gerçek ve Kritik Risklerde') -and ($content -match 'Esnek Mermaid')
    Assert-Condition ($noRigidTemplates -and $hasNaturalFlow) "24. Kural: Sabit sablon/kota kaldirilmis, kritik-risk odakli ve esnek Mermaid aktif olmali" "Rigid=$noRigidTemplates | Natural=$hasNaturalFlow"
    Assert-Condition ($content -match 'Sıfır Jargon' -and $content -match 'Sade Türkçe') "25. Kural: Sifir Jargon ve Sade Turkce" "Sifir jargon veya sade Turkce kurali eksik"
    $hasInteractiveAsk = ($content -match 'ask_question') -and ($content -match 'Zorunlu Etkileşimli Şıklı Pencere') -and ($content -match 'Yalnızca Soru Gerektiğinde Aç') -and ($content -match 'Tek Tur')
    Assert-Condition $hasInteractiveAsk "26. Kural: Kosullu zorunlu ask_question sikli soru penceresi ve Tek Tur kilit" "InteractiveAsk=$hasInteractiveAsk"
    $hasSmartRouting = ($content -match '/lite') -and ($content -match '/planner') -and ($content -match '1–2 dosyalık') -and ($content -match 'şüphe/risk|şüpheli')
    Assert-Condition $hasSmartRouting "26b. /thinkdeep akilli yonlendirme (1-2 dosyalik basit iste /lite, karmasik/suphelide /planner)" "SmartRouting=$hasSmartRouting"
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

    $hasDualPlan = ($pContent -match 'implementation_plan\.md') -and ($pContent -match 'RequestFeedback:\s*false') -and ($pContent -match 'hiçbir format, bölüm, madde veya satır/uzunluk kotası uygulanmaz')
    $hasCondRiskAndAsk = ($pContent -match 'yalnızca gerçekten gerekli ve kritikse') -and ($pContent -match 'ask_question') -and ($pContent -match 'Yalnızca Soru Gerektiğinde Aç')
    $archFile = Join-Path $ws "core\skills\pro\personas\lead-architect.md"
    $archHasImplPlan = (Test-Path $archFile) -and ((Get-Content -Raw -Encoding UTF8 $archFile) -match 'implementation_plan\.md')
    Assert-Condition ($hasDualPlan -and $hasCondRiskAndAsk -and $archHasImplPlan) "34b. /planner ikili plan (implementation_plan.md + RequestFeedback:false), kosullu risk/ask_question ve lead-architect baglantisi" "DualPlan=$hasDualPlan | CondRiskAsk=$hasCondRiskAndAsk | ArchImplPlan=$archHasImplPlan"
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

# 6. Fonksiyonel Salt-Okunur Kanca Testi (Tek Tur /thinkdeep & /planner vs Kalici /think, izole temp config ile)
$tempCfg = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_consilium_guard_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
$prevVigilesCfg = $env:VIGILES_CONFIG_DIR
$env:VIGILES_CONFIG_DIR = $tempCfg
try {
    New-Item -ItemType Directory -Path $tempCfg -Force | Out-Null
    $cid = "test-planner-guard-001"
    $modeFile = Join-Path $tempCfg "state\think_readonly\$cid.mode"

    # 37. /thinkdeep ve /planner PreInvocation -> .mode olusturmamali (tek turluk kilit)
    $preTdOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/thinkdeep mimariyi analiz et"
    }
    $prePlOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
    }
    Assert-Condition ($preTdOut -eq "{}" -and $prePlOut -eq "{}" -and (-not (Test-Path $modeFile))) "37. /thinkdeep ve /planner PreInvocation kalici .mode dosyasi olusturmamali" "PreTd=$preTdOut | PrePl=$prePlOut | ModeExists=$(Test-Path $modeFile)"

    # 38. /thinkdeep aktif turunda write_file & self deny, research & git status allow, sonraki duz mesajda allow
    $tdWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkdeep mimariyi analiz et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "plan" } }
    }
    $tdSubSelfDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkdeep mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "self"; Prompt = "kod yaz" } }
    }
    $tdSubResearchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkdeep mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
    }
    $tdWriteNextAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "tamam simdi bunu uygula"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($tdWriteDeny -match '"decision"\s*:\s*"deny"') -and ($tdSubSelfDeny -match '"decision"\s*:\s*"deny"') -and ($tdSubResearchAllow -match '"decision"\s*:\s*"allow"') -and ($tdWriteNextAllow -match '"decision"\s*:\s*"allow"')) "38. /thinkdeep aktif turunda write/self deny, research allow ve sonraki duz mesajda otomatik allow olmali" "WriteDeny=$tdWriteDeny | Self=$tdSubSelfDeny | Research=$tdSubResearchAllow | Next=$tdWriteNextAllow"

    # 39. /planner aktif turunda salt-okunur araclar allow, mutasyon deny ve sonraki duz mesajda allow
    $plWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "plan" } }
    }
    $plCmdAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    $plCmdDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "Set-Content -Path a.txt -Value hi" } }
    }
    $plNextAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($plWriteDeny -match '"decision"\s*:\s*"deny"') -and ($plCmdAllow -match '"decision"\s*:\s*"allow"') -and ($plCmdDeny -match '"decision"\s*:\s*"deny"') -and ($plNextAllow -match '"decision"\s*:\s*"allow"')) "39. /planner aktif turunda git status allow, write/Set-Content deny ve sonraki duz mesajda allow olmali" "Write=$plWriteDeny | CmdAllow=$plCmdAllow | CmdDeny=$plCmdDeny | Next=$plNextAllow"

    # 40. /think kalici kilidi (.mode = think), /compact devami ve /think -> /thinkdeep gecisinde .mode temizligi
    $preThinkOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/think kafam karisti"
    }
    $thinkModeVal = if (Test-Path $modeFile) { (Get-Content -Raw -Encoding UTF8 $modeFile).Trim() } else { "" }
    $thinkPersistDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $thinkCompactDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/compact"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $switchToTdPre = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/thinkdeep simdi incele"
    }
    $modeAfterSwitch = Test-Path $modeFile
    $tdAfterSwitchDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkdeep simdi incele"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $plainAfterSwitchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($preThinkOut -eq "{}") -and ($thinkModeVal -eq "think") -and ($thinkPersistDeny -match '"decision"\s*:\s*"deny"') -and ($thinkCompactDeny -match '"decision"\s*:\s*"deny"') -and (-not $modeAfterSwitch) -and ($tdAfterSwitchDeny -match '"decision"\s*:\s*"deny"') -and ($plainAfterSwitchAllow -match '"decision"\s*:\s*"allow"')) "40. /think kalici kalmali, /think -> /thinkdeep gecisinde .mode temizlenip tek tura donmeli" "Mode=$thinkModeVal | PersistDeny=$thinkPersistDeny | ModeAfter=$modeAfterSwitch | PlainAllow=$plainAfterSwitchAllow"

    # 41. Diskteki eski 'thinkdeep'/'planner' .mode kalintilari yok sayilip temizlenmeli + /pro gecisinde /think temizlenmeli
    $stateDirPath = Split-Path $modeFile -Parent
    if (-not (Test-Path $stateDirPath)) { New-Item -ItemType Directory -Path $stateDirPath -Force | Out-Null }
    [System.IO.File]::WriteAllText($modeFile, "thinkdeep", [System.Text.Encoding]::UTF8)
    $legacyPlainAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $legacyCleaned = -not (Test-Path $modeFile)

    [System.IO.File]::WriteAllText($modeFile, "planner", [System.Text.Encoding]::UTF8)
    $legacyCompactAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/compact"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $legacyPlannerCleaned = -not (Test-Path $modeFile)

    $null = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/think son kontrol"
    }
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
    Assert-Condition (($legacyPlainAllow -match '"decision"\s*:\s*"allow"') -and $legacyCleaned -and ($legacyCompactAllow -match '"decision"\s*:\s*"allow"') -and $legacyPlannerCleaned -and (-not (Test-Path $modeFile)) -and ($writeAfterExit -match '"decision"\s*:\s*"allow"')) "41. Eski thinkdeep/planner .mode kalintilari gormezden gelinip temizlenmeli ve /pro /think kilidini acmali" "LegacyPlain=$legacyPlainAllow | LegacyCompact=$legacyCompactAllow | WriteExit=$writeAfterExit"

    # 42. /planner oturumunda yalnizca <artifactDirectoryPath>/implementation_plan.md yazimina izin verilmeli (pozitif + alternatif argumanlar + cid fallback)
    $tempArtDir = Join-Path $tempCfg "artifacts\$cid"
    New-Item -ItemType Directory -Path $tempArtDir -Force | Out-Null
    $implPlanBackslash = Join-Path $tempArtDir "implementation_plan.md"
    $implPlanFwd = $implPlanBackslash.Replace('\', '/')
    $implPlanUpper = Join-Path $tempArtDir "IMPLEMENTATION_PLAN.MD"
    $cidFallbackPlan = Join-Path $HOME ".gemini\antigravity\brain\$cid\implementation_plan.md"

    $plImplWriteAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        artifactDirectoryPath = $tempArtDir
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "write_file"; args = @{ Path = $implPlanBackslash; Content = "# Plan" } }
    }
    $plImplEditFwdAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        artifactDirectoryPath = $tempArtDir
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "edit_file"; args = @{ Path = $implPlanFwd; Target = "# Plan"; Replacement = "# Plan v2" } }
    }
    $plTargetFileAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        artifactDirectoryPath = $tempArtDir
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "write_to_file"; args = @{ TargetFile = $implPlanUpper; CodeContent = "# Plan" } }
    }
    $plLowerPathAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        artifactDirectoryPath = $tempArtDir
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "replace_file_content"; args = @{ target_file = $implPlanBackslash } }
    }
    $plCidFallbackAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        artifactDirectoryPath = ""
        lastUserInput = "/planner yeni modulu planla"
        toolCall = @{ name = "write_file"; args = @{ path = $cidFallbackPlan; Content = "# Fallback" } }
    }
    Assert-Condition (($plImplWriteAllow -match '"decision"\s*:\s*"allow"') -and ($plImplEditFwdAllow -match '"decision"\s*:\s*"allow"') -and ($plTargetFileAllow -match '"decision"\s*:\s*"allow"') -and ($plLowerPathAllow -match '"decision"\s*:\s*"allow"') -and ($plCidFallbackAllow -match '"decision"\s*:\s*"allow"')) "42. /planner turunda implementation_plan.md (Path/TargetFile/path/target_file, buyuk-kucuk harf ve cid fallback) allow olmali" "Write=$plImplWriteAllow | EditFwd=$plImplEditFwdAllow | TargetFile=$plTargetFileAllow | Lower=$plLowerPathAllow | CidFb=$plCidFallbackAllow"

    # 43. implementation_plan.md istisnasi sinir/guvenlik testleri (traversal, surucu-goreli, nokta/bosluk, coklu arg atlatma, prefix, run_command, diger modlar -> hepsi deny)
    $negCases = @(
        @{ Name = "proje ici implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "C:\temp\project\implementation_plan.md"; Content = "x" } },
        @{ Name = "artifact icinde DURUM.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = (Join-Path $tempArtDir "DURUM.md"); Content = "x" } },
        @{ Name = "artifact alt klasor implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = (Join-Path $tempArtDir "sub\implementation_plan.md"); Content = "x" } },
        @{ Name = "prefix hilesi implementation_plan.md.bak"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "$implPlanBackslash.bak"; Content = "x" } },
        @{ Name = "delete_file implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "delete_file"; Args = @{ Path = $implPlanBackslash } },
        @{ Name = "apply_patch implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "apply_patch"; Args = @{ Path = $implPlanBackslash } },
        @{ Name = "run_command Set-Content implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "run_command"; Args = @{ CommandLine = "Set-Content -Path `"$implPlanBackslash`" -Value x" } },
        @{ Name = "hedef path traversal (..)"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "$tempArtDir\sub\..\implementation_plan.md"; Content = "x" } },
        @{ Name = "artifactDirectoryPath ici traversal (..)"; Input = "/planner planla"; Art = "$tempArtDir\..\project"; Cid = $cid; Tool = "write_file"; Args = @{ Path = (Join-Path (Split-Path $tempArtDir -Parent) "project\implementation_plan.md"); Content = "x" } },
        @{ Name = "surucu-goreli koksuz yol (\implementation_plan.md)"; Input = "/planner planla"; Art = "C:\"; Cid = $cid; Tool = "write_file"; Args = @{ Path = "\implementation_plan.md"; Content = "x" } },
        @{ Name = "surucu-goreli C:implementation_plan.md"; Input = "/planner planla"; Art = (Get-Location).Path; Cid = $cid; Tool = "write_file"; Args = @{ Path = "C:implementation_plan.md"; Content = "x" } },
        @{ Name = "sondaki nokta hilesi (implementation_plan.md.)"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "$implPlanBackslash."; Content = "x" } },
        @{ Name = "sondaki bosluk hilesi (implementation_plan.md )"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "$implPlanBackslash "; Content = "x" } },
        @{ Name = "NTFS ADS hilesi (::$DATA)"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "${implPlanBackslash}::`$DATA"; Content = "x" } },
        @{ Name = "coklu arguman atlatma (Path + farkli TargetFile)"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_to_file"; Args = @{ Path = $implPlanBackslash; TargetFile = "C:\temp\evil.txt"; CodeContent = "x" } },
        @{ Name = "goreli yol implementation_plan.md"; Input = "/planner planla"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = "implementation_plan.md"; Content = "x" } },
        @{ Name = "bos artifact + traversal cid"; Input = "/planner planla"; Art = ""; Cid = "../evil"; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } },
        @{ Name = "/thinkdeep turunda implementation_plan.md"; Input = "/thinkdeep incele"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } },
        @{ Name = "/think turunda implementation_plan.md"; Input = "/think incele"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } }
    )
    $negFails = @()
    foreach ($nc in $negCases) {
        $res = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $nc.Cid
            artifactDirectoryPath = $nc.Art
            lastUserInput = $nc.Input
            toolCall = @{ name = $nc.Tool; args = $nc.Args }
        }
        if ($res -notmatch '"decision"\s*:\s*"deny"') {
            $negFails += "$($nc.Name) ($res)"
        }
    }
    Assert-Condition ($negFails.Count -eq 0) "43. implementation_plan.md istisnasi disindaki tum yollar, traversal, surucu-goreli, coklu-arg ve /think-/thinkdeep modlari reddedilmeli (19/19 deny)" ("Kaciranlar: " + ($negFails -join "; "))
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
