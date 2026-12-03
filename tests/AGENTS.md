# tests/ — Doğrulama, İzolasyon ve Kaos Testi Kuralları
*Bu kurallar yalnızca `tests/` altında test yazarken veya güncellerken yüklenir (`< 3 KB`).*

## 1. İzole Ortam & Sıfır Kirlilik
- **Gerçek Konfigürasyonu Koru:** Testler kullanıcının gerçek `~/.gemini/config` dizinine veya canlı `9999` sunucu durumuna yazamaz; `$env:VIGILES_CONFIG_DIR` için geçici temp klasör ve alternatif test portu (örn. `19989`) kullanır.
- **Kesin Temizlik:** Her test betiği oluşturduğu temp dizinleri, sahte git repolarını ve arka plan süreçlerini `finally` bloğunda temizler.

## 2. Sıkışmayan ve Deterministik Koşum
- **Watch-Mode Yasağı:** Tüm testler `.\Run-MasterVerification.ps1` içinde `CI=true`, `GIT_TERMINAL_PROMPT=0`, kapalı stdin ve paket başı OS timeout (`taskkill /T /F`) korumasıyla tek seferlik koşar; etkileşimli komut veya `Read-Host` kullanılamaz.
- **Kayıt Zorunluluğu:** Yeni eklenen her `Test-*.ps1`, `Scenario-*.ps1` veya `Chaos-*.ps1` dosyası `Run-MasterVerification.ps1` içindeki `$suites` listesine eklenir.

## 3. UTF-8 BOM & Kanıt Standardı
- **BOM Doğrulaması:** Değiştirilen veya yeni eklenen her `.ps1` betiği için `EF BB BF` UTF-8 BOM kontrolü yapılır.
- **Çift Yönlü Doğrulama:** Testler yalnızca mutlu yolu değil, sınır değerlerini (ör. dosya boyutu aşımı, sahte dosya adı eşleşmesi, kilit çakışması) da reddettiğini kanıtlamalıdır.
