# Test-VigilesConsiliumIntegrity.ps1
# Vigiles ThinkQuick (/thinkquick), Think (/think, /t), Planner (/planner) & Summary (/summary) Butunluk, Salt-Okunur Kanca ve 19-Eleman Senkron Testi

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$ws = Split-Path -Parent $PSScriptRoot
$isWorktree = ($ws -match '[\\/]\.worktrees[\\/]pro-') -or (Test-Path -LiteralPath (Join-Path $ws ".git") -PathType Leaf)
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
Write-Host "VIGILES THINKQUICK, THINK (/t), PLANNER & SUMMARY BUTUNLUK TESTI" -ForegroundColor Yellow
Write-Host "==========================================================" -ForegroundColor Cyan

# 1. Dosya Varlik ve Eski Kalinti Temizligi Testleri
$coreThink = Join-Path $coreSkills "think\SKILL.md"
$coreThinkQuick = Join-Path $coreSkills "thinkquick\SKILL.md"
$coreT = Join-Path $coreSkills "t\SKILL.md"
$coreThinkDeepDir = Join-Path $coreSkills "thinkdeep"
$corePlanner = Join-Path $coreSkills "planner\SKILL.md"
$coreSummary = Join-Path $coreSkills "summary\SKILL.md"

$globalThink = Join-Path $globalConfig "think\SKILL.md"
$globalThinkQuick = Join-Path $globalConfig "thinkquick\SKILL.md"
$globalT = Join-Path $globalConfig "t\SKILL.md"
$globalThinkDeepDir = Join-Path $globalConfig "thinkdeep"
$globalPlanner = Join-Path $globalConfig "planner\SKILL.md"
$globalSummary = Join-Path $globalConfig "summary\SKILL.md"

$coreGuard = Join-Path $coreScripts "think_readonly_guard.ps1"
$globalGuard = Join-Path $globalScripts "think_readonly_guard.ps1"
$coreHooks = Join-Path $ws "core\hooks.json"
$globalHooks = Join-Path $HOME ".gemini\config\hooks.json"

Assert-Condition (Test-Path $coreThink) "1. Core think/SKILL.md varligi" "Dosya bulunamadi: $coreThink"
Assert-Condition (Test-Path $coreThinkQuick) "2. Core thinkquick/SKILL.md varligi" "Dosya bulunamadi: $coreThinkQuick"
Assert-Condition (Test-Path $corePlanner) "3. Core planner/SKILL.md varligi" "Dosya bulunamadi: $corePlanner"
Assert-Condition (Test-Path $coreGuard) "4. Core think_readonly_guard.ps1 varligi" "Dosya bulunamadi: $coreGuard"
Assert-Condition (Test-Path $coreT) "4b. Core t/SKILL.md varligi" "Dosya bulunamadi: $coreT"
Assert-Condition (Test-Path $coreSummary) "4c. Core summary/SKILL.md varligi" "Dosya bulunamadi: $coreSummary"
Assert-Condition (-not (Test-Path $coreThinkDeepDir)) "5. Negatif kontrol: core/skills/thinkdeep klasoru bulunmamali" "Emekli klasor hala mevcut: $coreThinkDeepDir"

$syncFilesOk = $false
$syncCleanupOk = $false
$syncHooksOk = $false
$syncHashOk = $false
$coreHooksRaw = if (Test-Path $coreHooks) { Get-Content -Raw -Encoding UTF8 $coreHooks } else { "" }

