# 🏛️ Vigiles Engine (Kurşungeçirmez 19 Elemanlı Otonom Yazılım Şirketi)
## Nihai Sistem Mimarisi ve Operasyonel El Kitabı (Master Handbook)

> **Sürüm:** 3.1 (Çekirdek Kanca, Watchdog & Proje Başına Tek Yazıcı Kuyruğu Entegreli)  
> **Durum:** ✅ ÜRETİME HAZIR (PRODUCTION-READY)  
> **Mühendislik Vitesi:** 🚀 Otonom Yazılım Fabrikası  

---

## 📌 1. Sistemin Özeti ve Vizyonu

Bu sistem, Google Antigravity'yi sıradan bir "kod tamamlama sohbet botu" olmaktan çıkarıp, **kendi kendine planlayan, yazan, test eden, stres saldırısı yapan, denetleyen ve kalıcı hafızasına ders çıkaran otonom bir yazılım şirketine** dönüştürmüştür.

```mermaid
flowchart TD
    subgraph Strateji ["1. DÜŞÜNCE & KARAR"]
        U["1. SİZ (Şirket Sahibi / Vibe Coder)"]
        M["2. BAŞ MİMAR (Lead Planner)"]
        F["3. FİGMA KÖPRÜSÜ"]
        K["4. KARAR SÜZGECİ (Gatekeeper)"]
    end

    subgraph Yonetim ["2. ORKESTRASYON & ŞANTİYE"]
        O["5. ORKESTRATÖR (Task Assigner)"]
        D["7. DURUM.md (Canlı Şantiye)"]
        UB["6. USTA BAŞI (Code Reviewer)"]
    end

    subgraph Uretim ["3. İŞÇİLER & GÜVENLİK"]
        W["7. İŞÇİLER (Autonomous Workers)"]
        P["8. PERFORMANS (Anti-Bloat)"]
        S["9. GÜVENLİK (Zero-Leak Guard)"]
        T["10. DERLEYİCİ & LİNT (Linter)"]
    end

    subgraph Dogrulama ["4. ÇİFT KANATLI TEST & YARGI"]
        TT["11. ÖZEL TESTÇİ (TDD Savunucusu)"]
        KM["12. KAOS MÜHENDİSİ (Stres Testi)"]
        BY["13. BAĞIMSIZ YARGIÇ (Supreme Judge)"]
        RD["15. RED DÖNGÜSÜ (Fix Loop)"]
    end

    subgraph Hafiza ["5. HAFIZA & TESLİMAT"]
        HU["14. HAFIZA UZMANI (KURALLAR.md)"]
        VR["16. GÖRSEL RAPOR (/rapor)"]
        GN["17. GECE NÖBETÇİSİ (03:00 Devriyesi)"]
        CD["18. HATA DEDEKTİFİ (Sentry)"]
        GP["19. GİT & PR FABRİKASI"]
    end

    U --> M --> K --> O --> W
    W --> TT --> KM --> BY
    BY -- "Ret (Defect)" --> RD --> W
    BY -- "Onay (Approved)" --> HU & VR & GP
```

---

## 👥 2. 19 Elemanlı Kadro ve Rol Dağılımı

