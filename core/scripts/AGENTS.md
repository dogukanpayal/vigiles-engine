# core/scripts/ — Kanca, Güvenlik ve Oturum Betiği Kuralları
*Bu kurallar yalnızca `core/scripts/` altında betik geliştirirken veya düzenlerken yüklenir (`< 3 KB`).*

## 1. Kodlama & UTF-8 BOM Zorunluluğu
- **UTF-8 BOM (`EF BB BF`):** Windows PowerShell 5.1 uyumu için her `.ps1` dosyası mutlaka `EF BB BF` BOM başlığıyla kaydedilmelidir; `edit_file`/`write_file` sonrası BOM baytlarını doğrula.
- **Taşınabilir Yol Çözümleme:** Kişisel kullanıcı yolları (`C:\Users\...`) asla sabit yazılmaz; `$HOME`, `$PSScriptRoot`, `%USERPROFILE%` ve test izolasyonu için `$env:VIGILES_CONFIG_DIR` geçersiz kılmaları desteklenir.

## 2. Kanca & JSON Protokol Hijyeni
- **Temiz Stdin/Stdout:** Kancalar stdin JSON'unu BOM temizleyerek (`Trim([char]65279)`) okumalı, yalnızca geçerli UTF-8 JSON (`{"decision":"allow|deny",...}`) döndürmeli ve stdout'a debug metni basmamalıdır.
- **Sohbet Kimliği Zinciri:** `command_watchdog.ps1`, `invoke_with_timeout.ps1` ve `project_write_lock.ps1` zincirinde çağıran `ConversationId` ve `subagent_map.json` üst-sohbet eşlemesi korunur; salt-okunur komutlar `cmd_snap_*.json` kirliliği üretmez.
- **Nokta-Kaynak & Git Stdin Hijyeni:** Başka betiklerce `.` ile yüklenecek yardımcılar (`gitignore_advisor.ps1`) CLI girişini `$MyInvocation.InvocationName -ne '.'` ile korumalı, işlevleri `Function:script:` kapsamına yükseltmeli ve `git check-ignore --stdin` akışını `BaseStream.Close()` + UTF-8 No-BOM baytlarıyla kapatmalıdır.

## 3. İzolasyon, Sıfır Oto-Git & Yazma Kilidi
- **Bayrak Sınırı:** `.vigiles_active` olmayan normal sohbetlerde `vigiles_session_hook.ps1`, `sentinel_guard.ps1` ve `on_mission_complete.ps1` müdahale etmeden `exit 0` (`allow` / `{}`) döner; buna karşılık `project_write_lock.ps1` ve `command_watchdog.ps1` tüm sohbetlerde evrenseldir.
- **Tek Yazıcı Kuyruğu & Evrensel Zero Auto-Git:** Aynı proje kökünde yalnızca 1 ana sohbet + alt ajanları Mutex altındaki yazma kilidini (`locks/<hash>.json`) tutar; `Stop` yalnızca `fullyIdle -ne $false` veya `USER_CANCELED|ERROR` iken kilidi açar ve `git add/commit/push` normal sohbetlerde kesin engellenir. Yalnızca kullanıcının `/push` yazdığı tek turda ayrı adımlar ve evrensel `.env`/gizli anahtar/rapor/`--force` süzgeciyle izin verilir.
- **Zero-Leak & Kurulum Temizliği:** `.env`/API anahtarı, `.vigiles-raporlar` ekleme girişimleri ve `moment`/`lodash` kurulumları `deny` ile durdurulur; `install.ps1` hem emekli küresel dosyaları/yetenekleri hem de `hooks.json` içindeki emekli anahtarları siler.
