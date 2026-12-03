---
name: rapor
description: >-
  Generates a lightweight, token-efficient HTML visual change report with screenshots
  and short Turkish descriptions of UI changes made in the session, while strictly
  ensuring reports are added to .gitignore and blocked from GitHub push. Triggered when
  the user types /rapor or asks for a visual report of UI changes.
---

# 🖼️ Vigiles Görsel Değişiklik Raporu (/rapor)

Bu yetenek (skill), kullanıcı **/rapor** yazdığında `/pro` veya `/lite` sırasında uygulamanın görünen arayüzünde (UI) yapılan değişiklikleri **en az token harcayarak**, sade ve şatafatsız bir **HTML** rapor olarak hazırlar.

---

## ⚡ Düşük Token & Sıfır HTML Maliyeti Kuralları

1. **ASLA Sıfırdan HTML/CSS Yazma:** Rapor arayüzünü LLM ile yazmak yasaktır. Tüm HTML üretimi ve Base64 fotoğraf gömme işi `visual_report_generator.ps1` betiğiyle (**0 HTML token**) yapılır.
2. **Gereksiz Dosya / Geçmiş Taraması Yapma:** Tüm sohbet geçmişini veya değişmeyen arka plan dosyalarını tarama; yalnızca değişen UI katmanına odaklan.
3. **Kısa ve Sade Açıklama:** Her ekran görüntüsü için **1–2 sade Türkçe cümle** yeterlidir (örn. *"Kaydet butonunun rengi birincil vurgu rengine güncellendi."*).
4. **Sadece Görsel İşlerde Üret:** Oturumda görünen arayüzde hiçbir değişiklik yapılmadıysa (salt backend/CLI/betik/doküman işi) gereksiz ekran görüntüsü alma; kullanıcıya raporlanacak görsel değişiklik bulunmadığını bildir ve bitir.

---

## 📋 İcra Akışı

### Adım 1: Çalışma Dizinini ve Mevcut Kanıtı Kontrol Et
- Oturum paralel `.worktrees/pro-<id>` içindeyse hedef proje yolu olarak aktif worktree yolunu, değilse mevcut çalışma dizinini al.
- `<artifactDirectoryPath>/visual_changes.json` dosyasının mevcut olup olmadığını kontrol et:
  * **Durum A (`/pro` Sonrası — Hazır Manifest):** `visual_changes.json` ve `.png` dosyaları Özel Tester tarafından zaten oluşturulduysa görselleri yeniden `read_file` ile okuma (**0 ekstra görsel token**). Doğrudan Adım 2'ye geç.
  * **Durum B (`/lite` Sonrası veya Eksik Ekran Görüntüsü):** `visual_changes.json` yoksa önce `git status --short` ile yalnızca değişen UI dosyalarını gör (`.html`, `.css`, `.scss`, `.jsx`, `.tsx`, `.vue`, `.svelte`).
    - `<artifactDirectoryPath>` içinde güncel `.png` ekran görüntüsü yoksa, yalnızca değişen sayfayı/bileşeni (`browser` alt ajanı veya mevcut test/sunucu akışıyla) açıp 1–3 adet sade `.png` ekran görüntüsü al.
    - Her ekran görüntüsü için 1–2 cümlelik kısa Türkçe açıklama ile `<artifactDirectoryPath>/visual_changes.json` dosyasını yaz:
      ```json
      {
        "taskSummary": "Kısa görev özeti",
        "items": [
          {
            "screenshot": "tam/veya/artifact/yolu.png",
            "title": "Kısa başlık",
            "description": "1-2 cümle sade Türkçe açıklama.",
            "files": ["degisen/dosya.tsx"],
            "badge": "Güncellendi"
          }
        ]
      }
      ```

### Adım 2: HTML Raporu Üret ve Otomatik `.gitignore` Kaydı Yap
Aşağıdaki PowerShell komutunu çalıştır:
```powershell
$gen = if (Test-Path ".\core\scripts\visual_report_generator.ps1") { ".\core\scripts\visual_report_generator.ps1" } else { "$HOME\.gemini\config\scripts\visual_report_generator.ps1" }
powershell -NoProfile -ExecutionPolicy Bypass -File $gen -ProjectDir "<aktif_proje_veya_worktree_yolu>" -ArtifactDir "<artifactDirectoryPath>" -Json
```

Betik otomatik olarak şunları yapar:
1. Rapor yazılmadan önce hedef projenin `.gitignore` (ve `.git/info/exclude`) dosyasına `.vigiles-raporlar/` ve `*.vigiles-rapor.html` kurallarını ekler.
2. Fotoğrafları tekil HTML dosyasının içine gömer (`Base64`), XSS kaçışı uygular ve `<proje>/.vigiles-raporlar/rapor-*.vigiles-rapor.html` dosyasına kaydeder.
3. Yan panel önizlemesi için `<artifactDirectoryPath>/visual_report.html` kopyasını oluşturur.

### Adım 3: Yan Panelde Aç & Teslim Et
- `<artifactDirectoryPath>/visual_report.html` oluşturulduysa Antigravity sağ önizleme panelini açmak için `<title>` satırında tek satırlık `edit_file` çağrısı yap (`ArtifactMetadata` ile `UserFacing: true`, `RequestFeedback: false`):
  * **Target:** `<title>Görsel Değişiklik Raporu</title>`
  * **Replacement:** `<title>Görsel Değişiklik Raporu 🟢</title>`
- Kullanıcıya yalnızca şu kısa özeti sun:
  * 📄 **Rapor Dosyası:** Tıklanabilir `file:///` bağlantısı (`reportUrl`)
  * 🖼️ **Listelenen Görsel:** Kaç adet ekran görüntüsü ve kısa açıklama eklendiği
  * 🛡️ **GitHub Koruması:** Raporun `.gitignore` içine kaydedildiği ve `/push` / `/pushadd` üzerinden GitHub'a gönderilmesinin kesin olarak engellendiği
