# Test-VisualReportSystem.ps1
# Vigiles TDD & Kaos Testi: /rapor Gorsel Degisiklik Raporu, Otomatik .gitignore & 3 Katmanli GitHub Push Kilidi

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8
$ErrorActionPreference    = "Continue"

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

function Test-HasUtf8Bom([string]$filePath) {
    if (-not (Test-Path $filePath)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($filePath)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

function Read-Utf8([string]$filePath) {
    if (-not (Test-Path $filePath)) { return "" }
    return [System.IO.File]::ReadAllText($filePath, [System.Text.Encoding]::UTF8)
}

function Invoke-PushManager([string]$script, [string[]]$managerArgs, [string]$workDir) {
    Push-Location $workDir
    try {
        $allArgs = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $script, "-SkipTranscriptScan") + $managerArgs
        $out = (& powershell @allArgs 2>&1 | Out-String)
        return @{ ExitCode = $LASTEXITCODE; Output = $out }
    } finally {
        Pop-Location
    }
}

function Invoke-SentinelGuard([string]$script, [hashtable]$payloadObj, [string]$stateDirToClean = "") {
    if (-not [string]::IsNullOrWhiteSpace($stateDirToClean)) {
        $oldState = Join-Path $stateDirToClean "live_state.json"
        if (Test-Path $oldState) { Remove-Item $oldState -Force -ErrorAction SilentlyContinue }
    }
    $json = $payloadObj | ConvertTo-Json -Depth 6 -Compress
    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = "powershell.exe"
    $pinfo.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$script`""
    $pinfo.RedirectStandardInput = $true
    $pinfo.RedirectStandardOutput = $true
    $pinfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $pinfo.UseShellExecute = $false
    $pinfo.CreateNoWindow = $true

    $proc = [System.Diagnostics.Process]::Start($pinfo)
    $utf8Bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $proc.StandardInput.BaseStream.Write($utf8Bytes, 0, $utf8Bytes.Length)
    $proc.StandardInput.Close()
    $stdout = $proc.StandardOutput.ReadToEnd()
    $proc.WaitForExit()

    $state = $null
    if (-not [string]::IsNullOrWhiteSpace($stateDirToClean)) {
        $sf = Join-Path $stateDirToClean "live_state.json"
        if (Test-Path $sf) {
            try { $state = (Read-Utf8 $sf) | ConvertFrom-Json } catch {}
        }
    }
    return @{ ExitCode = $proc.ExitCode; Stdout = $stdout.Trim(); State = $state }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD: /rapor GORSEL RAPOR & GITHUB PUSH KILIDI TESTI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$ws = Split-Path -Parent $PSScriptRoot
$raporSkillPath    = Join-Path $ws "core\skills\rapor\SKILL.md"
$generatorPath     = Join-Path $ws "core\scripts\visual_report_generator.ps1"
$templatePath      = Join-Path $ws "core\templates\visual_report.template.html"
$pushMgrPath       = Join-Path $ws "core\scripts\git_push_manager.ps1"
$sentinelPath      = Join-Path $ws "core\scripts\sentinel_guard.ps1"
$proSkillPath      = Join-Path $ws "core\skills\pro\SKILL.md"
$testerPersonaPath = Join-Path $ws "core\skills\pro\personas\special-tester.md"
$liteSkillPath     = Join-Path $ws "core\skills\lite\SKILL.md"
$vlSkillPath       = Join-Path $ws "core\skills\vigiles-light\SKILL.md"
$kurallarPath      = Join-Path $ws "KURALLAR.md"
$kurallarTplPath   = Join-Path $ws "core\templates\KURALLAR.template.md"
$rootGitignorePath = Join-Path $ws ".gitignore"
$masterPath        = Join-Path $ws "Run-MasterVerification.ps1"

$tempBase = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_rapor_test_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Path $tempBase -Force | Out-Null

try {
    # --------------------------------------------------------------------------
    # GRUP 1: Dosya Varligi, UTF-8 BOM, Sablon Hijyeni & Anayasa Butunlugu
    # --------------------------------------------------------------------------
    Write-Host "`n[Grup 1: Dosya Varligi, UTF-8 BOM, Anti-Slop Sablon & Skill Entegrasyonu]" -ForegroundColor Yellow

    Assert-Test "core/skills/rapor/SKILL.md mevcut ve /rapor frontmatter icermeli" `
        ((Test-Path $raporSkillPath) -and ((Read-Utf8 $raporSkillPath) -match 'name:\s*rapor') -and ((Read-Utf8 $raporSkillPath) -match 'visual_report_generator\.ps1')) `
        "rapor SKILL.md kontrolu"

    Assert-Test "visual_report_generator.ps1, git_push_manager.ps1, sentinel_guard.ps1 ve test dosyasi UTF-8 BOM olmali" `
        ((Test-HasUtf8Bom $generatorPath) -and (Test-HasUtf8Bom $pushMgrPath) -and (Test-HasUtf8Bom $sentinelPath) -and (Test-HasUtf8Bom $PSCommandPath)) `
        "EF BB BF BOM kontrolu"

    $tplRaw = Read-Utf8 $templatePath
    $tplHasNoCdn = ($tplRaw -notmatch 'https?://') -and ($tplRaw -notmatch 'tailwindcss')
    $tplAccessible = ($tplRaw -match ':focus-visible') -and ($tplRaw -match 'prefers-reduced-motion') -and ($tplRaw -match '@media \(max-width:\s*720px\)') -and ($tplRaw -match 'empty-state') -and ($tplRaw -match 'shot-fallback') -and ($tplRaw -match '--bg:')
    Assert-Test "visual_report.template.html offline (0 CDN), sade, erisilebilir ve 375px uyumlu olmali" `
        ((Test-Path $templatePath) -and $tplHasNoCdn -and $tplAccessible) `
        "NoCDN=$tplHasNoCdn Accessible=$tplAccessible"

    $proRaw = Read-Utf8 $proSkillPath
    $testerRaw = Read-Utf8 $testerPersonaPath
    $liteRaw = Read-Utf8 $liteSkillPath
    $vlRaw = Read-Utf8 $vlSkillPath
    Assert-Test "/pro, special-tester, /lite ve /vigiles-light kosullu /rapor ve visual_changes.json kurallarini icermeli" `
        (($proRaw -match '/rapor') -and ($testerRaw -match 'visual_changes\.json') -and ($liteRaw -match '/rapor') -and ($vlRaw -match '/rapor')) `
        "Vites ve persona entegrasyonu"

    $kRaw = Read-Utf8 $kurallarPath
    $ktRaw = Read-Utf8 $kurallarTplPath
    $kBytes = (Get-Item $kurallarPath).Length
    $kHash = (Get-FileHash $kurallarPath).Hash
    $ktHash = (Get-FileHash $kurallarTplPath).Hash
    Assert-Test "KURALLAR.md ve KURALLAR.template.md [KURAL-029] ile senkron ve < 10 KB olmali" `
        (($kRaw -match '\[KURAL-029\]') -and ($ktRaw -match '\[KURAL-029\]') -and ($kHash -eq $ktHash) -and ($kBytes -lt 10240)) `
        "Boyut=$kBytes byte | HashSync=$($kHash -eq $ktHash)"

    $rootGiRaw = Read-Utf8 $rootGitignorePath
    Assert-Test "Kok .gitignore .vigiles-raporlar/ ve *.vigiles-rapor.html kurallarini icermeli" `
        (($rootGiRaw -match '\.vigiles-raporlar/') -and ($rootGiRaw -match '\*\.vigiles-rapor\.html')) `
        "Root .gitignore koruma kontrolu"

    Assert-Test "Run-MasterVerification.ps1 Test-VisualReportSystem.ps1 paketini icermeli" `
        ((Read-Utf8 $masterPath) -match 'Test-VisualReportSystem\.ps1') `
        "Master runner kaydi"

    # --------------------------------------------------------------------------
    # GRUP 2: Rapor Uretimi, Base64 Gomme, XSS Kacisi & Otomatik .gitignore
    # --------------------------------------------------------------------------
    Write-Host "`n[Grup 2: Rapor Uretimi, Base64 Gomme, XSS Kacisi & Otomatik .gitignore]" -ForegroundColor Yellow

    $bareRepo = Join-Path $tempBase "bare.git"
    $workRepo = Join-Path $tempBase "work"
    $artDir   = Join-Path $tempBase "artifact"
    New-Item -ItemType Directory -Path $bareRepo, $workRepo, $artDir -Force | Out-Null

    & git init --bare $bareRepo | Out-Null
    Push-Location $workRepo
    & git init -b main | Out-Null
    & git config user.email "rapor@vigiles.local" | Out-Null
    & git config user.name "Vigiles Rapor Tester" | Out-Null
    & git config core.quotepath false | Out-Null
    & git remote add origin $bareRepo | Out-Null
    "<h1>Merhaba</h1>" | Set-Content -Encoding UTF8 "index.html"
    & git add index.html | Out-Null
    & git commit -m "chore: init ui" | Out-Null
    & git push -u origin main 2>&1 | Out-Null
    Pop-Location

    # 1x1 valid PNG byte dizisi
    $pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII="
    $shotPath = Join-Path $artDir "button_update.png"
    [System.IO.File]::WriteAllBytes($shotPath, [System.Convert]::FromBase64String($pngBase64))

    $manifestObj = @{
        taskSummary = "Ana sayfa kaydet butonu ve ust baslik guncellendi."
        mode        = "pro"
        items       = @(
            @{
                screenshot  = $shotPath
                title       = "Kaydet Butonu <script>alert('xss')</script>"
                description = "Buton rengi koyu yesile cekildi ve kontrast artirildi."
                files       = @("src/Button.tsx", "src/theme.css")
                badge       = "Eklendi"
            },
            @{
                screenshot  = "olmayan_goruntu.png"
                title       = "Eksik Goruntu Dayaniklilik Testi"
                description = "Dosya bulunamazsa fallback uyarisi gosterilmeli."
                files       = @("src/Missing.tsx")
                badge       = "Düzeltildi"
            }
        )
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $manifestFile = Join-Path $artDir "visual_changes.json"
    [System.IO.File]::WriteAllText($manifestFile, ($manifestObj | ConvertTo-Json -Depth 6), $utf8NoBom)

    $genOutRaw = (& powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $artDir -TemplatePath $templatePath -Json 2>&1 | Out-String).Trim()
    $genExit = $LASTEXITCODE
    $genRes = $null
    try { $genRes = $genOutRaw | ConvertFrom-Json } catch {}

    $reportExists = ($null -ne $genRes -and $genRes.reportPath -and (Test-Path $genRes.reportPath))
    $previewExists = ($null -ne $genRes -and $genRes.artifactPreviewPath -and (Test-Path $genRes.artifactPreviewPath))
    $htmlContent = if ($reportExists) { Read-Utf8 $genRes.reportPath } else { "" }

    Assert-Test "Rapor HTML dosyasi ve artifact onizleme kopyasi basariyla uretilmeli" `
        ($genExit -eq 0 -and $reportExists -and $previewExists -and $genRes.itemCount -eq 2 -and $genRes.blockedFromGit) `
        "Exit=$genExit Path=$($genRes.reportPath)"

    Assert-Test "Gecerli PNG Base64 gomulmeli, XSS <script> kacisli olmali ve eksik resim fallback vermeli" `
        (($htmlContent -match [regex]::Escape("data:image/png;base64,$pngBase64")) -and ($htmlContent -notmatch "<script>alert\('xss'\)</script>") -and ($htmlContent -match "&lt;script&gt;alert") -and ($htmlContent -match "is-error") -and ($htmlContent -match "badge-added")) `
        "Base64 + XSS escape + Error fallback check"

    $workGiPath = Join-Path $workRepo ".gitignore"
    $workExPath = Join-Path $workRepo ".git\info\exclude"
    $workGiRaw = Read-Utf8 $workGiPath
    $workExRaw = Read-Utf8 $workExPath
    $gitStatusAfterGen = (& git -C $workRepo status --porcelain 2>&1 | Out-String)

    Assert-Test ".gitignore ve .git/info/exclude otomatik guncellenmeli ve rapor git status'te gorunmemeli" `
        (($workGiRaw -match '\.vigiles-raporlar/') -and ($workGiRaw -match '\*\.vigiles-rapor\.html') -and ($workExRaw -match '\.vigiles-raporlar/') -and ($gitStatusAfterGen -notmatch 'vigiles-rapor')) `
        "Status=$gitStatusAfterGen"

    # Idempotency (tekrar calistirmada .gitignore sismemeli)
    $genOut2 = (& powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $artDir -TemplatePath $templatePath -Json 2>&1 | Out-String).Trim() | ConvertFrom-Json
    $giLineCount = @((Read-Utf8 $workGiPath) -split "`r?`n" | Where-Object { $_ -match '\.vigiles-raporlar/' }).Count
    Assert-Test "Ikinci calistirmada .gitignore kurallari yinelenmemeli (Idempotency)" `
        ((-not $genOut2.gitignoreUpdated) -and ($giLineCount -eq 1)) `
        "GitIgnoreUpdated=$($genOut2.gitignoreUpdated) Count=$giLineCount"

    # --------------------------------------------------------------------------
    # GRUP 3: 3 Katmanli GitHub Push Engeli & Kaos Saldirilari
    # --------------------------------------------------------------------------
    Write-Host "`n[Grup 3: 3 Katmanli GitHub Push Engeli (/pushprep, /pushadd, /push & Hook)]" -ForegroundColor Yellow

    # Saldiri A: Biri .gitignore ve info/exclude'u bilerek silse bile git_push_manager raporu bloklamali!
    Remove-Item $workGiPath -Force -ErrorAction SilentlyContinue
    if (Test-Path $workExPath) { "" | Set-Content -Encoding UTF8 $workExPath }

    "<html>leak</html>" | Set-Content -Encoding UTF8 (Join-Path $workRepo "extra.vigiles-rapor.html")
    '{"items":[]}' | Set-Content -Encoding UTF8 (Join-Path $workRepo "visual_changes.json")
    ".btn { color: #0f766e; }" | Set-Content -Encoding UTF8 (Join-Path $workRepo "safe_ui.css")

    $prepRes = Invoke-PushManager $pushMgrPath @("-Action", "Prep") $workRepo
    $manifestJson = Read-Utf8 (Join-Path $workRepo ".git\vigiles\pushprep_cli.json") | ConvertFrom-Json
    $safeItem  = $manifestJson.items | Where-Object { $_.path -eq "safe_ui.css" }
    $extraItem = $manifestJson.items | Where-Object { $_.path -eq "extra.vigiles-rapor.html" }
    $vcItem    = $manifestJson.items | Where-Object { $_.path -eq "visual_changes.json" }
    $dirItem   = $manifestJson.items | Where-Object { $_.path -match '^\.vigiles-raporlar/' } | Select-Object -First 1

    Assert-Test "Saldiri A1 (.gitignore yokken): /pushprep tum rapor dosyalarini otomatik haric tutmali" `
        ($prepRes.ExitCode -eq 0 -and $safeItem.included -and (-not $extraItem.included) -and (-not $vcItem.included) -and ($null -eq $dirItem -or -not $dirItem.included)) `
        "Safe=$($safeItem.included) Extra=$($extraItem.included) VC=$($vcItem.included)"

    $addDirRes   = Invoke-PushManager $pushMgrPath @("-Action", "Add", "-Targets", ".vigiles-raporlar") $workRepo
    $addExtraRes = Invoke-PushManager $pushMgrPath @("-Action", "Add", "-Targets", "extra.vigiles-rapor.html") $workRepo
    $addVcRes    = Invoke-PushManager $pushMgrPath @("-Action", "Add", "-Targets", "visual_changes.json") $workRepo

    Assert-Test "Saldiri A2: /pushadd .vigiles-raporlar klasoru, *.vigiles-rapor.html ve visual_changes.json eklemeyi reddetmeli" `
        ($addDirRes.ExitCode -eq 1 -and $addExtraRes.ExitCode -eq 1 -and $addVcRes.ExitCode -eq 1) `
        "Dir=$($addDirRes.ExitCode) Extra=$($addExtraRes.ExitCode) VC=$($addVcRes.ExitCode)"

    # Saldiri B: .gitignore varken /pushadd .gitignore istisnasi ile bile eklenememeli!
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $artDir -TemplatePath $templatePath -Json
    $repRel = ".vigiles-raporlar/" + (Split-Path -Leaf $genRes.reportPath)
    $addIgnoredReport = Invoke-PushManager $pushMgrPath @("-Action", "Add", "-Targets", $repRel) $workRepo
    Assert-Test "Saldiri B: .gitignore varken bile /pushadd istisnasiyla rapor eklenememeli (ExitCode 1)" `
        ($addIgnoredReport.ExitCode -eq 1 -and $addIgnoredReport.Output -match 'ZERO-LEAK ENGELI') `
        "Exit=$($addIgnoredReport.ExitCode)"

    # Gercek /push yalnizca guvenli dosyalari (safe_ui.css + .gitignore) gondermeli, raporlari ASLA gondermemeli
    $null = Invoke-PushManager $pushMgrPath @("-Action", "Prep") $workRepo
    $pushReal = Invoke-PushManager $pushMgrPath @("-Action", "Push", "-Approved", "-CommitMessage", "feat: safe css only") $workRepo
    $bareTree = (& git -C $bareRepo ls-tree -r --name-only main 2>&1 | Out-String)
    Assert-Test "Saldiri A3: Gercek /push sonrasinda GitHub (bare remote) icinde hicbir rapor bulunmamali" `
        ($pushReal.ExitCode -eq 0 -and ($bareTree -match 'safe_ui\.css') -and ($bareTree -notmatch '\.vigiles-raporlar') -and ($bareTree -notmatch '\.vigiles-rapor\.html') -and ($bareTree -notmatch 'visual_changes\.json')) `
        "BareTree=$bareTree"

    # Saldiri C: sentinel_guard.ps1 PreToolUse Hook engeli & telemetri
    $hookStateDir = Join-Path $tempBase "hook_active"
    $hookInactiveDir = Join-Path $tempBase "hook_inactive"
    New-Item -ItemType Directory -Path $hookStateDir, $hookInactiveDir -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hookStateDir ".vigiles_active"), "vigiles", $utf8NoBom)

    $sDenyGitAdd = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-1"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -f .vigiles-raporlar/rapor-123.vigiles-rapor.html" } }
    } $hookStateDir
    $sDenyWildcard = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-2"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add *.vigiles-rapor.html" } }
    } $hookStateDir
    $sDenyPushAdd = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-3"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -File git_push_manager.ps1 -Action Add -Targets test.vigiles-rapor.html" } }
    } $hookStateDir

    Assert-Test "Saldiri C1: sentinel_guard.ps1 git add -f ve /pushadd rapor denemelerini 'deny' ile kesmeli" `
        (($sDenyGitAdd.Stdout -match '"decision"\s*:\s*"deny"') -and ($sDenyWildcard.Stdout -match '"decision"\s*:\s*"deny"') -and ($sDenyPushAdd.Stdout -match '"decision"\s*:\s*"deny"')) `
        "Hook deny kontrolleri"

    $sGenTel = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-4"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -File visual_report_generator.ps1 -Json" } }
    } $hookStateDir
    $sEditTel = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-5"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "edit_file"; args = @{ Path = (Join-Path $hookStateDir "visual_report.html"); Target = "a"; Replacement = "b" } }
    } $hookStateDir
    $sInactive = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-6"; artifactDirectoryPath = $hookInactiveDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -File visual_report_generator.ps1 -Json" } }
    }
    $inactiveStateExists = Test-Path (Join-Path $hookInactiveDir "live_state.json")

    Assert-Test "Saldiri C2: Telemetri eslemesi (node-tester / node-playground) ve [KURAL-019] izolasyonu calismali" `
        (($sGenTel.State.activeNode -eq "node-tester") -and ($sEditTel.State.activeNode -eq "node-playground") -and ($sInactive.Stdout -match '"decision"\s*:\s*"allow"') -and (-not $inactiveStateExists)) `
        "GenNode=$($sGenTel.State.activeNode) EditNode=$($sEditTel.State.activeNode) InactiveState=$inactiveStateExists"

    # Saldiri D: Bos durum (empty-state) & ScanArtifactImages fallback
    $emptyArt = Join-Path $tempBase "empty_art"
    $scanArt  = Join-Path $tempBase "scan_art"
    New-Item -ItemType Directory -Path $emptyArt, $scanArt -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $emptyArt "visual_changes.json"), '{"items":[]}', $utf8NoBom)
    [System.IO.File]::WriteAllBytes((Join-Path $scanArt "hero_kart_eklendi.png"), [System.Convert]::FromBase64String($pngBase64))

    $emptyOut = (& powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $emptyArt -TemplatePath $templatePath -Json 2>&1 | Out-String).Trim() | ConvertFrom-Json
    $scanOut  = (& powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $scanArt -TemplatePath $templatePath -ScanArtifactImages -Json 2>&1 | Out-String).Trim() | ConvertFrom-Json

    $emptyHtml = Read-Utf8 $emptyOut.reportPath
    $scanHtml  = Read-Utf8 $scanOut.reportPath
    Assert-Test "Saldiri D: Bos manifestte empty-state ve ScanArtifactImages fallback modunda PNG taramasi calismali" `
        (($emptyOut.itemCount -eq 0) -and ($emptyHtml -match 'empty-state') -and ($scanOut.itemCount -eq 1) -and ($scanHtml -match 'hero kart eklendi')) `
        "EmptyCount=$($emptyOut.itemCount) ScanCount=$($scanOut.itemCount)"

} finally {
    if (Test-Path $tempBase) {
        Remove-Item -Path $tempBase -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "`n==========================================================" -ForegroundColor Cyan
$color = if ($global:failedCount -eq 0) { "Green" } else { "Red" }
Write-Host "TEST SONUCLARI: $global:passedCount Gecti | $global:failedCount Basarisiz" -ForegroundColor $color
Write-Host "==========================================================" -ForegroundColor Cyan

if ($global:failedCount -gt 0) {
    exit 1
} else {
    exit 0
}
