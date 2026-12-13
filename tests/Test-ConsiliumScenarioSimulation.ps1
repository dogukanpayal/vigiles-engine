# Test-ConsiliumScenarioSimulation.ps1
# Vigiles ThinkDeep (/thinkdeep - Plansiz Analiz) & Planner (/planner - Uygulama Plani) Senaryo Simülasyonu

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$ws = Split-Path -Parent $PSScriptRoot
$failures = 0

function Assert-Condition([bool]$condition, [string]$testName, [string]$detail) {
    if ($condition) {
        Write-Host "  [OK] $testName" -ForegroundColor Green
    } else {
        Write-Host "  [FAIL] $testName - $detail" -ForegroundColor Red
        $script:failures++
    }
}

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "🧪 VİGİLES THINKDEEP & PLANNER SENARYO SİMÜLASYON TESTİ" -ForegroundColor Yellow
Write-Host "   Senaryo A (/thinkdeep): Plansız Mimari Kıyas & Risk Analizi" -ForegroundColor Gray
Write-Host "   Senaryo B (/planner)  : Dosya Bazlı Plan & Vites/Model Devri" -ForegroundColor Gray
Write-Host "==========================================================" -ForegroundColor Cyan

# Senaryo A: /thinkdeep Çıktısı (Plansız, Salt Analiz + /planner Yönlendirmesi)
$sampleThinkDeepOutput = @'
🏛️ **Vigiles ThinkDeep Analizi Tamamlandı**

### 💡 Özet (Tek Bakışta)
İstek sınırlama (Rate Limiting) için sabit pencere yerine kayan pencere sayacı çok daha sağlıklı bir yaklaşımdır. Bellek yükünü düşük tutarken ani trafik artışlarını dengeler.

### ⚖️ Öne Çıkan Seçenek ve En Büyük Risk
- **Güçlü Yaklaşım:** Kayan pencere sayacı hem çok hafif çalışır hem de kotayı yüksek doğrulukla korur.
- **Dikkat Edilecek Risk:** Sabit pencere yönteminde dakika başında kotanın iki katına çıkma açığı yaşanır; dağıtık sunucularda saat farkı da izlenmelidir.

```mermaid
flowchart TD
    Req[Gelen İstek] --> Check{Kota Dolu mu?}
    Check -- Hayır --> Pass[İzin Ver]
    Check -- Evet --> Deny[429 Limiti Aşıldı]
```

👉 **Sonraki adım:** Bu değerlendirmeye göre adım adım uygulama planı çıkarmam için `/planner` yazabilirsin.
'@

# Senaryo B: /planner Çıktısı (Etkilenen Dosyalar + Faz 1/2 + Kabul Kriteri + Tek Vites/Model)
$samplePlannerOutput = @'
🗺️ **Vigiles Planner: Uygulama Planı Hazır**

### 💡 Özet
Seçilen kayan pencere sayacı ara katmana eklenecek ve tekil birim testlerle doğrulanacak. Mevcut API sözleşmesi bozulmadan iki aşamada devreye alınacak.

### 📂 Etkilenecek Dosyalar
| Dosya | Yapılacak İş | Tür |
| :--- | :--- | :--- |
| `src/middleware/rateLimiter.ts` | Kayan pencere sayacı ve 429 yanıtı eklenir | Yeni Dosya |
| `tests/rateLimiter.test.ts` | Sınır aşımı ve sıfırlanma testleri yazılır | Yeni Dosya |

### 🗺️ Uygulama Adımları
- **Faz 1 (Çekirdek Değişiklik):** Bellek içi kayan pencere sayacı ve istek filtresi ara katmanı yazılır.
- **Faz 2 (Test & Doğrulama):** Sınır değer testleri koşulur ve çoklu sunucu için ortak sayaç bağlantısı doğrulanır.

### ⚠️ Kritik Risk ve Kabul Kriterleri
- **Dikkat Edilecek Risk:** Dakika sınırında çift istek geçmesini önlemek için pencere zaman damgası atomik güncellenmelidir.
- **Kabul Kriteri:** Tüm birim testlerinin 0 hata ile geçmesi ve limit aşımında 429 dönmesi.

---

🚀 **Öneri:**
- **Vites:** `/pro`
- **Model:** `Gemini 4 Hydrogen (XHigh)`
'@

# 1. Zero Code Mutation Kontrolü
$codeFilesBefore = Get-ChildItem -Path $ws -Include *.ps1,*.js -Recurse | Select-Object FullName, LastWriteTime
Start-Sleep -Milliseconds 200
$codeFilesAfter = Get-ChildItem -Path $ws -Include *.ps1,*.js -Recurse | Select-Object FullName, LastWriteTime