if ($isWorktree) {
    $tempInstallCfg = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_consilium_install_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
    $prevInstallCfg = $env:VIGILES_CONFIG_DIR
    try {
        New-Item -ItemType Directory -Path (Join-Path $tempInstallCfg "skills\thinkdeep"), (Join-Path $tempInstallCfg "state\think_readonly") -Force | Out-Null
        $utf8NoBomSeed = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $tempInstallCfg "skills\thinkdeep\SKILL.md"), "legacy thinkdeep", $utf8NoBomSeed)
        [System.IO.File]::WriteAllText((Join-Path $tempInstallCfg "state\think_readonly\legacy.mode"), "think", $utf8NoBomSeed)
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
        [System.IO.File]::WriteAllText((Join-Path $tempInstallCfg "hooks.json"), $seedHooksJson, $utf8NoBomSeed)

        $env:VIGILES_CONFIG_DIR = $tempInstallCfg
        & { param($installerPath) & $installerPath } (Join-Path $ws "install.ps1") 6>$null | Out-Null

        $tmpThink = Join-Path $tempInstallCfg "skills\think\SKILL.md"
        $tmpThinkQuick = Join-Path $tempInstallCfg "skills\thinkquick\SKILL.md"
        $tmpT = Join-Path $tempInstallCfg "skills\t\SKILL.md"
        $tmpPlanner = Join-Path $tempInstallCfg "skills\planner\SKILL.md"
        $tmpSummary = Join-Path $tempInstallCfg "skills\summary\SKILL.md"
        $tmpGuard = Join-Path $tempInstallCfg "scripts\think_readonly_guard.ps1"
        $tmpHooksPath = Join-Path $tempInstallCfg "hooks.json"

        $syncFilesOk = (Test-Path $tmpThink) -and (Test-Path $tmpThinkQuick) -and (Test-Path $tmpT) -and (Test-Path $tmpPlanner) -and (Test-Path $tmpSummary) -and (Test-Path $tmpGuard)
        $syncCleanupOk = (-not (Test-Path (Join-Path $tempInstallCfg "skills\thinkdeep"))) -and (-not (Test-Path (Join-Path $tempInstallCfg "state\think_readonly\legacy.mode")))

        if ($syncFilesOk) {
            $syncHashOk = ((Get-FileHash $coreThink -Algorithm SHA256).Hash -eq (Get-FileHash $tmpThink -Algorithm SHA256).Hash) -and
                          ((Get-FileHash $coreThinkQuick -Algorithm SHA256).Hash -eq (Get-FileHash $tmpThinkQuick -Algorithm SHA256).Hash) -and
                          ((Get-FileHash $coreT -Algorithm SHA256).Hash -eq (Get-FileHash $tmpT -Algorithm SHA256).Hash) -and
                          ((Get-FileHash $corePlanner -Algorithm SHA256).Hash -eq (Get-FileHash $tmpPlanner -Algorithm SHA256).Hash) -and
                          ((Get-FileHash $coreSummary -Algorithm SHA256).Hash -eq (Get-FileHash $tmpSummary -Algorithm SHA256).Hash) -and
                          ((Get-FileHash $coreGuard -Algorithm SHA256).Hash -eq (Get-FileHash $tmpGuard -Algorithm SHA256).Hash)
        }
        if (Test-Path $tmpHooksPath) {
            $tmpHooksObj = (Get-Content -Raw -Encoding UTF8 $tmpHooksPath) | ConvertFrom-Json
            $syncHooksOk = ($coreHooksRaw -match 'think-readonly-guard') -and
                           ($null -ne $tmpHooksObj.PSObject.Properties["custom-user-hook"]) -and
                           ($null -ne $tmpHooksObj.PSObject.Properties["think-readonly-guard"])
        }
    } finally {
        $env:VIGILES_CONFIG_DIR = $prevInstallCfg
        if (Test-Path $tempInstallCfg) { Remove-Item -Path $tempInstallCfg -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Assert-Condition $syncFilesOk "6. Worktree install.ps1 temp config altina think/thinkquick/t/planner/summary/guard dosyalarini kurmali" "Temp dosyalardan biri eksik"
    Assert-Condition $syncCleanupOk "7. Worktree install.ps1 eski skills/thinkdeep ve state/think_readonly/legacy.mode kalintilarini silmeli" "Legacy thinkdeep veya legacy.mode temizlenmedi"
} else {
    $syncFilesOk = (Test-Path $globalThink) -and (Test-Path $globalThinkQuick) -and (Test-Path $globalT) -and (Test-Path $globalPlanner) -and (Test-Path $globalSummary) -and (Test-Path $globalGuard)
    $syncCleanupOk = -not (Test-Path $globalThinkDeepDir)
    if ($syncFilesOk -and (Test-Path $coreThink) -and (Test-Path $coreThinkQuick) -and (Test-Path $coreT) -and (Test-Path $corePlanner) -and (Test-Path $coreSummary) -and (Test-Path $coreGuard)) {
        $syncHashOk = ((Get-FileHash $coreThink -Algorithm SHA256).Hash -eq (Get-FileHash $globalThink -Algorithm SHA256).Hash) -and
                      ((Get-FileHash $coreThinkQuick -Algorithm SHA256).Hash -eq (Get-FileHash $globalThinkQuick -Algorithm SHA256).Hash) -and
                      ((Get-FileHash $coreT -Algorithm SHA256).Hash -eq (Get-FileHash $globalT -Algorithm SHA256).Hash) -and
                      ((Get-FileHash $corePlanner -Algorithm SHA256).Hash -eq (Get-FileHash $globalPlanner -Algorithm SHA256).Hash) -and
                      ((Get-FileHash $coreSummary -Algorithm SHA256).Hash -eq (Get-FileHash $globalSummary -Algorithm SHA256).Hash) -and
                      ((Get-FileHash $coreGuard -Algorithm SHA256).Hash -eq (Get-FileHash $globalGuard -Algorithm SHA256).Hash)
    }
    if ((Test-Path $coreHooks) -and (Test-Path $globalHooks)) {
        $globalHooksRaw = Get-Content -Raw -Encoding UTF8 $globalHooks
        $syncHooksOk = ($coreHooksRaw -match 'think-readonly-guard') -and ($globalHooksRaw -match 'think-readonly-guard')
    }
    Assert-Condition $syncFilesOk "6. Global ~/.gemini/config think/thinkquick/t/planner/summary/guard dosya varligi" "Global dosyalardan biri eksik (install.ps1 calistirilmali)"
    Assert-Condition $syncCleanupOk "7. Global ~/.gemini/config/skills/thinkdeep kalintisi bulunmamali" "Emekli klasor hala mevcut: $globalThinkDeepDir"
}

# 2. Hizli Dusunme (/thinkquick) Denetimi
if (Test-Path $coreThinkQuick) {
    $tqContent = Get-Content -Raw -Encoding UTF8 $coreThinkQuick
    Assert-Condition ($tqContent -match 'name:\s*thinkquick') "8. /thinkquick frontmatter name: thinkquick" "Frontmatter'da name: thinkquick yok"
    Assert-Condition (($tqContent -match '(?<![a-zA-Z])/think(?![a-zA-Z])') -and ($tqContent -match '/planner')) "9. /thinkquick -> /think & /planner yonlendirmesi" "/think veya /planner yonlendirmesi eksik"
    Assert-Condition (($tqContent -match 'think-readonly-guard') -and ($tqContent -match 'Tek Tur')) "10. /thinkquick tek turluk think-readonly-guard korumasi" "think-readonly-guard veya Tek Tur tanimi eksik"
    Assert-Condition (($tqContent -match '/pro') -and ($tqContent -match '/lite')) "11. /thinkquick -> /pro ve /lite devir koprusu" "/pro veya /lite yonlendirmesi eksik"
    Assert-Condition ($tqContent -notmatch '/(mind|sor|thinkdeep)\b') "12. Negatif kontrol: /thinkquick icinde /mind, /sor ve /thinkdeep bulunmamali" "Emekli komut referansi (/mind, /sor veya /thinkdeep) bulundu"
}

# 3. Vigiles Think / Consilium (/think) Plansiz Analiz Denetimi
if (Test-Path $coreThink) {
    $content = Get-Content -Raw -Encoding UTF8 $coreThink

    Assert-Condition ($content -match 'name:\s*think') "13. /think frontmatter name: think" "Frontmatter'da name: think yok"
    Assert-Condition ($content -match 'Strict Read-Only' -or $content -match 'SIFIR DOSYA YAZMA') "14. Anayasa: Sifir Dosya Yazma & Kod Dokunulmazligi" "Strict Read-Only ilkesi eksik"
    Assert-Condition ($content -match 'think-readonly-guard') "15. /think think-readonly-guard kancasi" "think-readonly-guard belirtilmemis"

    # 4 Cekirdek Dusunce Rolu (Bas Stratejist /think icinden cikarilmis olmali)
    Assert-Condition ($content -match 'SOKRATES' -or $content -match 'Sokrates') "16. Rol: Sokrates (Dugum Cozucu)" "Sokrates rolu eksik"
    Assert-Condition ($content -match 'Deep Scout' -or $content -match 'ARAŞTIRMACI' -or $content -match 'ARASTIRMACI' -or $content -match 'Archaeologist') "17. Rol: Bas Arastirmaci (Deep Scout)" "Arastirmaci rolu eksik"
    Assert-Condition ($content -match "Adversary" -or $content -match "Devil" -or $content -match "AVUKATI" -or $content -match "AVUKAT") "18. Rol: Seytanin Avukati (Adversary)" "Seytanin Avukati rolu eksik"
    Assert-Condition ($content -match 'FEYNMAN' -or $content -match 'Feynman') "19. Rol: Feynman (Gorsellestirici)" "Feynman rolu eksik"
    Assert-Condition ($content -notmatch 'BAŞ STRATEJİST|Roadmap Crafter') "20. /think icinde Bas Stratejist / Yol Haritasi rolu olmamali" "think icinde hala Stratejist/Roadmap rolu bulundu"

    # Uygulama Plani Yasagi & /planner Yonlendirmesi
    $hasNoPlanRule = ($content -match 'UYGULAMA PLANI YASAĞI|No Unsolicited Implementation Plan') -and ($content -match '/planner')
    $noHandoffSpecInThink = ($content -notmatch '\*\*Vites:\*\*') -and ($content -notmatch '\*\*Model:\*\*') -and ($content -notmatch 'Faz 1 \(İlk Adım\)')
    Assert-Condition ($hasNoPlanRule -and $noHandoffSpecInThink) "21. /think plan yasagi & /planner koprusu (Vites/Model/Faz1 yok)" "Plan yasagi eksik veya think icinde hala teslimat plani sablonu var"

    # 3 Temel Dusunce Senaryosu & 19 Elemanli Kadro
    Assert-Condition ($content -match 'Kafa Kar' -and $content -match 'Kıyaslama|Artı / Eksi' -and $content -match 'Röntgen|Sensemaking') "22. 3 Temel Dusunce Senaryosu" "Senaryolardan biri eksik"
    Assert-Condition ($content -match '19 Elemanlı Kadro' -and $content -notmatch '20 Elemanlı Kadro') "23. 19 Elemanlı Kadro guncellemesi" "think/SKILL.md hala 20 Elemanli Kadro iceriyor"

    # Sabit Sablon / Kota Kaldirma, Kritik Risk, Esnek Mermaid, Zorunlu ask_question & Tek Tur Kilit
    $noRigidTemplates = ($content -notmatch 'Format A|Format B|Katmanlı Sunum|Kaçış Vanası|15–25 satır|Önce 3–5 Satır Özet')
    $hasNaturalFlow = ($content -match 'Sabit Şablon ve Kota Yok|Şablonsuz Doğal Sunum') -and ($content -match 'Yalnızca Gerçek ve Kritik Risklerde') -and ($content -match 'Esnek Mermaid')
    Assert-Condition ($noRigidTemplates -and $hasNaturalFlow) "24. Kural: Sabit sablon/kota kaldirilmis, kritik-risk odakli ve esnek Mermaid aktif olmali" "Rigid=$noRigidTemplates | Natural=$hasNaturalFlow"
    Assert-Condition ($content -match 'Sıfır Jargon' -and $content -match 'Sade Türkçe') "25. Kural: Sifir Jargon ve Sade Turkce" "Sifir jargon veya sade Turkce kurali eksik"
    $hasInteractiveAsk = ($content -match 'ask_question') -and ($content -match 'Zorunlu Etkileşimli Şıklı Pencere') -and ($content -match 'Yalnızca Soru Gerektiğinde Aç') -and ($content -match 'Tek Tur')
    Assert-Condition $hasInteractiveAsk "26. Kural: Kosullu zorunlu ask_question sikli soru penceresi ve Tek Tur kilit" "InteractiveAsk=$hasInteractiveAsk"
    $hasSmartRouting = ($content -match '/lite') -and ($content -match '/planner') -and ($content -match '1–2 dosyalık') -and ($content -match 'şüphe/risk|şüpheli')
    $noThinkDeepInThink = ($content -notmatch '/thinkdeep\b')
    Assert-Condition ($hasSmartRouting -and $noThinkDeepInThink) "26b. /think akilli yonlendirme (1-2 dosyalik basit iste /lite, karmasik/suphelide /planner) ve sifir /thinkdeep referansi" "SmartRouting=$hasSmartRouting | NoThinkDeep=$noThinkDeepInThink"
    Assert-Condition ($content -match '(?s)\A---.*?description:.*?/t(?![a-zA-Z0-9_-]).*?---') "26c. /think frontmatter description icinde /t kisayolu yer almali" "think/SKILL.md description alaninda /t eksik"
}

# 3b. /t Ince Yonlendirici (Thin Alias -> /think) Denetimi
if (Test-Path $coreT) {
    $tContent = Get-Content -Raw -Encoding UTF8 $coreT
    Assert-Condition ($tContent -match '(?s)\A---.*?name:\s*t[ \t]*\r?\n.*?---') "26d. /t frontmatter name: t" "t/SKILL.md frontmatter'da name: t yok"
    $tHasThinkRef = ($tContent -match 'think[\\/]SKILL\.md') -and ($tContent -match '/t(?![a-zA-Z0-9_-])') -and ($tContent -notmatch 'thinkdeep')
    $tNoProtocolDump = ($tContent -notmatch '19 Elemanlı Kadro|BAŞ MİMAR')
    Assert-Condition ($tHasThinkRef -and $tNoProtocolDump) "26e. /t tek-kaynak ince yonlendirici olmali (think/SKILL.md referansi var, thinkdeep ve kopya protokol yok)" "ThinkRef=$tHasThinkRef | NoDup=$tNoProtocolDump"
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
    $plannerBridgeOk = ($pContent -match '(?<![a-zA-Z])/think(?![a-zA-Z])') -and ($pContent -match '/thinkquick\b') -and ($pContent -notmatch '/thinkdeep\b')
    Assert-Condition $plannerBridgeOk "34c. /planner icinde /think & /thinkquick referanslari bulunmali ve /thinkdeep olmamali" "BridgeOk=$plannerBridgeOk"
}

# 4b. Vigiles Summary (/summary) Icerik, Kapsam ve Anayasa Denetimi
if (Test-Path $coreSummary) {
    $sContent = Get-Content -Raw -Encoding UTF8 $coreSummary
    $sFrontmatterOk = ($sContent -match '(?s)\A---.*?name:\s*summary[ \t]*\r?\n.*?---') -and ($sContent -match '(?s)\A---.*?description:.*?/summary.*?---')
    $sZeroToolOk = ($sContent -match 'Sıfır Araç Çağrısı') -and ($sContent -match 'think-readonly-guard') -and ($sContent -match 'hiçbir araç çağırma')
    $sFormatAndLangOk = ($sContent -match '20–25 satır') -and ($sContent -match 'Esnek Kısa') -and ($sContent -match 'Sade Günlük Türkçe|Sıfır Jargon')
    $sScopeAndEmptyOk = ($sContent -match 'bir önceki son asistan yanıtını') -and ($sContent -match 'sadece riskler') -and ($sContent -match 'tüm sohbet') -and ($sContent -match 'önceki bir asistan yanıtı yokken')
    $sCompactAndThinkOk = ($sContent -match '/compact') -and ($sContent -match '(?<![a-zA-Z])/think(?![a-zA-Z])') -and ($sContent -notmatch '/thinkdeep\b')
    $sNoExtraAliasDir = (-not (Test-Path (Join-Path $coreSkills "s\SKILL.md")))
    Assert-Condition ($sFrontmatterOk -and $sZeroToolOk -and $sFormatAndLangOk -and $sScopeAndEmptyOk -and $sCompactAndThinkOk -and $sNoExtraAliasDir) "34d. /summary frontmatter, sifir arac, 20-25 satir esnek-kisa, sade Turkce, kapsam, /compact-/think uyumu ve sifir /thinkdeep (ek takma ad klasoru yok)" "Fm=$sFrontmatterOk | ZeroTool=$sZeroToolOk | Fmt=$sFormatAndLangOk | Scope=$sScopeAndEmptyOk | Compact=$sCompactAndThinkOk | NoAlias=$sNoExtraAliasDir"
}

# 5. Hooks, Dosya Senkronizasyonu ve UTF-8 BOM
Assert-Condition $syncHooksOk "35. hooks.json think-readonly-guard kaydi (ve worktree ozel kanca korunumu)" "hooks.json icinde think-readonly-guard veya custom hook eksik"
Assert-Condition $syncHashOk "36. Core ve Hedef think/thinkquick/t/planner/summary/guard SHA-256 dosya eslesmesi" "core ve hedef dosyalar farkli (install.ps1 calistirilmali)"

$bomTargets = @(
    $coreGuard,
    (Join-Path $coreScripts "vigiles_session_hook.ps1"),
    (Join-Path $coreScripts "command_watchdog.ps1"),
    (Join-Path $ws "install.ps1"),
    $PSCommandPath
)
$bomFails = @()
foreach ($bt in $bomTargets) {
    if (-not (Test-Path $bt)) { $bomFails += "missing:$bt"; continue }
    $bytes = [System.IO.File]::ReadAllBytes($bt)
    if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
        $bomFails += "no-bom:$bt"
    }
}
Assert-Condition ($bomFails.Count -eq 0) "36d. Degistirilen kanca, install.ps1 ve test betiklerinin UTF-8 BOM (EF BB BF) dogrulamasi" ($bomFails -join "; ")

