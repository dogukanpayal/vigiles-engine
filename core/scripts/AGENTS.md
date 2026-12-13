# core/scripts/ — Kanca, Güvenlik ve Oturum Betiği Kuralları
*Bu kurallar yalnızca `core/scripts/` altında betik geliştirirken veya düzenlerken yüklenir (`< 3 KB`).*

## 1. Kodlama & UTF-8 BOM Zorunluluğu
- **UTF-8 BOM (`EF BB BF`):** Windows PowerShell 5.1 uyumu için her `.ps1` dosyası mutlaka `EF BB BF` BOM başlığıyla kaydedilmelidir; `edit_file`/`write_file` sonrası BOM baytlarını doğrula.
- **Taşınabilir Yol Çözümleme:** Kişisel kullanıcı yolları (`C:\Users\...`) asla sabit yazılmaz; `$HOME`, `$PSScriptRoot`, `%USERPROFILE%` ve test izolasyonu için `$env:VIGILES_CONFIG_DIR` geçersiz kılmaları desteklenir.

## 2. Kanca & JSON Protokol Hijyeni
- **Temiz Stdin/Stdout:** Kancalar stdin JSON'unu BOM temizleyerek (`Trim([char]65279)`) okumalı, yalnızca geçerli UTF-8 JSON (`{"decision":"allow|deny",...}`) döndürmeli ve stdout'a debug metni basmamalıdır.
- **Sohbet Kimliği Zinciri:** `command_watchdog.ps1`, `invoke_with_timeout.ps1`, `session_file_ledger.ps1` ve `chat_diff_viewer.ps1` zincirinde çağıran `ConversationId` korunur; salt-okunur komutlar `cmd_snap_*.json` kirliliği üretmez.
- **Nokta-Kaynak & Git Stdin Hijyeni:** Başka betiklerce `.` ile yüklenecek yardımcılar (`gitignore_advisor.ps1`) CLI girişini `$MyInvocation.InvocationName -ne '.'` ile korumalı, işlevleri `Function:script:` kapsamına yükseltmeli ve `git check-ignore --stdin` akışını `BaseStream.Close()` + UTF-8 No-BOM baytlarıyla kapatmalıdır.

## 3. İzolasyon & Güvenlik Kalkanı
- **Bayrak Sınırı:** `.vigiles_active` olmayan normal sohbetlerde `vigiles_session_hook.ps1`, `sentinel_guard.ps1` ve `on_mission_complete.ps1` hiçbir yan etki üretmeden anında `exit 0` (`allow` / `{}`) döner.
- **Zero-Leak & Kilit:** `.env`/API anahtarı, `.vigiles-raporlar` push girişimleri, `moment`/`lodash` kurulumları veya worktree dışı ana klasör yazma denemeleri `deny` ile durdurulur; çoklu oturum dosya yazımları Mutex altında yürütülür.
- **Kanca & Kurulum Temizliği:** Ortak kanca betiğinden özellik sökülürken güvenlik/worktree çekirdeği korunur ve `install.ps1` hem eski küresel dosyaları hem de `hooks.json` içindeki emekli anahtarı açıkça siler.