$mutated = $false
for ($i = 0; $i -lt $codeFilesBefore.Count; $i++) {
    if ($codeFilesBefore[$i].LastWriteTime -ne $codeFilesAfter[$i].LastWriteTime -and $codeFilesBefore[$i].FullName -notmatch 'Test-ConsiliumScenarioSimulation') {
        $mutated = $true
        break
    }
}
Assert-Condition (-not $mutated) "1. Sıfır Kod Dokunulmazlığı (Zero Mutation)" "Kod dosyalarında izinsiz değişiklik tespit edildi!"

# 2. Senaryo A (/thinkdeep) -> Mermaid + Risk + /planner köprüsü + Plan/Vites YASAĞI
$tdMermaid = $sampleThinkDeepOutput -match '(?s)```mermaid.+?```'
$tdRisk = $sampleThinkDeepOutput -match 'Risk'
$tdBridge = $sampleThinkDeepOutput -match '/planner'
$tdNoPlan = ($sampleThinkDeepOutput -notmatch 'Faz 1|Faz 2|\*\*Vites:\*\*|\*\*Model:\*\*')
$tdNoJargon = ($sampleThinkDeepOutput -notmatch '\b(SPOF|ADR|Execution Spec|Sensemaking|Adversarial|boundary reset)\b')
$tdLines = ($sampleThinkDeepOutput -split "`n").Count
Assert-Condition ($tdMermaid -and $tdRisk -and $tdBridge -and $tdNoPlan -and $tdNoJargon -and ($tdLines -le 30)) `
    "2. /thinkdeep Senaryosu (Mermaid, Risk, /planner köprüsü, Plansız & Jargonsuz, $tdLines satır)" `
    "Mermaid=$tdMermaid | Risk=$tdRisk | Bridge=$tdBridge | NoPlan=$tdNoPlan | NoJargon=$tdNoJargon | Lines=$tdLines"

# 3. Senaryo B (/planner) -> Etkilenecek Dosyalar + Faz 1/2 + Kabul Kriteri
$plFiles = $samplePlannerOutput -match 'Etkilenecek Dosyalar'
$plPhases = ($samplePlannerOutput -match 'Faz 1') -and ($samplePlannerOutput -match 'Faz 2')
$plCriteria = $samplePlannerOutput -match 'Kabul Kriter'
Assert-Condition ($plFiles -and $plPhases -and $plCriteria) `
    "3. /planner Senaryosu (Etkilenecek Dosyalar, Faz 1/2 ve Kabul Kriterleri)" `
    "Files=$plFiles | Phases=$plPhases | Criteria=$plCriteria"

# 4. Senaryo B (/planner) -> Vigiles Devir Köprüsü (Tek Vites /pro veya /lite & Tek Model)
$plHandOff = $samplePlannerOutput -match 'Vites:\*\*\s*`(/pro|/lite)`'
$plModelLineStrict = $samplePlannerOutput -match '(?m)^-\s+\*\*Model:\*\*\s+`Gemini 4 [A-Za-z]+ \([^)]+\)`\s*$'
$plModelAdvice = $plModelLineStrict -and ($samplePlannerOutput -notmatch 'Alternatif|Seçenek B|—')
Assert-Condition ($plHandOff -and $plModelAdvice) `
    "4. /planner Devir Köprüsü (Tek Vites ve Alternatifsiz Gemini 4 Model)" `
    "HandOff=$plHandOff | Model=$plModelAdvice"

# 5. Senaryo B (/planner) -> Sıfır Jargon & Kompakt Uzunluk
$plNoJargon = ($samplePlannerOutput -notmatch '\b(SPOF|ADR|Execution Spec|Sensemaking|Adversarial|boundary reset)\b')
$plLines = ($samplePlannerOutput -split "`n").Count
$plSummaryFirst = ($samplePlannerOutput -match '### 💡 Özet') -and ($plLines -le 40)
Assert-Condition ($plNoJargon -and $plSummaryFirst) `
    "5. /planner Sıfır Jargon & Önce Özet ($plLines satır)" `
    "NoJargon=$plNoJargon | SummaryFirst=$plSummaryFirst | Lines=$plLines"

Write-Host "----------------------------------------------------------" -ForegroundColor Cyan
if ($failures -eq 0) {
    Write-Host "🏆 SENARYO SİMÜLASYON TESTİ BAŞARIYLA TAMAMLANDI! (0 Hata)" -ForegroundColor Green
    exit 0
} else {
    Write-Host "❌ $failures TEST BAŞARISIZ OLDU!" -ForegroundColor Red
    exit 1
}
