# Test-ContextSelectArchitecture.ps1
# Vigiles TDD Test Paketi: Select (Secerek Yukleme), KURALLAR.md < 10KB, AGENTS.md < 3KB & Telemetri Dogrulamasi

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

function Test-HasUtf8Bom([string]$filePath) {
    if (-not (Test-Path $filePath)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($filePath)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "VIGILES TDD: CONTEXT SELECT MIMARISI & BUTCE TESTI" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$ws = Split-Path -Parent $PSScriptRoot
$kurallarPath    = Join-Path $ws "KURALLAR.md"
$kurallarTplPath = Join-Path $ws "core\templates\KURALLAR.template.md"
$scriptsAgents   = Join-Path $ws "core\scripts\AGENTS.md"
$templatesAgents = Join-Path $ws "core\templates\AGENTS.md"
$testsAgents     = Join-Path $ws "tests\AGENTS.md"
$architectPath   = Join-Path $ws "core\skills\pro\personas\lead-architect.md"
$memoryPath      = Join-Path $ws "core\skills\pro\personas\memory-extractor.md"
$sentinelPath    = Join-Path $ws "core\scripts\sentinel_guard.ps1"
$masterPath      = Join-Path $ws "Run-MasterVerification.ps1"

$tempTestDir = Join-Path ([System.IO.Path]::GetTempPath()) "vigiles_select_test_$(Get-Random)"
New-Item -ItemType Directory -Path $tempTestDir -Force | Out-Null
New-Item -ItemType File -Path (Join-Path $tempTestDir ".vigiles_active") -Force | Out-Null

function Invoke-GuardCheck([hashtable]$toolCallPayload) {
    $payloadObj = @{
        conversationId        = "select-test-session-001"
        artifactDirectoryPath = $tempTestDir
        workspacePaths        = @($ws)
        toolCall              = $toolCallPayload
    }
    $json = $payloadObj | ConvertTo-Json -Depth 6 -Compress

    $stateFile = Join-Path $tempTestDir "live_state.json"
    if (Test-Path $stateFile) { Remove-Item $stateFile -Force }

    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = "powershell.exe"
    $pinfo.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$sentinelPath`""
    $pinfo.RedirectStandardInput = $true
    $pinfo.RedirectStandardOutput = $true
    $pinfo.UseShellExecute = $false

    $p = [System.Diagnostics.Process]::Start($pinfo)
    $p.StandardInput.Write($json)
    $p.StandardInput.Close()
    $stdout = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()

    $state = $null
    if (Test-Path $stateFile) {
        try {
            $state = [System.IO.File]::ReadAllText($stateFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        } catch {}
    }
    return @{ State = $state; Stdout = $stdout; ExitCode = $p.ExitCode }
}

try {
    # ------------------------------------------------------------------
    # GRUP 1: KURALLAR.md & KURALLAR.template.md Butce ve Esitleme
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 1: KURALLAR.md & KURALLAR.template.md (< 10 KB & Merge Uyumlu)]" -ForegroundColor Yellow

    $kInfo = Get-Item $kurallarPath
    $ktInfo = Get-Item $kurallarTplPath
    Assert-Test "KURALLAR.md 10 KB (10240 byte) altinda ve bos olmamali" ($kInfo.Length -lt 10240 -and $kInfo.Length -gt 2000) "Boyut: $($kInfo.Length) byte"
    Assert-Test "KURALLAR.template.md 10 KB (10240 byte) altinda olmali" ($ktInfo.Length -lt 10240 -and $ktInfo.Length -gt 2000) "Boyut: $($ktInfo.Length) byte"

    $kHash = (Get-FileHash $kurallarPath).Hash
    $ktHash = (Get-FileHash $kurallarTplPath).Hash
    Assert-Test "KURALLAR.md ve KURALLAR.template.md icerikleri birebir senkron olmali" ($kHash -eq $ktHash) "Hash eslesmesi: $($kHash -eq $ktHash)"

    $kRaw = [System.IO.File]::ReadAllText($kurallarPath, [System.Text.Encoding]::UTF8)
    $expectedNums = @(1..10) + @(12..29)
    $allNumsPresent = $true
    $missingNums = @()
    foreach ($n in $expectedNums) {
        $tag = "[KURAL-{0:D3}]" -f $n
        if (-not $kRaw.Contains($tag)) {
            $allNumsPresent = $false
            $missingNums += $tag
        }
    }
    Assert-Test "KURAL-001..010 ve KURAL-012..029 eksiksiz bulunmali" $allNumsPresent ("Eksik: " + ($missingNums -join ", "))

    $parsedRuleLines = @($kRaw -split "`r?`n" | Where-Object { $_ -match '^\s*\*\s*\[KURAL-(\d+)\]\s*:\s*(.+)$' })
    Assert-Test "Tum kurallar vigiles_merge_manager.ps1 satir deseniyle eslesmeli (28 kural)" ($parsedRuleLines.Count -eq 28) "Eslesen satir: $($parsedRuleLines.Count)"

    $safetyOk = ($kRaw -match 'Never Code Blindly') -and ($kRaw -match 'Zero-Leak') -and ($kRaw -match 'Zero Auto-Git') -and ($kRaw -match 'Anti-Slop') -and ($kRaw -match 'DESIGN\.md') -and ($kRaw -match 'AGENTS\.md')
    Assert-Test "Cekirdek guvenlik ve mimari kurallari hep acik ana dosyada korunmali" $safetyOk "Core safety keywords present"

    # ------------------------------------------------------------------
    # GRUP 2: Klasor Bazli Secmeli Kurallar (AGENTS.md < 3 KB)
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 2: Klasor Bazli AGENTS.md Dosyalari (< 3 KB & Tekrarsiz)]" -ForegroundColor Yellow

    $agentDocs = @(
        @{ Path = $scriptsAgents;   Label = "core/scripts/AGENTS.md";   Pattern = 'UTF-8 BOM|EF BB BF'; Extra = 'ConversationId' },
        @{ Path = $templatesAgents; Label = "core/templates/AGENTS.md"; Pattern = 'node-figma'; Extra = 'TextDecoder' },
        @{ Path = $testsAgents;     Label = "tests/AGENTS.md";          Pattern = 'VIGILES_CONFIG_DIR'; Extra = 'Run-MasterVerification\.ps1' }
    )

    foreach ($doc in $agentDocs) {
        $exists = Test-Path $doc.Path
        $len = if ($exists) { (Get-Item $doc.Path).Length } else { 0 }
        $raw = if ($exists) { [System.IO.File]::ReadAllText($doc.Path, [System.Text.Encoding]::UTF8) } else { "" }
        $noDup = -not ($raw -match '(?m)^\s*\*\s*\[KURAL-\d+\]\s*:')
        $domainOk = ($raw -match $doc.Pattern) -and ($raw -match $doc.Extra)
        Assert-Test "$($doc.Label) mevcut, < 3 KB (3072 byte), tekrarsiz ve alana ozgu olmali" ($exists -and $len -gt 200 -and $len -lt 3072 -and $noDup -and $domainOk) "Boyut: $len byte | DomainOk=$domainOk | NoDup=$noDup"
    }

    # ------------------------------------------------------------------
    # GRUP 3: Rol Protokolleri & Master Runner Kaydi
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 3: Rol Protokolleri (lead-architect & memory-extractor) + Kayit]" -ForegroundColor Yellow

    $archRaw = [System.IO.File]::ReadAllText($architectPath, [System.Text.Encoding]::UTF8)
    $memRaw  = [System.IO.File]::ReadAllText($memoryPath, [System.Text.Encoding]::UTF8)
    $mastRaw = [System.IO.File]::ReadAllText($masterPath, [System.Text.Encoding]::UTF8)

    Assert-Test "lead-architect.md secerek AGENTS.md okumayi ve DESIGN.md sartini icermeli" `
        (($archRaw -match 'AGENTS\.md') -and ($archRaw -match 'Select') -and ($archRaw -match 'DESIGN\.md') -and ($archRaw -match 'Anti-Slop')) `
        "lead-architect Select & Anti-Slop check"

    Assert-Test "memory-extractor.md iki yonlu kayit (KURALLAR.md < 10 KB vs AGENTS.md < 3 KB) icermeli" `
        (($memRaw -match 'AGENTS\.md') -and ($memRaw -match '10 KB') -and ($memRaw -match '3 KB') -and ($memRaw -match 'KURALLAR\.md')) `
        "memory-extractor two-way write check"

    Assert-Test "Run-MasterVerification.ps1 Test-ContextSelectArchitecture.ps1 paketini icermeli" `
        ($mastRaw -match 'Test-ContextSelectArchitecture\.ps1') `
        "Suite registration check"

    # ------------------------------------------------------------------
    # GRUP 4: sentinel_guard.ps1 AGENTS.md Telemetrisi, BOM & Kaos Sinirlari
    # ------------------------------------------------------------------
    Write-Host "`n[Grup 4: sentinel_guard.ps1 AGENTS.md Telemetrisi, UTF-8 BOM & Sinir Testleri]" -ForegroundColor Yellow

    Assert-Test "sentinel_guard.ps1 UTF-8 BOM (EF BB BF) ile kaydedilmis olmali" (Test-HasUtf8Bom $sentinelPath) "BOM=$true"
    Assert-Test "Test-ContextSelectArchitecture.ps1 UTF-8 BOM (EF BB BF) ile kaydedilmis olmali" (Test-HasUtf8Bom $PSCommandPath) "BOM=$true"

    $r1 = Invoke-GuardCheck @{ name = "read_file"; args = @{ Path = (Join-Path $ws "core\scripts\AGENTS.md") } }
    Assert-Test "read_file core/scripts/AGENTS.md -> node-architect (Asama 1)" ($r1.State -and $r1.State.activeNode -eq "node-architect" -and $r1.State.step -eq 1) "Node=$($r1.State.activeNode) Step=$($r1.State.step)"

    $r2 = Invoke-GuardCheck @{ name = "read_file"; args = @{ Path = "C:/repo/tests/AGENTS.md" } }
    Assert-Test "read_file slash-path tests/AGENTS.md -> node-architect (Asama 1)" ($r2.State -and $r2.State.activeNode -eq "node-architect" -and $r2.State.step -eq 1) "Node=$($r2.State.activeNode) Step=$($r2.State.step)"

    $w1 = Invoke-GuardCheck @{ name = "write_file"; args = @{ Path = (Join-Path $ws "core\scripts\AGENTS.md"); Content = "# Scripts" } }
    Assert-Test "write_file core/scripts/AGENTS.md -> node-memory (Asama 14)" ($w1.State -and $w1.State.activeNode -eq "node-memory" -and $w1.State.step -eq 14) "Node=$($w1.State.activeNode) Step=$($w1.State.step)"

    $w2 = Invoke-GuardCheck @{ name = "edit_file"; args = @{ Path = (Join-Path $ws "core\templates\AGENTS.md"); Target = "x"; Replacement = "y" } }
    Assert-Test "edit_file core/templates/AGENTS.md -> node-memory (Asama 14)" ($w2.State -and $w2.State.activeNode -eq "node-memory" -and $w2.State.step -eq 14) "Node=$($w2.State.activeNode) Step=$($w2.State.step)"

    # Kaos / Negatif Sinir Testi: fakeAGENTS.md asla node-memory olmamali
    $wFake = Invoke-GuardCheck @{ name = "write_file"; args = @{ Path = (Join-Path $ws "src\fakeAGENTS.md"); Content = "test" } }
    Assert-Test "Kaos Sinir: write_file src/fakeAGENTS.md -> node-workers olmali (node-memory DEGIL)" ($wFake.State -and $wFake.State.activeNode -eq "node-workers") "Node=$($wFake.State.activeNode)"

} finally {
    if (Test-Path $tempTestDir) {
        Remove-Item -Path $tempTestDir -Recurse -Force -ErrorAction SilentlyContinue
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