# 6. Fonksiyonel Salt-Okunur Kanca Testi (Tek Tur /think, /thinkquick, /t, /planner & /summary + Emekli /mind, /sor, /thinkdeep & Legacy .mode Temizligi)
$tempCfg = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_consilium_guard_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
$prevVigilesCfg = $env:VIGILES_CONFIG_DIR
$env:VIGILES_CONFIG_DIR = $tempCfg
try {
    New-Item -ItemType Directory -Path $tempCfg -Force | Out-Null
    $cid = "test-planner-guard-001"
    $modeFile = Join-Path $tempCfg "state\think_readonly\$cid.mode"

    # 37. /think, /thinkquick, /t ve /planner PreInvocation -> {} donmeli ve .mode olusturmamali
    $preThOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/think mimariyi analiz et"
    }
    $preTqOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/thinkquick bu ne demek"
    }
    $preTOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/t mimariyi analiz et"
    }
    $prePlOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/planner yeni modulu planla"
    }
    Assert-Condition ($preThOut -eq "{}" -and $preTqOut -eq "{}" -and $preTOut -eq "{}" -and $prePlOut -eq "{}" -and (-not (Test-Path $modeFile))) "37. /think, /thinkquick, /t ve /planner PreInvocation {} donmeli ve .mode olusturmamali" "PreTh=$preThOut | PreTq=$preTqOut | PreT=$preTOut | PrePl=$prePlOut | ModeExists=$(Test-Path $modeFile)"

    # 38. /think aktif turunda write_file & self deny, research & git status allow, sonraki duz mesajda allow
    $thWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/think mimariyi analiz et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "plan" } }
    }
    $thSubSelfDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/think mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "self"; Prompt = "kod yaz" } }
    }
    $thSubResearchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/think mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
    }
    $thGitAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/think mimariyi analiz et"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    $thWriteNextAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "tamam simdi bunu uygula"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($thWriteDeny -match '"decision"\s*:\s*"deny"') -and ($thSubSelfDeny -match '"decision"\s*:\s*"deny"') -and ($thSubResearchAllow -match '"decision"\s*:\s*"allow"') -and ($thGitAllow -match '"decision"\s*:\s*"allow"') -and ($thWriteNextAllow -match '"decision"\s*:\s*"allow"')) "38. /think aktif turunda write/self deny, research & git status allow ve sonraki duz mesajda otomatik allow olmali" "WriteDeny=$thWriteDeny | Self=$thSubSelfDeny | Research=$thSubResearchAllow | Git=$thGitAllow | Next=$thWriteNextAllow"

    # 39. /thinkquick aktif turunda write_file & Set-Content deny, git status & research allow, sonraki mesajda allow + emekli /mind, /sor & /thinkdeep kilitlememeli
    $tqWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkquick hizli soru"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $tqCmdDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkquick hizli soru"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "Set-Content -Path a.txt -Value hi" } }
    }
    $tqGitAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkquick hizli soru"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    $tqSubResearchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkquick hizli soru"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
    }
    $tqNextAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $retiredMindAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/mind ne dusunuyorsun"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $retiredSorAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/sor bu ne"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    $retiredThinkDeepAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $cid
        lastUserInput = "/thinkdeep mimariyi analiz et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($tqWriteDeny -match '"decision"\s*:\s*"deny"') -and ($tqCmdDeny -match '"decision"\s*:\s*"deny"') -and ($tqGitAllow -match '"decision"\s*:\s*"allow"') -and ($tqSubResearchAllow -match '"decision"\s*:\s*"allow"') -and ($tqNextAllow -match '"decision"\s*:\s*"allow"') -and ($retiredMindAllow -match '"decision"\s*:\s*"allow"') -and ($retiredSorAllow -match '"decision"\s*:\s*"allow"') -and ($retiredThinkDeepAllow -match '"decision"\s*:\s*"allow"')) "39. /thinkquick aktif turunda write/Set-Content deny, git/research allow, sonraki mesajda allow ve emekli /mind-/sor-/thinkdeep allow olmali" "Write=$tqWriteDeny | CmdDeny=$tqCmdDeny | Git=$tqGitAllow | Research=$tqSubResearchAllow | Next=$tqNextAllow | Mind=$retiredMindAllow | Sor=$retiredSorAllow | ThinkDeep=$retiredThinkDeepAllow"

    # 40. /planner aktif turunda genel write_file & Set-Content deny, git status allow ve sonraki duz mesajda allow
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
    Assert-Condition (($plWriteDeny -match '"decision"\s*:\s*"deny"') -and ($plCmdAllow -match '"decision"\s*:\s*"allow"') -and ($plCmdDeny -match '"decision"\s*:\s*"deny"') -and ($plNextAllow -match '"decision"\s*:\s*"allow"')) "40. /planner aktif turunda git status allow, write/Set-Content deny ve sonraki duz mesajda allow olmali" "Write=$plWriteDeny | CmdAllow=$plCmdAllow | CmdDeny=$plCmdDeny | Next=$plNextAllow"

    # 41. Diskteki eski .mode kalintilari (think, thinkdeep, planner, mind, sor) yok sayilip silinmeli + /think -> /pro allow olmali
    $stateDirPath = Split-Path $modeFile -Parent
    if (-not (Test-Path $stateDirPath)) { New-Item -ItemType Directory -Path $stateDirPath -Force | Out-Null }
    $legacyFails = @()
    foreach ($legacyVal in @("think", "thinkdeep", "planner", "mind", "sor")) {
        [System.IO.File]::WriteAllText($modeFile, $legacyVal, [System.Text.Encoding]::UTF8)
        $resPlain = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $cid
            lastUserInput = "devam et"
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
        }
        if (($resPlain -notmatch '"decision"\s*:\s*"allow"') -or (Test-Path $modeFile)) {
            $legacyFails += "plain/$legacyVal($resPlain,exists=$(Test-Path $modeFile))"
        }

        [System.IO.File]::WriteAllText($modeFile, $legacyVal, [System.Text.Encoding]::UTF8)
        $resCompact = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $cid
            lastUserInput = "/compact"
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
        }
        if (($resCompact -notmatch '"decision"\s*:\s*"allow"') -or (Test-Path $modeFile)) {
            $legacyFails += "compact/$legacyVal($resCompact,exists=$(Test-Path $modeFile))"
        }
    }

    $null = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $cid
        lastUserInput = "/think son kontrol"
    }
    $null = Invoke-GuardWithStdin $coreGuard @{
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
    Assert-Condition (($legacyFails.Count -eq 0) -and (-not (Test-Path $modeFile)) -and ($writeAfterExit -match '"decision"\s*:\s*"allow"')) "41. Eski think/thinkdeep/planner/mind/sor .mode kalintilari duz mesaj ve /compact ile yok sayilip silinmeli, /think sonrasi /pro allow olmali" ("Hatalar=$($legacyFails -join '; ') | WriteExit=$writeAfterExit")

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
        @{ Name = "/think turunda implementation_plan.md"; Input = "/think incele"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } },
        @{ Name = "/thinkquick turunda implementation_plan.md"; Input = "/thinkquick incele"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } },
        @{ Name = "/t turunda implementation_plan.md"; Input = "/t incele"; Art = $tempArtDir; Cid = $cid; Tool = "write_file"; Args = @{ Path = $implPlanBackslash; Content = "x" } }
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
    Assert-Condition ($negFails.Count -eq 0) "43. implementation_plan.md istisnasi disindaki tum yollar, traversal, surucu-goreli, coklu-arg ve /think-/thinkquick-/t modlari reddedilmeli (20/20 deny)" ("Kaciranlar: " + ($negFails -join "; "))

    # 44. /t PreInvocation {} donmeli ve kalici .mode dosyasi olusturmamali (tek turluk kilit)
    $tCid = "test-t-guard-001"
    $tModeFile = Join-Path $tempCfg "state\think_readonly\$tCid.mode"
    $tStateDir = Split-Path $tModeFile -Parent
    $tTempArtDir = Join-Path $tempCfg "artifacts\$tCid"
    New-Item -ItemType Directory -Path $tTempArtDir, $tStateDir -Force | Out-Null
    $tImplPlanPath = Join-Path $tTempArtDir "implementation_plan.md"

    $preTOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $tCid
        lastUserInput = "/t mimariyi analiz et"
    }
    Assert-Condition ($preTOut -eq "{}" -and (-not (Test-Path $tModeFile))) "44. /t PreInvocation {} donmeli ve kalici .mode dosyasi olusturmamali" "PreT=$preTOut | ModeExists=$(Test-Path $tModeFile)"

    # 45. /t aktif turunda write_file, implementation_plan.md & self deny; research & git status allow; sonraki duz mesajda otomatik allow
    $tWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "/t mimariyi analiz et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "plan" } }
    }
    $tImplPlanDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "/t mimariyi analiz et"
        toolCall = @{ name = "write_file"; args = @{ Path = $tImplPlanPath; Content = "# Plan" } }
    }
    $tSubSelfDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "/t mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "self"; Prompt = "kod yaz" } }
    }
    $tSubResearchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "/t mimariyi analiz et"
        toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
    }
    $tCmdAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "/t mimariyi analiz et"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    $tNextPlainAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        artifactDirectoryPath = $tTempArtDir
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition (($tWriteDeny -match '"decision"\s*:\s*"deny"') -and ($tImplPlanDeny -match '"decision"\s*:\s*"deny"') -and ($tSubSelfDeny -match '"decision"\s*:\s*"deny"') -and ($tSubResearchAllow -match '"decision"\s*:\s*"allow"') -and ($tCmdAllow -match '"decision"\s*:\s*"allow"') -and ($tNextPlainAllow -match '"decision"\s*:\s*"allow"') -and (-not (Test-Path $tModeFile))) "45. /t aktif turunda write_file/implementation_plan.md/self deny, research/git status allow ve sonraki duz mesajda otomatik allow olmali" "Write=$tWriteDeny | ImplPlan=$tImplPlanDeny | Self=$tSubSelfDeny | Research=$tSubResearchAllow | Cmd=$tCmdAllow | Next=$tNextPlainAllow"

    # 46. Eski 'think' .mode kalintisi gecislerde temizlenmeli: /t (kendi turunu deny, sonraki duz mesaj allow), /p ve /l (aninda allow)
    [System.IO.File]::WriteAllText($tModeFile, "think", [System.Text.Encoding]::UTF8)
    $legacySetForT = (Test-Path $tModeFile) -and ((Get-Content -Raw -Encoding UTF8 $tModeFile).Trim() -eq "think")
    $null = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $tCid
        lastUserInput = "/t simdi incele"
    }
    $tClearedMode = -not (Test-Path $tModeFile)
    $tTurnStillDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        lastUserInput = "/t simdi incele"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "x" } }
    }
    $tAfterPlainAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }

    [System.IO.File]::WriteAllText($tModeFile, "think", [System.Text.Encoding]::UTF8)
    $legacySetForP = (Test-Path $tModeFile) -and ((Get-Content -Raw -Encoding UTF8 $tModeFile).Trim() -eq "think")
    $null = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $tCid
        lastUserInput = "/p plani uygula"
    }
    $pClearedMode = -not (Test-Path $tModeFile)
    $pAfterSwitchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        lastUserInput = "/p plani uygula"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }

    [System.IO.File]::WriteAllText($tModeFile, "think", [System.Text.Encoding]::UTF8)
    $legacySetForL = (Test-Path $tModeFile) -and ((Get-Content -Raw -Encoding UTF8 $tModeFile).Trim() -eq "think")
    $null = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $tCid
        lastUserInput = "/l hatayi duzelt"
    }
    $lClearedMode = -not (Test-Path $tModeFile)
    $lAfterSwitchAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $tCid
        lastUserInput = "/l hatayi duzelt"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
    }
    Assert-Condition ($legacySetForT -and $tClearedMode -and ($tTurnStillDeny -match '"decision"\s*:\s*"deny"') -and ($tAfterPlainAllow -match '"decision"\s*:\s*"allow"') -and $legacySetForP -and $pClearedMode -and ($pAfterSwitchAllow -match '"decision"\s*:\s*"allow"') -and $legacySetForL -and $lClearedMode -and ($lAfterSwitchAllow -match '"decision"\s*:\s*"allow"')) "46. Eski 'think' .mode kalintisi /t, /p ve /l gecislerinde silinmeli (/t kendi turunu deny edip duz mesajda allow, /p ve /l hemen allow)" "T=($legacySetForT,$tClearedMode,$tTurnStillDeny,$tAfterPlainAllow) | P=($legacySetForP,$pClearedMode,$pAfterSwitchAllow) | L=($legacySetForL,$lClearedMode,$lAfterSwitchAllow)"

    # 47. Negatif sinir testleri: /test ve /teamwork komutlari /t kilidini tetiklememeli (write_file hemen allow)
    $boundaryInputs = @("/test", "/test birim testlerini calistir", "/teamwork", "/teamwork gorev dagit")
    $boundaryFails = @()
    foreach ($bi in $boundaryInputs) {
        $bPre = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreInvocation"
            invocationNum = 1
            conversationId = $tCid
            lastUserInput = $bi
        }
        $bWrite = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $tCid
            lastUserInput = $bi
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\test.md"; Content = "ok" } }
        }
        if (($bPre -ne "{}") -or ($bWrite -notmatch '"decision"\s*:\s*"allow"') -or (Test-Path $tModeFile)) {
            $boundaryFails += "$bi=>(Pre:$bPre, Write:$bWrite, Mode:$(Test-Path $tModeFile))"
        }
    }
    Assert-Condition ($boundaryFails.Count -eq 0) "47. Negatif sinir testi: /test ve /teamwork /t kilidini tetiklememeli ve write_file aninda allow vermeli" ($boundaryFails -join "; ")

    # 48. /summary PreInvocation {} donmeli ve kalici .mode dosyasi olusturmamali (tek turluk kilit)
    $sCid = "test-summary-guard-001"
    $sModeFile = Join-Path $tempCfg "state\think_readonly\$sCid.mode"
    $sStateDir = Split-Path $sModeFile -Parent
    $sTempArtDir = Join-Path $tempCfg "artifacts\$sCid"
    New-Item -ItemType Directory -Path $sTempArtDir, $sStateDir -Force | Out-Null
    $sImplPlanPath = Join-Path $sTempArtDir "implementation_plan.md"

    $preSummaryOut = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreInvocation"
        invocationNum = 1
        conversationId = $sCid
        lastUserInput = "/summary"
    }
    Assert-Condition ($preSummaryOut -eq "{}" -and (-not (Test-Path $sModeFile))) "48. /summary PreInvocation {} donmeli ve kalici .mode dosyasi olusturmamali" "PreSummary=$preSummaryOut | ModeExists=$(Test-Path $sModeFile)"

    # 49. /summary aktif turunda yazma araclari (implementation_plan.md dahil), run_command ve tum alt ajanlar deny olmalı; sonraki duz mesaj allow
    $sBlockedCases = @(
        @{ Name = "write_file"; Tool = "write_file"; Args = @{ Path = "C:\temp\summary_out.md"; Content = "x" } },
        @{ Name = "edit_file"; Tool = "edit_file"; Args = @{ Path = "C:\temp\summary_out.md"; Target = "a"; Replacement = "b" } },
        @{ Name = "implementation_plan.md"; Tool = "write_file"; Args = @{ Path = $sImplPlanPath; Content = "# Plan" } },
        @{ Name = "run_command git status"; Tool = "run_command"; Args = @{ CommandLine = "git status" } },
        @{ Name = "invoke_subagent research"; Tool = "invoke_subagent"; Args = @{ TypeName = "research"; Prompt = "oku" } },
        @{ Name = "invoke_subagent browser"; Tool = "invoke_subagent"; Args = @{ TypeName = "browser"; Prompt = "ac" } },
        @{ Name = "invoke_subagent self"; Tool = "invoke_subagent"; Args = @{ TypeName = "self"; Prompt = "yaz" } },
        @{ Name = "define_subagent"; Tool = "define_subagent"; Args = @{ Name = "s1"; Description = "d"; SystemPrompt = "p" } },
        @{ Name = "run_workflow"; Tool = "run_workflow"; Args = @{ Script = "print(1)"; Description = "wf" } },
        @{ Name = "swarm"; Tool = "swarm"; Args = @{ action = "status" } }
    )
    $sBlockedFails = @()
    foreach ($sc in $sBlockedCases) {
        $sRes = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            artifactDirectoryPath = $sTempArtDir
            lastUserInput = "/summary sadece riskleri cikar"
            toolCall = @{ name = $sc.Tool; args = $sc.Args }
        }
        if ($sRes -notmatch '"decision"\s*:\s*"deny"') {
            $sBlockedFails += "$($sc.Name) ($sRes)"
        }
    }
    $sNextPlainAllow = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $sCid
        artifactDirectoryPath = $sTempArtDir
        lastUserInput = "devam et"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\summary_out.md"; Content = "ok" } }
    }
    Assert-Condition (($sBlockedFails.Count -eq 0) -and ($sNextPlainAllow -match '"decision"\s*:\s*"allow"') -and (-not (Test-Path $sModeFile))) "49. /summary turunda tum yazma/komut/alt-ajan araclari (10/10) deny olmali, sonraki duz mesaj allow olmali" ("Kaciranlar: " + ($sBlockedFails -join "; ") + " | Next=$sNextPlainAllow")

    # 50. Eski think / thinkdeep .mode kalintilari /summary sirasinda temizlenmeli (/summary siki deny vermeli, .mode silinmeli, sonraki duz mesaj allow)
    $sLegacyModeFails = @()
    foreach ($sLegacyVal in @("think", "thinkdeep")) {
        [System.IO.File]::WriteAllText($sModeFile, $sLegacyVal, [System.Text.Encoding]::UTF8)
        $sSumPre = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreInvocation"
            invocationNum = 1
            conversationId = $sCid
            lastUserInput = "/summary"
        }
        $sSumGitDeny = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            lastUserInput = "/summary"
            toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
        }
        $sSumResearchDeny = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            lastUserInput = "/summary"
            toolCall = @{ name = "invoke_subagent"; args = @{ TypeName = "research"; Prompt = "oku" } }
        }
        $sSumWriteDeny = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            lastUserInput = "/summary"
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\summary_out.md"; Content = "x" } }
        }
        $sModeDeleted = -not (Test-Path $sModeFile)
        $sPlainAfter = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            lastUserInput = "devam et"
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\summary_out.md"; Content = "ok" } }
        }
        if (($sSumPre -ne "{}") -or
            ($sSumGitDeny -notmatch '"decision"\s*:\s*"deny"') -or
            ($sSumResearchDeny -notmatch '"decision"\s*:\s*"deny"') -or
            ($sSumWriteDeny -notmatch '"decision"\s*:\s*"deny"') -or
            (-not $sModeDeleted) -or
            ($sPlainAfter -notmatch '"decision"\s*:\s*"allow"')) {
            $sLegacyModeFails += "${sLegacyVal}=>(Pre:$sSumPre,Git:$sSumGitDeny,Res:$sSumResearchDeny,Write:$sSumWriteDeny,Deleted:$sModeDeleted,Plain:$sPlainAfter)"
        }
    }
    Assert-Condition ($sLegacyModeFails.Count -eq 0) "50. /summary turunda eski think/thinkdeep .mode kalintilari temizlenmeli, /summary siki deny vermeli ve sonraki duz mesaj allow olmali" ($sLegacyModeFails -join "; ")

    # 51. Negatif & Kaos sinir testleri: /summary_extra ve /summarize allow; cok satirli /summary + /pro veya bosluklu giris deny
    $sBoundaryAllowFails = @()
    foreach ($sb in @("/summary_extra", "/summarize son yanit")) {
        $sbOut = Invoke-GuardWithStdin $coreGuard @{
            hookEventName = "PreToolUse"
            conversationId = $sCid
            lastUserInput = $sb
            toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\summary_out.md"; Content = "ok" } }
        }
        if ($sbOut -notmatch '"decision"\s*:\s*"allow"') {
            $sBoundaryAllowFails += "$sb=>$sbOut"
        }
    }
    $sMultiLineWriteDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $sCid
        lastUserInput = "  /summary`n/pro"
        toolCall = @{ name = "write_file"; args = @{ Path = "C:\temp\summary_out.md"; Content = "x" } }
    }
    $sMultiLineCmdDeny = Invoke-GuardWithStdin $coreGuard @{
        hookEventName = "PreToolUse"
        conversationId = $sCid
        lastUserInput = "  /summary   sadece riskler"
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git status" } }
    }
    Assert-Condition (($sBoundaryAllowFails.Count -eq 0) -and ($sMultiLineWriteDeny -match '"decision"\s*:\s*"deny"') -and ($sMultiLineCmdDeny -match '"decision"\s*:\s*"deny"')) "51. Negatif sinir ve kaos: /summary_extra & /summarize allow, cok satirli/bosluklu /summary ise siki deny vermeli" ("AllowFails=$($sBoundaryAllowFails -join '; ') | MultiWrite=$sMultiLineWriteDeny | MultiCmd=$sMultiLineCmdDeny")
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