| # | Eleman / Birim | Görevi ve Sorumluluğu | Tetiklenme Sinyali |
| :-: | :--- | :--- | :--- |
| **1** | **SİZ (Şirket Sahibi / Vibe Coder)** | Vizyonu belirler, çıktıyı ve görsel kanıtları inceler. | Kullanıcı İstemi / Prompt |
| **2** | **BAŞ MİMAR (Lead Planner)** | Proje sözleşmesini ve kabul kriterlerini `DURUM.md`'ye çizer. | `write_file(DURUM.md)` |
| **3** | **FİGMA TASARIM KÖPRÜSÜ** | Tasarım token'larını (HEX renkler, padding, tipografi) aktarır. | Figma MCP / Stil Kararları |
| **4** | **KARAR SÜZGECİ (Gatekeeper)** | Tek yönlü (Tip 1) kritik mimari kararlarda interaktif pop-up açar. | `ask_question` aracı |
| **5** | **ORKESTRATÖR & BEYİN** | Alt ajanları (subagents) izole görevlere ve branch'lere atar. | `invoke_subagent` |
| **6** | **USTA BAŞI (Reviewer)** | Kod hijyenini, SOLID ve Clean Code ilkelerini denetler. | `read_file` & Kod Analizi |
| **7** | **İŞÇİLER (Workers)** | TDD kırmızı fazını yeşile çevirecek üretim kodunu yazar. | `write_file` / `edit_file` |
| **8** | **PERFORMANS (Anti-Bloat)** | 15MB+ gereksiz paketleri ve yavaş sorguları engeller. | Sentinel Kancası (`sentinel_guard.ps1`) |
| **9** | **GÜVENLİK (Zero-Leak)** | Kod içine açık API key veya secret yazılmasını bloke eder. | Sentinel Kancası (`sentinel_guard.ps1`) |
| **10** | **DERLEYİCİ & LİNT** | Statik tip ve sözdizimi doğrulaması yapar. | `tsc` / `pylint` / PowerShell derleyici |
| **11** | **ÖZEL TESTÇİ (Tester)** | İşçi kod yazmadan önce TDD birim testlerini yazar. | `Test-*.ps1` / `npm test` |
| **12** | **KAOS MÜHENDİSİ** | Eşzamanlı çekim (race condition) ve sınır saldırıları yapar. | `Chaos-*.ps1` |
| **13** | **BAĞIMSIZ YARGIÇ** | Zero-Trust prensibiyle kabul kriterlerini ve test kanıtlarını inceler. | Mühürleme Aşaması (`DURUM.md`) |
| **14** | **HAFIZA UZMANI** | Görevden öğrenilen dersleri `KURALLAR.md` anayasasına işler. | `edit_file(KURALLAR.md)` |
| **15** | **RED DÖNGÜSÜ (Fix Loop)** | Yargıç reddederse açık kusur (defect) açıp işçiyi geri gönderir. | Yargıç Ret Kararı |
| **16** | **GÖRSEL RAPOR (`/rapor`)** | UI değişikliklerinde ekran görüntülü yerel HTML raporu üretir. | `visual_report_generator.ps1` |
| **17** | **GECE NÖBETÇİSİ** | Gece 03:00'te uykuda refactoring ve güvenlik taraması yapar. | `gece_nobetci.ps1` / cron |
| **18** | **HATA DEDEKTİFİ** | Sentry MCP hatalarını TDD testine çevirir. | Sentry MCP |
| **19** | **MANUEL GİT KONTROLÜ** | Evrensel sıfır otomatik git prensibi; `project_write_lock.ps1` tüm `git add/commit/push` çağrılarını engeller, teslim kullanıcıdadır. | `project_write_lock.ps1` |

---

## 🛠️ 3. Çekirdek Kanca ve İzolasyon Altyapısı

Sistem oturum izolasyonu, yazma kilidi ve güvenliği dört hafif çekirdek katmanıyla yürütür:

* **Oturum Kancası (`vigiles_session_hook.ps1`):** Yalnızca `/pro` ve `/lite` komutlarında `.vigiles_active` bayrağını koyar ve oturum kaydını başlatır.
* **Proje Başına Tek Yazıcı Kuyruğu (`project_write_lock.ps1`):** Aynı projede tek ana sohbet (ve alt ajanları) yazma kilidini tutar, diğerlerini `schedule` + 3dk/1dk `ask_question` eskalasyonuyla sıraya alır ve evrensel Sıfır Oto-Git (`git add/commit/push` deny) uygular.
* **Güvenlik Muhafızı (`sentinel_guard.ps1`):** `.env`, açık API anahtarları, şişkin paketler ve `.vigiles-raporlar` sızıntılarını engeller.
* **Komut Bekçisi (`command_watchdog.ps1`):** Watch-mode ve interaktif terminal tuzaklarını engeller, donan süreç ağaçlarını keser.

---

## 📂 4. Dosya ve Dizin Haritası

