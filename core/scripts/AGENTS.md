# core/scripts/ — Kanca, Telemetri ve Oturum Betiği Kuralları
*Bu kurallar yalnızca `core/scripts/` altında betik geliştirirken veya düzenlerken yüklenir (`< 3 KB`).*

## 1. Kodlama & UTF-8 BOM Zorunluluğu
- **UTF-8 BOM (`EF BB BF`):** Windows PowerShell 5.1 uyumu için her `.ps1` dosyası mutlaka `EF BB BF` BOM başlığıyla kaydedilmelidir; `edit_file`/`write_file` sonrası BOM baytlarını doğrula.
- **Taşınabilir Yol Çözümleme:** Kişisel kullanıcı yolları (`C:\Users\...`) asla sabit yazılmaz; `$HOME`, `$PSScriptRoot`, `%USERPROFILE%` ve test izolasyonu için `$env:VIGILES_CONFIG_DIR` / `$env:VIGILES_TELEMETRY_PORT` geçersiz kılmaları desteklenir.

## 2. Kanca & JSON Protokol Hijyeni
- **Temiz Stdin/Stdout:** Kancalar stdin JSON'unu BOM temizleyerek (`Trim([char]65279)`) okumalı, yalnızca geçerli UTF-8 JSON (`{"decision":"allow|deny",...}`) döndürmeli ve stdout'a debug metni basmamalıdır.
- **Sohbet Kimliği Zinciri:** `command_watchdog.ps1`, `invoke_with_timeout.ps1`, `session_file_ledger.ps1` ve `chat_diff_viewer.ps1` zincirinde çağıran `ConversationId` korunur; salt-okunur komutlar `cmd_snap_*.json` kirliliği üretmez.

## 3. İzolasyon & Akıllı Rol Dağıtımı
- **Bayrak Sınırı:** `.vigiles_active` olmayan oturumlarda kancalar sıfır telemetri üreterek anında `exit 0` döner; `.live_active` yoksa Port `9999` başlatılmaz.
- **Düğüm Eşlemesi:** Salt-okunur depo/dosya taramaları `node-architect`, `DURUM.md` `node-architect` (Aşama 2), `KURALLAR.md` veya `AGENTS.md` yazımları `node-memory` (Aşama 14), gerçek git dağıtımı `node-pr` düğümünü tetikler.
- **Zero-Leak & Kilit:** `.env`/API anahtarı veya worktree dışı ana klasör yazma girişimleri `deny` ile durdurulur; çoklu oturum dosya yazımları Mutex altında yürütülür.
