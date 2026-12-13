# core/templates/ — Şablon ve Tasarım Sözleşmesi Kuralları
*Bu kurallar yalnızca `core/templates/` altında şablon veya rapor arayüzü düzenlerken yüklenir (`< 3 KB`).*

## 1. Tek Gerçek Kaynak (SSOT) & Eşitleme
- **Merkezi Şablonlar:** `DESIGN.template.md`, `DURUM.template.md`, `KURALLAR.template.md`, `gitignore_profiles.json`, `visual_report.template.html` ve `mcp_bridges.json` yalnızca bu klasörde barındırılır; kopya `ui/` klasörü oluşturulmaz.
- **Anayasa Eşlemesi:** `KURALLAR.template.md`, kök `KURALLAR.md` ile içerik ve `< 10 KB` bütçe açısından senkron tutulur; mevcut `* [KURAL-NNN]: ...` numaralandırma formatı bozulmaz.
- **Dağıtım Senkronu:** Şablon değişiklikleri sonrası çalışma dizinindeki kopyalar `install.ps1` ile `~/.gemini/config/templates/` altına aktarılır.

## 2. Anti-Slop UI Hijyeni
- HTML/CSS şablonlarında (`visual_report.template.html`) `design` skill'i (`WCAG AA`, `:focus-visible`, `375px` taşmasızlık, semantik tokenlar) uygulanır; harici CDN ve rastgele emoji/gradient slop eklenmez.
