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

function Invoke-SentinelGuard([string]$script, [hashtable]$payloadObj) {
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

    return @{ ExitCode = $proc.ExitCode; Stdout = $stdout.Trim() }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD: /rapor GORSEL RAPOR & GITHUB PUSH KILIDI TESTI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$ws = Split-Path -Parent $PSScriptRoot
$raporSkillPath    = Join-Path $ws "core\skills\rapor\SKILL.md"
$generatorPath     = Join-Path $ws "core\scripts\visual_report_generator.ps1"
$templatePath      = Join-Path $ws "core\templates\visual_report.template.html"
$lockHookPath      = Join-Path $ws "core\scripts\project_write_lock.ps1"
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

    Assert-Test "visual_report_generator.ps1, project_write_lock.ps1, sentinel_guard.ps1 ve test dosyasi UTF-8 BOM olmali" `
        ((Test-HasUtf8Bom $generatorPath) -and (Test-HasUtf8Bom $lockHookPath) -and (Test-HasUtf8Bom $sentinelPath) -and (Test-HasUtf8Bom $PSCommandPath)) `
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
    # GRUP 3: 3 Katmanli GitHub Push Engeli (Ignore + Sentinel + Evrensel Zero Auto-Git)
    # --------------------------------------------------------------------------
    Write-Host "`n[Grup 3: 3 Katmanli GitHub Push Engeli (.gitignore + sentinel_guard + project_write_lock)]" -ForegroundColor Yellow

    # Katman 1: .gitignore ve .git/info/exclude uretilen raporu ve *.vigiles-rapor.html dosyalarini otomatik dislamali
    "<html>leak</html>" | Set-Content -Encoding UTF8 (Join-Path $workRepo "extra.vigiles-rapor.html")
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $artDir -TemplatePath $templatePath -Json
    $repRel = ".vigiles-raporlar/" + (Split-Path -Leaf $genRes.reportPath)
    $chkExtra = (& git -C $workRepo check-ignore "extra.vigiles-rapor.html" 2>&1 | Out-String).Trim()
    $chkRep   = (& git -C $workRepo check-ignore $repRel 2>&1 | Out-String).Trim()
    $stCheck  = (& git -C $workRepo status --porcelain 2>&1 | Out-String)

    Assert-Test "Katman 1: .gitignore/.git/info/exclude *.vigiles-rapor.html ve .vigiles-raporlar icerigini dislamali" `
        (($chkExtra -match 'extra\.vigiles-rapor\.html') -and ($chkRep -match 'vigiles-rapor\.html') -and ($stCheck -notmatch 'vigiles-rapor')) `
        "CheckExtra=$chkExtra CheckRep=$chkRep"

    # Katman 2 & 3: sentinel_guard.ps1 + project_write_lock.ps1 PreToolUse Hook engeli & telemetrisizlik + mod tespiti
    $hookStateDir = Join-Path $tempBase "hook_active"
    $hookInactiveDir = Join-Path $tempBase "hook_inactive"
    New-Item -ItemType Directory -Path $hookStateDir, $hookInactiveDir -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hookStateDir ".vigiles_active"), "LITE", $utf8NoBom)

    $sDenyGitAdd = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-1"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -f .vigiles-raporlar/rapor-123.vigiles-rapor.html" } }
    }
    $sDenyWildcard = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-2"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add *.vigiles-rapor.html" } }
    }
    $sLockDenyGitAdd = Invoke-SentinelGuard $lockHookPath @{
        hookEventName = "PreToolUse"
        conversationId = "rapor-hook-3"; artifactDirectoryPath = $hookStateDir; workspacePaths = @($workRepo)
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "git add -f extra.vigiles-rapor.html" } }
    }

    Assert-Test "Katman 2 & 3: sentinel_guard ve project_write_lock rapor ekleme / git add denemelerini 'deny' ile kesmeli" `
        (($sDenyGitAdd.Stdout -match '"decision"\s*:\s*"deny"') -and ($sDenyWildcard.Stdout -match '"decision"\s*:\s*"deny"') -and ($sLockDenyGitAdd.Stdout -match '"decision"\s*:\s*"deny"')) `
        "Hook deny kontrolleri"

    $sGenAllow = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-4"; artifactDirectoryPath = $hookStateDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -File visual_report_generator.ps1 -Json" } }
    }
    $sInactive = Invoke-SentinelGuard $sentinelPath @{
        conversationId = "rapor-hook-6"; artifactDirectoryPath = $hookInactiveDir
        toolCall = @{ name = "run_command"; args = @{ CommandLine = "powershell -File visual_report_generator.ps1 -Json" } }
    }
    $anyStateExists = (Test-Path (Join-Path $hookStateDir "live_state.json")) -or (Test-Path (Join-Path $hookInactiveDir "live_state.json"))

    $liteModeArt = Join-Path $tempBase "lite_mode_art"
    New-Item -ItemType Directory -Path $liteModeArt -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $liteModeArt ".vigiles_active"), "LITE", $utf8NoBom)
    $liteOut = (& powershell -NoProfile -ExecutionPolicy Bypass -File $generatorPath -ProjectDir $workRepo -ArtifactDir $liteModeArt -TemplatePath $templatePath -ScanArtifactImages -Json 2>&1 | Out-String).Trim() | ConvertFrom-Json

    Assert-Test "Saldiri C2: Telemetrisiz hook calismasi ve .vigiles_active ('LITE') uzerinden mod tespiti (/lite) dogru calismali" `
        (($sGenAllow.Stdout -match '"decision"\s*:\s*"allow"') -and ($sInactive.Stdout -match '"decision"\s*:\s*"allow"') -and (-not $anyStateExists) -and ($liteOut.mode -eq "/lite")) `
        "AnyLiveState=$anyStateExists Mode=$($liteOut.mode)"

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
