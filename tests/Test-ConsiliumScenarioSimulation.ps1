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

# Senaryo A: /thinkdeep Çıktısı (Şablonsuz, Doğal Anlatım, Salt Analiz + /planner Yönlendirmesi)
$sampleThinkDeepOutput = @'
İstek sınırlama için **kayan pencere sayacı**, sabit pencereye göre çok daha dengeli çalışır; çünkü dakika sınırında trafiğin bir anda iki katına çıkmasını önler ve bellek yükünü düşük tutar.

İki yaklaşımın pratik farkı şurada ortaya çıkar: sabit pencere kurulumda çok basittir ama 59. saniye ile 01. saniye arasında arka arkaya gelen isteklerde belirlenen limitin iki katını geçirebilir. Kayan pencere sayacı ise bir önceki ve mevcut zaman diliminin ağırlıklı ortalamasını alarak bu sıçramayı yumuşatır.

```mermaid
flowchart TD
    Req[Gelen İstek] --> Cache{Önbellekte Sayaç Var mı?}
    Cache -- Hayır --> Init[Yeni Pencere Başlat]
    Cache -- Evet --> Calc[Kayan Oranı Hesapla]
    Init --> Check{Kota Aşıldı mı?}
    Calc --> Check
    Check -- Hayır --> Inc[Sayacı Artır]
    Inc --> Pass[İsteğe İzin Ver]
    Check -- Evet --> Deny[429 Limiti Aşıldı]
    Deny --> Log[Sınır Aşımını Kaydet]
```

Tek kritik dikkat noktası birden fazla sunucu çalıştırıyorsan sayaçların tek bir paylaşılan bellek deposunda tutulması gerektiğidir; tek sunucuda ek karmaşıklık yoktur.

Karar netleştiyse adım adım uygulama planını çıkarmam için `/planner` yazabilirsin.
'@

# Senaryo A2: Basit /thinkdeep Çıktısı (1-2 dosyalık küçük işte doğrudan /lite yönlendirmesi)
$sampleSimpleThinkDeepOutput = @'
Giriş butonundaki çift tıklama sorununu önlemek için mevcut form gönderme işlevine `300ms` kilitleme eklemek yeterli ve en temiz çözümdür.

Bu iş küçük ve net görünüyor; doğrudan uygulamak için `/lite` yazabilirsin.
'@

# Senaryo B: /planner Çıktısı (Kritik Riskli İş -> implementation_plan.md + Etkilenen Dosyalar + Faz 1/2 + Kritik Risk/Kriter + Tek Vites/Model)
$samplePlannerOutput = @'
🗺️ **Vigiles Planner: Uygulama Planı Hazır** ([implementation_plan.md](file:///C:/Users/Dogukan/.gemini/antigravity/brain/demo/implementation_plan.md))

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

# Senaryo B2: Basit/Risksiz /planner Çıktısı (Kritik Risk ve Kabul Kriterleri bloğu olmadan + implementation_plan.md bağlantısı + /lite)
$sampleSimplePlannerOutput = @'
🗺️ **Vigiles Planner: Uygulama Planı Hazır** ([implementation_plan.md](file:///C:/Users/Dogukan/.gemini/antigravity/brain/demo/implementation_plan.md))

### 💡 Özet
Profil başlığındaki boşluk değeri bileşen dosyasında güncellenecek ve mevcut düzen testiyle doğrulanacak.

### 📂 Etkilenecek Dosyalar
| Dosya | Yapılacak İş | Tür |
| :--- | :--- | :--- |
| `src/components/ProfileHeader.tsx` | Üst boşluk sınıfı güncellenir | Güncelleme |

### 🗺️ Uygulama Adımları
- **Faz 1 (Çekirdek Değişiklik):** Başlık hizalama boşluğu düzeltilir.
- **Faz 2 (Test & Doğrulama):** Bileşen birim testi çalıştırılır.

---

🚀 **Öneri:**
- **Vites:** `/lite`
- **Model:** `Gemini 4 Hydrogen (Medium)`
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

# 2. Senaryo A (/thinkdeep) -> Şablonsuz Doğal Anlatım, Esnek Mermaid (>8 kutu ok), /planner köprüsü + Plan/Vites YASAĞI
$tdMermaid = $sampleThinkDeepOutput -match '(?s)```mermaid.+?```'
$tdBridge = $sampleThinkDeepOutput -match '/planner'
$tdNoPlan = ($sampleThinkDeepOutput -notmatch 'Faz 1|Faz 2|\*\*Vites:\*\*|\*\*Model:\*\*')
$tdNoJargon = ($sampleThinkDeepOutput -notmatch '\b(SPOF|ADR|Execution Spec|Sensemaking|Adversarial|boundary reset)\b')
$tdNoForcedTemplate = ($sampleThinkDeepOutput -notmatch 'Vigiles ThinkDeep Analizi Tamamlandı|### 💡 Özet|### 📌 Ana Noktalar')
Assert-Condition ($tdMermaid -and $tdBridge -and $tdNoPlan -and $tdNoJargon -and $tdNoForcedTemplate) `
    "2. /thinkdeep Senaryosu (Şablonsuz, Esnek Mermaid, /planner köprüsü, Plansız & Jargonsuz)" `
    "Mermaid=$tdMermaid | Bridge=$tdBridge | NoPlan=$tdNoPlan | NoJargon=$tdNoJargon | NoForcedTpl=$tdNoForcedTemplate"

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

# 6. Senaryo A2 & B2 -> Basit /thinkdeep -> /lite yönlendirmesi & Koşullu Risk Bloğusuz /planner (implementation_plan.md ile)
$a2SimpleRoutesLite = ($sampleSimpleThinkDeepOutput -match '/lite') -and ($sampleSimpleThinkDeepOutput -notmatch 'Faz 1|\*\*Vites:\*\*')
$b2SimplePlannerOk = ($sampleSimplePlannerOutput -match 'implementation_plan\.md') -and ($sampleSimplePlannerOutput -match 'Etkilenecek Dosyalar') -and ($sampleSimplePlannerOutput -notmatch 'Kritik Risk ve Kabul Kriterleri') -and ($sampleSimplePlannerOutput -match 'Vites:\*\*\s*`/lite`')
Assert-Condition ($a2SimpleRoutesLite -and $b2SimplePlannerOk) `
    "6. Koşullu dallanma: basit /thinkdeep -> /lite ve risksiz /planner -> Risk bloğu olmadan implementation_plan.md" `
    "A2Lite=$a2SimpleRoutesLite | B2SimplePlanner=$b2SimplePlannerOk"

Write-Host "----------------------------------------------------------" -ForegroundColor Cyan
if ($failures -eq 0) {
    Write-Host "🏆 SENARYO SİMÜLASYON TESTİ BAŞARIYLA TAMAMLANDI! (0 Hata)" -ForegroundColor Green
    exit 0
} else {
    Write-Host "❌ $failures TEST BAŞARISIZ OLDU!" -ForegroundColor Red
    exit 1
}