```text
~/.gemini/config/                              <-- KÜRESEL SİSTEM MERKEZİ
├── hooks.json                                 # Sentinel, Session, Watchdog, WriteLock, TokenMeter & Readonly Kancaları
├── scripts/
│   ├── vigiles_session_hook.ps1               # /pro & /lite Oturum Başlatıcısı
│   ├── sentinel_guard.ps1                     # Zero-Leak & Anti-Bloat Kalkanı
│   ├── command_watchdog.ps1                   # Evrensel Sıkışan Komut Önleyici
│   ├── project_write_lock.ps1                 # Proje Başına Tek Yazıcı Kuyruğu & Evrensel Zero Auto-Git
│   ├── think_readonly_guard.ps1               # /think (/t), /thinkquick, /planner & /summary Salt-Okunur Kanca
│   └── gece_nobetci.ps1                       # 03:00 Gece Nöbetçisi Denetçisi
├── templates/
│   ├── DURUM.template.md                      # Şantiye Defteri Şablonu
│   ├── KURALLAR.template.md                   # Şirket Anayasası Şablonu
│   ├── visual_report.template.html            # Offline Görsel Değişiklik Raporu Şablonu
│   ├── gitignore_profiles.json                # Teknoloji Bazlı .gitignore Profilleri
│   └── mcp_bridges.json                       # MCP Köprüleri
└── skills/
    ├── pro/                                   # Otonom Vigiles Yeteneği & Rol Kartları
    ├── thinkquick/, think/, t/, summary/ & planner/ # Hızlı Düşünce (/thinkquick), Consilium (/think, /t), Özet (/summary) & Planlayıcı (/planner)
    ├── lite/, l/ & vigiles-light/             # Vigiles Light (/lite) Cerrahi Müdahale Protokolü
    └── rapor/, gitignore/, design/

Workspace (Proje Kök Dizini)
├── DURUM.md                                   # Canlı Şantiye Defteri (Son durum & karne; <artifactDirectoryPath> altında)
├── KURALLAR.md                                # Şirket Anayasası (KURAL-001 - KURAL-029)
├── tests/                                     # 11 Paket Sistem, İzolasyon & Kaos Testleri
├── install.ps1                                # Taşınabilir & Hook-Merge Destekli Kurulum Betiği
└── Run-MasterVerification.ps1                 # Konsolide 11/11 Sistem Doğrulayıcı
```

---

## 🚀 5. Yeni Bir Projede Nasıl Kullanılır?

Sistemi gelecekteki herhangi bir projenizde devreye almak için:

1. **Yetenek Çağrısı:**  
   Sohbete doğrudan `/pro` yazın veya *"Vigiles modunu başlat"* deyin.
2. **Otomatik Kurulum:**  
   Baş Mimar projede `DURUM.md` ve `KURALLAR.md` dosyalarını otomatik olarak açar.
3. **Görsel Rapor & Güvenli Manuel Teslim:**
   UI değişiklikleri sonrasında `/rapor` ile yerel görsel özet üretebilir, ardından tüm değişiklikleri kendi kontrolünüzde manuel `git commit` ve `git push` ile yayınlayabilirsiniz.
4. **Vizyonu Verin:**  
   Şirket Sahibi olarak vizyonunuzu söyleyin; fabrika planlama, TDD, güvenlik kontrolü, kaos testi ve yargıç onayını otonom olarak yönetsin!

---

## 🏆 6. Büyük Sistem Doğrulama Karnesi (100% Yeşil)

| Test Paketi | Test Edilen Bileşen | Sonuç |
| :--- | :--- | :---: |
| `Test-Auth.ps1` | Argon2/PBKDF2 Parola Hashleme & Timing-Safe Karşılaştırma | ✅ GEÇTİ |
| `Test-Coupon.ps1` | Minimum Sepet Tutarı, Tek Kullanımlık Kupon Doğrulama | ✅ GEÇTİ |
| `Test-Wallet.ps1` | Bakiye Yükleme, Harcama, 10.000 TL Strict Cap Koruması | ✅ GEÇTİ |
| `Test-TwoFactor.ps1` | 6 Haneli OTP Üretimi, 60s TTL, 3 Hatalı Denemede Kilit | ✅ GEÇTİ |
| `Chaos-Coupon.ps1` | Çift Kullanım Yarış Durumu (Race Condition) Saldırısı | ✅ PÜSKÜRTÜLDÜ |
| `Chaos-Wallet.ps1` | 10 Paralel Harcama & Milyon TL Bakiye Enjeksiyonu | ✅ PÜSKÜRTÜLDÜ |
| `Chaos-TwoFactor.ps1` | 100 Seri Kaba Kuvvet (Brute-Force) & Replay Saldırısı | ✅ PÜSKÜRTÜLDÜ |
| **KONSOLİDE RAPOR** | **Tüm Sistem Bileşenleri (7/7 Paket, 0 Hata)** | **✅ %100 BAŞARILI** |
