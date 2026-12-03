# core/templates/ — Şablon, HUD ve Tasarım Sözleşmesi Kuralları
*Bu kurallar yalnızca `core/templates/` altında şablon, HUD veya Playground düzenlerken yüklenir (`< 3 KB`).*

## 1. Tek Gerçek Kaynak (SSOT) & Eşitleme
- **Merkezi Şablonlar:** Tüm HUD (`live_mission_control.html`, `live_mission_control_light.html`), `live_playground.html`, `DESIGN.template.md`, `DURUM.template.md` ve `KURALLAR.template.md` yalnızca bu klasörde barındırılır; kopya `ui/` klasörü oluşturulmaz.
- **Anayasa Eşlemesi:** `KURALLAR.template.md`, kök `KURALLAR.md` ile içerik ve `< 10 KB` bütçe açısından senkron tutulur; mevcut `* [KURAL-NNN]: ...` numaralandırma formatı bozulmaz.
- **Dağıtım Senkronu:** Şablon değişiklikleri sonrası çalışma dizinindeki kopyalar `install.ps1` ile `~/.gemini/config/templates/` altına aktarılır.

## 2. HUD Sözleşmesi & Karakter Güvenliği
- **Zorunlu DOM Kimlikleri:** `live_mission_control.html` içindeki `id="node-figma"`, `id="badge-figma"`, `node-memory`, `node-sentinel`, `node-sentry`, `node-pr` ve `#auxiliary-section` yapıları telemetri testleri tarafından doğrulanır; silinmez veya yeniden adlandırılmaz.
- **Çoklu Oturum & Türkçe Koruma:** İstemci `?cid=` parametresiyle oturuma kilitlenir; `TextDecoder` + regex mojibake onarım katmanı ile tüm Türkçe karakterler (`İ, Ş, Ğ, ı, ö, ü, ç`) korunur.

## 3. Anti-Slop UI Hijyeni
- HTML/CSS şablonlarında `design` skill'i (`WCAG AA`, `:focus-visible`, `375px` taşmasızlık, semantik tokenlar) uygulanır; inline SVG ikonlar yerine rastgele emoji veya jenerik mor gradient slop eklenmez.
