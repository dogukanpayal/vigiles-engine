# ==============================================================================
# Test-VigilesLightIntegrity.ps1
# Vigiles Light (Fast-Strike) Bütünlük ve Keşif Doğrulama Testi
# ==============================================================================
param()

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$global:passedTests = 0
$global:failedTests = 0

function Assert-Condition {
    param(
        [string]$TestName,
        [bool]$Condition,
        [string]$ErrorMessage = ""
    )

    if ($Condition) {
        Write-Host "  [OK] $TestName" -ForegroundColor Green
        $global:passedTests++
    } else {
        Write-Host "  [FAIL] $TestName - $ErrorMessage" -ForegroundColor Red
        $global:failedTests++
    }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES LIGHT BUTUNLUK VE PROTOKOL DOGRULAMA TESTI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$wsRoot = Split-Path -Parent $PSScriptRoot
$isWorktree = ($wsRoot -match '[\\/]\.worktrees[\\/]pro-') -or (Test-Path -LiteralPath (Join-Path $wsRoot ".git") -PathType Leaf)
$globalConfigDir = Join-Path $HOME ".gemini\config"
$tempSyncCfg = $null
$prevLightCfg = $env:VIGILES_CONFIG_DIR

try {
    $configDir = $globalConfigDir
    if ($isWorktree) {
        $tempSyncCfg = Join-Path ([System.IO.Path]::GetTempPath()) ("vigiles_light_sync_" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
        New-Item -ItemType Directory -Path $tempSyncCfg -Force | Out-Null
        $env:VIGILES_CONFIG_DIR = $tempSyncCfg
        & { param($installerPath) & $installerPath } (Join-Path $wsRoot "install.ps1") 6>$null | Out-Null
        $configDir = $tempSyncCfg
    }

    $coreVigilesLightSkill = Join-Path $wsRoot "core\skills\vigiles-light\SKILL.md"
    $coreLiteSkill = Join-Path $wsRoot "core\skills\lite\SKILL.md"
    $vigilesLightSkill = Join-Path $configDir "skills\vigiles-light\SKILL.md"
    $liteSkill = Join-Path $configDir "skills\lite\SKILL.md"
    $skillsJson = Join-Path $globalConfigDir "skills.json"

    # TEST 1: Skill Dosyalarının Varlığı ve Core <-> Hedef Senkronizasyonu
    Write-Host "`n[Grup 1] Skill Dosyalari ve Dizin Yapisi:" -ForegroundColor Yellow
    $vlExists = (Test-Path $coreVigilesLightSkill) -and (Test-Path $vigilesLightSkill)
    $liteExists = (Test-Path $coreLiteSkill) -and (Test-Path $liteSkill)
    $vlHashOk = $vlExists -and ((Get-FileHash $coreVigilesLightSkill -Algorithm SHA256).Hash -eq (Get-FileHash $vigilesLightSkill -Algorithm SHA256).Hash)
    $liteHashOk = $liteExists -and ((Get-FileHash $coreLiteSkill -Algorithm SHA256).Hash -eq (Get-FileHash $liteSkill -Algorithm SHA256).Hash)
    Assert-Condition "vigiles-light/SKILL.md mevcut ve senkron olmali" ($vlExists -and $vlHashOk) "Core/Hedef bulunamadi veya hash farkli: $vigilesLightSkill"
    Assert-Condition "lite/SKILL.md mevcut ve senkron olmali" ($liteExists -and $liteHashOk) "Core/Hedef bulunamadi veya hash farkli: $liteSkill"

    # TEST 2: YAML Frontmatter ve Tetikleyici İsimleri
    Write-Host "`n[Grup 2] YAML Frontmatter ve Isimlendirme:" -ForegroundColor Yellow
    $vlContent = if (Test-Path $vigilesLightSkill) { [System.IO.File]::ReadAllText($vigilesLightSkill, [System.Text.Encoding]::UTF8) } else { "" }
    $liteContent = if (Test-Path $liteSkill) { [System.IO.File]::ReadAllText($liteSkill, [System.Text.Encoding]::UTF8) } else { "" }

    Assert-Condition "vigiles-light frontmatter 'name: vigiles-light' icermeli" ($vlContent -match "name:\s*vigiles-light")
    Assert-Condition "lite frontmatter 'name: lite' icermeli" ($liteContent -match "name:\s*lite")
    Assert-Condition "Aciklamalarda /lite ve /vigiles-light tetikleyicileri yer almali" ($vlContent -match "/lite" -and $liteContent -match "/lite")

    # TEST 3: Vigiles Light Çekirdek İlkeleri (0-Subagent, Mikro-Plan, Sıfır Sızıntı, Sıfır Otomatik Git)
    Write-Host "`n[Grup 3] Cerrahi Icra Kurallari ve Guvenlik DNA'si:" -ForegroundColor Yellow
    Assert-Condition "0-Subagent (Sifir Alt Ajan) kurali acikca belirtilmeli" ($vlContent -match "0-Subagent")
    Assert-Condition "Mikro-Plan standardi tanimlanmali" ($vlContent -match "Mikro-Plan")
    Assert-Condition "Sifir-Sizinti (Zero-Leak) guvenlik kurali korunmali" ($vlContent -match "Zero-Leak")
    Assert-Condition "Sifir Otomatik Git kurali korunmali ve /push /pushprep kalkmis olmali" (($vlContent -match "Sıfır Otomatik Git") -and ($vlContent -notmatch "/pushprep") -and ($liteContent -notmatch "/pushprep"))
    Assert-Condition "Hedefli Sanity / Tekil Birim Test kosumu yer almali" ($vlContent -match "Sanity")
    Assert-Condition "Yalin /lite varsayilani ve belirsizlik/eski plan korumasi her iki dosyada da yer almali" (($vlContent -match 'Yalın `/lite` Varsayılanı') -and ($liteContent -match 'Yalın `/lite` Varsayılanı') -and ($vlContent -match 'Eski Plan & Belirsizlik Koruması') -and ($liteContent -match 'Eski Plan & Belirsizlik Koruması')) "lite/vigiles-light icinde yalin komut varsayilani eksik"

    # TEST 4: Antigravity Kesif ve Konfigurasyon
    Write-Host "`n[Grup 4] Antigravity Skill Kesif Yolu:" -ForegroundColor Yellow
    if ($isWorktree) {
        if (Test-Path $skillsJson) {
            $skillsJsonRaw = [System.IO.File]::ReadAllText($skillsJson, [System.Text.Encoding]::UTF8)
            Assert-Condition "skills.json mevcutsa skills dizinini gostermeli" ($skillsJsonRaw -match "config/skills") "skills.json icinde config/skills bulunamadi"
        } else {
            Assert-Condition "Worktree izole temp config/skills kurulumu dogrulanmali" ($vlExists -and $liteExists) "Temp skills klasoru eksik"
        }
    } else {
        Assert-Condition "skills.json mevcut olmali" (Test-Path $skillsJson) "Dosya bulunamadi: $skillsJson"
        $skillsJsonRaw = if (Test-Path $skillsJson) { [System.IO.File]::ReadAllText($skillsJson, [System.Text.Encoding]::UTF8) } else { "" }
        Assert-Condition "skills.json skills dizinini gostermeli" ($skillsJsonRaw -match "config/skills")
    }
} finally {
    $env:VIGILES_CONFIG_DIR = $prevLightCfg
    if ($tempSyncCfg -and (Test-Path -LiteralPath $tempSyncCfg)) {
        Remove-Item -LiteralPath $tempSyncCfg -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# SONUÇ
Write-Host "`n==========================================================" -ForegroundColor Cyan
Write-Host "TEST SONUCU: $global:passedTests GECTI, $global:failedTests BASARISIZ" -ForegroundColor $(if ($global:failedTests -eq 0) { "Green" } else { "Red" })
Write-Host "==========================================================" -ForegroundColor Cyan

if ($global:failedTests -gt 0) {
    exit 1
} else {
    exit 0
}
