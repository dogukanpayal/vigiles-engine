# 🏛️ Vigiles Engine
### Kurşungeçirmez Otonom Yazılım Şirketi ve Güvenlik Kalkanı

[![Tests](https://img.shields.io/badge/Tests-15%2F15%20Passing-brightgreen?style=flat-square&logo=powershell)](./Run-MasterVerification.ps1)
[![Platform](https://img.shields.io/badge/Antigravity-2.0%20Ready-blue?style=flat-square&logo=google)](https://antigravity.google)
[![Architecture](https://img.shields.io/badge/Protocol-Vigiles%20Autonomous-purple?style=flat-square)](#-sistem-mimarisi)
[![Security](https://img.shields.io/badge/Security-Zero--Leak%20%26%20Anti--Bloat-red?style=flat-square)](#-g%C3%BCvenlik-ve-performans-muhaf%C4%B1zlar%C4%B1)

> **Google Antigravity'yi sıradan bir kod tamamlama asistanından, kendi kendine plan çizen, test yazan, stres saldırısı yapan, denetleyen ve kalıcı hafızasına ders çıkaran kurumsal bir yazılım fabrikasına dönüştüren otonom mühendislik protokolü.**

---

## 🌟 Neden Vigiles Engine?

Antik Roma'da şehri gece gündüz koruyan muhafızlardan (*Vigiles Urbani*) ilham alan **Vigiles Engine**, geleneksel yapay zeka asistanlarının pasif "prompt-cevap" sığlığını yıkar. Sisteminize bir **Staff/Principal Software Engineer ve Operasyon Orkestratörü** gibi yaklaşır:

1. **Kör Kodlama Yasağı (Never Code Blindly):** Mimari plan ve kabul kriterleri (`DURUM.md`) çizilmeden tek satır kod yazılmaz.
2. **Kapalı Döngü TDD (Closed-Loop TDD):** İşçi kod yazmadan önce Özel Testçi testleri yazar. Testler patlarsa hatayı kullanıcıya sormadan kendi düzeltir.
3. **Kaos ve Stres Denetimi (Chaos Engineering):** Her servis çift harcama, yarış durumu (race condition), kaba kuvvet (brute-force) ve eksi bakiye saldırılarına maruz bırakılır.
4. **Gerçek Zamanlı Çekirdek Kancaları (Engine Hooks):** Ajanın manuel kontrolüne gerek kalmadan, işletim sistemi düzeyindeki `PreToolUse` kancalarıyla güvenlik, paralel çalışma alanı ve komut zaman aşımı kalkanı devrede tutulur.

---

## 📐 Sistem Mimarisi

```mermaid
flowchart TD
    subgraph S1 ["1. DÜŞÜNCE & KARAR"]
        U["👔 1. SİZ (Şirket Sahibi / Vibe Coder)"]
        M["📐 2. BAŞ MİMAR (Lead Planner)"]
        F["🎨 3. FİGMA TASARIM KÖPRÜSÜ"]
        K["🚦 4. KARAR SÜZGECİ (Gatekeeper)"]
    end

    subgraph S2 ["2. ORKESTRASYON & ŞANTİYE"]
        O["🎯 5. ORKESTRATÖR & BEYİN"]
        D["📋 7. DURUM.md (Canlı Şantiye)"]
        UB["👷 6. USTA BAŞI (Reviewer)"]
    end

    subgraph S3 ["3. ÜRETİM & GÜVENLİK"]
        W["👨‍💻 7. İŞÇİLER (Autonomous Workers)"]
        P["⚡ 8. PERFORMANS (Anti-Bloat)"]
        S["🛡️ 9. GÜVENLİK (Zero-Leak)"]
        T["⚙️ 10. DERLEYİCİ & LİNT"]
    end

    subgraph S4 ["4. ÇİFT KANATLI TEST & YARGI"]
        TT["🧪 11. ÖZEL TESTÇİ (TDD)"]
        KM["🐒 12. KAOS MÜHENDİSİ (Stres)"]
        BY["⚖️ 13. BAĞIMSIZ YARGIÇ (Judge)"]
        RD["❌ 15. RED DÖNGÜSÜ (Fix Loop)"]
    end

    subgraph S5 ["5. HAFIZA & TESLİMAT"]
        HU["🧠 14. HAFIZA UZMANI (KURALLAR.md)"]
        VR["🖼️ 16. GÖRSEL RAPOR (/rapor)"]
        GN["🌙 17. GECE NÖBETÇİSİ (03:00)"]
        CD["🩺 18. HATA DEDEKTİFİ (Sentry)"]
        GP["🔀 19. GİT & PR FABRİKASI"]
    end

    U --> M --> K --> O --> W
    W --> TT --> KM --> BY
    BY -- "Ret (Defect)" --> RD --> W
    BY -- "Onay (Approved)" --> HU & VR & GP
```

---

## 👥 19 Elemanlı Kadro Özeti

| # | Rol | Uzmanlık Alanı |
| :-: | :--- | :--- |
| **1** | **SİZ (Şirket Sahibi)** | Nihai vizyonu çizer, üretilen çıktıyı ve görsel kanıtları inceler. |
| **2** | **BAŞ MİMAR** | Kabul kriterlerini ve sözleşmeyi `DURUM.md` şantiye defterine bağlar. |
| **3** | **FİGMA KÖPRÜSÜ** | HEX renk kodları, fontlar ve padding değerlerini koda aktarır. |
| **4** | **KARAR SÜZGECİ** | Tek yönlü (Tip 1) geri dönülmez kararlarda kullanıcıya pop-up sorar. |
| **5** | **ORKESTRATÖR** | Görevleri parçalar, alt ajanları (subagents) izole branch'lere dağıtır. |
| **6** | **USTA BAŞI** | Kod hijyeni, Clean Architecture ve SOLID prensiplerini denetler. |
| **7** | **İŞÇİLER** | TDD kırmızı fazını yeşile çevirecek üretim kodunu yazar. |
| **8** | **PERFORMANS (Anti-Bloat)** | 15MB+ şişkin kütüphaneleri ve gereksiz N+1 sorguları kilitler. |
| **9** | **GÜVENLİK (Zero-Leak)** | Kod içine açık API anahtarı veya secret yazılmasını engeller. |
| **10** | **DERLEYİCİ & LİNT** | Tip ve derleme hatalarını terminalden doğrular. |
| **11** | **ÖZEL TESTÇİ** | Kod yazılmadan önce birim ve entegrasyon testlerini yazar. |
| **12** | **KAOS MÜHENDİSİ** | Eşzamanlı çekim, sınır aşımı ve bellek sızıntısı saldırıları düzenler. |
| **13** | **BAĞIMSIZ YARGIÇ** | Zero-Trust denetimiyle tüm kanıtları inceler, ONAY MÜHRÜ basar. |
| **14** | **HAFIZA UZMANI** | Öğrenilen kurumsal dersleri `KURALLAR.md` anayasasına işler. |
| **15** | **RED DÖNGÜSÜ** | Yargıç reddederse açık kusur kartı açar ve işçileri düzeltmeye zorlar. |
| **16** | **GÖRSEL RAPOR (`/rapor`)** | UI değişikliklerinde ekran görüntülü yerel HTML raporu üretir. |
| **17** | **GECE NÖBETÇİSİ** | Gece 03:00'te uykuda refactoring ve güvenlik devriyesi yapar. |
| **18** | **HATA DEDEKTİFİ** | Sentry MCP hata loglarını otomatik olarak TDD testine dönüştürür. |
| **19** | **GİT & DEPLOY KONTROLÜ** | Sıfır otomatik git prensibi; iş bitince haber verir, `/push` ile add+commit+push icra eder. |

---

## ⚡ Çift Vitesli Mimari: Vigiles Classic vs. Vigiles Light

Vigiles ekosistemi, işin büyüklüğüne ve risk seviyesine göre **iki ayrı operasyonel vites** sunar:

| Kriter | 🏛️ Vigiles Pro (`/pro`) | ⚡ Vigiles Light (`/lite` veya `/vigiles-light`) |
| :--- | :--- | :--- |
| **Kullanım Amacı** | Büyük özellikler, modül inşası, mimari refactor | Küçük bugfixler, ufak CSS/UI rötuşları, 1-2 dosyalık işler |
| **Hedef Süre** | 2 - 5 dakika (Kapsamlı doğrulama) | **&lt; 30 saniye (Cerrahi hız)** |
| **Ajan Mimarisi** | 19 Elemanlı Kadro / Alt Ajanlar (`invoke_subagent`) | **0 Subagent (Tek oturumda doğrudan icra)** |
| **Planlama Modeli** | `DURUM.md` şantiye defteri + Mimar aşaması | **3 Satırlık Satır İçi (Inline) Mikro-Plan** |
| **Test & Doğrulama** | E2E + Görsel Snapshot QA + Kaos Monkey | **Hedefli Sanity Check (Sadece ilgili birim test / syntax)** |
| **Güvenlik (Zero-Leak)** | ✅ Tavizsiz koruma (API key / .env engeli) | ✅ Tavizsiz koruma (API key / .env engeli) |
| **Git & Dağıtım** | ✅ Sıfır otomatik Git (`/push` ile tek komut) | ✅ Sıfır otomatik Git (`/push` ile tek komut) |

---

## 🚀 İki Aşamalı Güvenli Git Dağıtım Pipeline'ı (`/pushprep` -> `/push`)

Vigiles Engine sisteminde **Sıfır Otomatik Git Prensibi (Zero Auto-Git)** geçerlidir. Sistem geliştirme sırasında asla kullanıcıdan habersiz veya otonom olarak `git add`, `git commit` veya `git push` komutlarını çalıştırmaz:

1. **Hazır Bildirimi:** Tüm TDD testleri, kaos testleri ve Bağımsız Yargıç onayı tamamlandığında sistem dosyaları çalışma dizininde hazır bekletir ve kullanıcıya açık bildirim sunar:
   > 🚀 **Çalışma Tamamlandı ve Doğrulandı!**  
   > Pushlanacak dosyaları incelemek için **`/pushprep`**, doğrudan önizleyip göndermek için **`/push`** komutunu yazabilirsiniz.
2. **Önizleme & Seçici Düzenleme (`/pushprep`, `/pushremove`, `/pushadd`):**
   - **`/pushprep`**: Çalışma ağacındaki tüm dosyaları (`-uall`) ve bekleyen yerel commitleri numaralı manifesto (`.git/vigiles/pushprep.json`) olarak listeler; Zero-Leak kontrolü yapar.
   - **`/pushremove <no|dosya> [--ignore]`**: Seçilen dosyaları bilgisayardan silmeden push paketinden çıkarır (`--ignore` ile `.gitignore`'a işler).
   - **`/pushadd <no|dosya>`**: Çıkarılan, yeni oluşan veya güvenli `.gitignore` dosyalarını pakete dahil eder.
3. **Zorunlu Önizleme Kapılı Seçici `/push`:**
   - Öncesinde `/pushprep` yapılmamışsa doğrudan `/push` pushlamayı durdurur ve önce listeyi onayınıza sunar.
   - Onaylı pakette `git add -A` yerine yalnızca seçili dosyalar pathspec ile sahneye eklenir (`Stage == Manifesto` doğrulaması), commitlenir ve GitHub'a aktarılır.

---

├── core/                                      # Küresel Sistem Bileşenleri
│   ├── skills/                                # Pro (/pro, /p), Gitignore (/gitignore), Rapor (/rapor), Merge (/merge), ChatDiff (/chatdiff), Think (/think, /t), ThinkQuick, Planner, Summary, Design, Lite (/lite, /l), Push
│   │   └── design/                            # Anti-Slop UI Tasarım Disiplini & references/anti_slop_catalog.md
│   ├── templates/                             # Tek Kaynak Şablonlar (Görsel Rapor, Tasarım Sözleşmesi, gitignore_profiles.json)
│   │   └── DESIGN.template.md                 # Proje Bazlı Tasarım Sözleşmesi (DESIGN.md) Şablonu
│   ├── scripts/                               # session/merge/ledger/chatdiff, gitignore_advisor, visual_report_generator, command_watchdog, sentinel_guard, git_push_manager
│   └── hooks.json                             # Taşınabilir Antigravity Engine Lifecycle Hooks
│
├── tests/                                     # Konsolide Sistem, İzolasyon & Kaos Test Paketi (15 Paket)
│   ├── Test-*.ps1                             # Birim, Entegrasyon & Mod Bütünlüğü Doğrulamaları
│   └── Chaos-*.ps1                            # Yüksek Yük, Deadlock ve Yarış Durumu Testleri
│
├── docs/                                      # Kapsamlı Rehberler
│   ├── veteran_system_master_handbook.md      # Büyük Sistem El Kitabı
│   └── antigravity_mastery_playbook.md        # Antigravity İleri Seviye Playbook
│
├── KURALLAR.md                                # Şirket Anayasası (KURAL-001 - KURAL-029)
├── install.ps1                                # Taşınabilir & Hook-Merge Destekli Kurulum Betiği
└── Run-MasterVerification.ps1                 # Konsolide 15/15 Sistem Doğrulayıcı (Paket Başı OS Timeout Korumalı)
```

---

## 🏛️ Vitesler ve Komut Ekosistemi

Antigravity ortamınızı tam donanımlı bir Ar-Ge ve Yazılım Fabrikasına dönüştüren 7 operasyonel vites:

| Vites | Komut | Rol & Amaç | Kod Değiştirir mi? | Alt Ajan (Subagent)? |
| :--- | :--- | :--- | :---: | :---: |
| **ThinkQuick (Hızlı Düşünce)** | `/thinkquick` | Kısa, sade, jargonsuz fikir netleştirme (Tek Tur Salt-Okunur Kanca) | ❌ **ASLA (Sıfır Mutasyon)** | 0 / `research` |
| **Think (Consilium)** | `/think` / `/t` | Derin araştırma, artı/eksi kıyaslaması, risk analizi ve sistem röntgeni (**plansız**) | ❌ **ASLA (Sıfır Mutasyon)** | Salt-Okunur (`research` / `browser`) |
| **Planner (Uygulama Planı)** | `/planner` | Değişecek dosyalar, fazlandırılmış uygulama planı ve `/lite` veya `/pro` önerisi | ❌ **ASLA (Sıfır Mutasyon)** | Salt-Okunur (`research` / `browser`) |
| **Summary (Hızlı Özet)** | `/summary` | Önceki yanıtı (veya belirtilen kapsamı) en fazla 20–25 satırda sıfır araçla sade Türkçeyle özetler | ❌ **ASLA (Sıfır Mutasyon & Sıfır-Araç)** | 0 |
| **Design (Anti-Slop UI Disiplini)** | `/design` *(veya `/ui`, `/anti-slop`)* | 4 satırlık Tasarım Tezi, klişe kara listesi, `DESIGN.md` sözleşmesi, WCAG AA & Takas Testi *(Backend/CLI'da 0 kota)* | 🎨 UI Tasarım & `DESIGN.md` Sözleşmesi | 0 (`design-critic` `/pro` içinde) |
| **Vigiles Pro (Ağır İnşaat)** | `/pro` / `/p` | Sıfırdan modül inşası, ağır refactor, TDD kapalı döngü, Kaos testi, Bağımsız Yargıç onayı | ✅ Evet (19 Elemanlı Kadro) | Dinamik (1-10+) |
| **Vigiles Light (Cerrahi Hız)** | `/lite` / `/l` | Hızlı bugfix, CSS/Tailwind rötüşları, <30s müdahale, hedefli tekil sanity test | ✅ Evet (Nokta Atışı Cerrahi) | 0 |
| **Görsel Değişiklik Raporu** | `/rapor` | Arayüz değişiklikleri için ekran görüntülü ve kısa açıklamalı sade HTML rapor üretir (`.gitignore` + GitHub push engelli, 0 HTML token) | ❌ Yalnızca Yerel Rapor + `.gitignore` | 0 / `browser` *(eksikse)* |
| **Git Push Manager (Dağıtım)** | `/pushprep`, `/pushremove`, `/pushadd`, `/push` | İki aşamalı önizlemeli & seçici Git pipeline'ı (Zero-Leak + Stage Parity + eksik `.gitignore` uyarısı) | ❌ Yalnızca Git Dağıtımı | 0 |
| **Akıllı .gitignore Danışmanı** | `/gitignore` | Teknoloji tespiti + budamalı disk taraması ile çevrimdışı `.gitignore` önerisi, onaylı yazım ve güvenli `-Untrack` | ✅ Onaylı `.gitignore` Yazımı | 0 |
| **Sohbet Değişiklik Görünümü** | `/chatdiff` *(ve `--list`, `<hedef>`, `--diff`)* | Yalnızca bu sohbete (veya seçilen sohbete) özel bekleyen değişiklikleri, paralel worktree ve yerel commitleri salt-okunur listeler | ❌ **ASLA (Zero-Mutation)** | 0 |
| **Paralel Worktree Merge** | `/merge` | Aynı repoda paralel açılan `/pro` worktree şantiyesini kontrollü 3-way birleştirme ile ana klasöre aktarır | ✅ Kontrollü 3-Way Merge | 0 |

---

## ⚡ Hızlı Kurulum ve Kullanım

### 1. Sistemin Bilgisayarınıza Kurulması
Bu repoyu klonladıktan veya indirdikten sonra PowerShell'de tek satır çalıştırmanız yeterlidir:

```powershell
.\install.ps1
```
Bu komut, `core/` altındaki tüm yetenekleri, şablonları ve güvenlik kancalarını `~/.gemini/config/` dizinine otomatik olarak yerleştirir.

### 2. Yeni Bir Projede Devreye Alma
Bilgisayarınızdaki herhangi bir klasörde Antigravity'yi açın ve sohbete şunu yazın:

```text
/pro
```
veya
```text
Vigiles modunda çalışmaya başla.
```

Baş Mimar anında `DURUM.md` ve `KURALLAR.md` sözleşmelerini açacak ve 19 elemanlı fabrika görevinizi kurşungeçirmez olarak üretecektir!

---

## 🧪 Konsolide Test Karnesi

| Test Paketi | Test Edilen Alan | Sonuç |
| :--- | :--- | :---: |
| `tests/Test-CommandWatchdog.ps1` | Evrensel Komut Bekçisi (`command-watchdog`), Akıllı Nabız Ölçer & OS Süreç Ağacı Giyotini Doğrulaması | ✅ GEÇTİ |
| `tests/Test-ChatDiffViewer.ps1` | Sohbet Odaklı Salt-Okunur Değişiklik Görüntüleyici (`/chatdiff`), Worktree, Zero-Mutation & Zero-Leak Maskeleme | ✅ GEÇTİ |
| `tests/Test-GitPushManager.ps1` | İki Aşamalı Seçici Git Pipeline'ı (`/pushprep` -> `/pushremove` / `/pushadd` -> `/push`) | ✅ GEÇTİ |
| `tests/Test-SessionPushIsolation.ps1` | Çoklu Sohbet Dosya Zimmeti, Katı Kilit & Mutex Kaos İzolasyonu | ✅ GEÇTİ |
| `tests/Test-VigilesLightIntegrity.ps1` | Vigiles Light (`/lite`) Cerrahi Müdahale Protokol Bütünlüğü | ✅ GEÇTİ |
| `tests/Test-VigilesIsolation.ps1` | Koşullu Vigiles İzolasyonu & Telemetri / Kota Dürtücüsü İmha Doğrulaması | ✅ GEÇTİ |
| `tests/Test-VigilesConsiliumIntegrity.ps1` | ThinkQuick / Think / Planner / Summary (`/thinkquick`, `/think`, `/t`, `/planner`, `/summary`) & Salt-Okunur Kanca Bütünlüğü | ✅ GEÇTİ |
| `tests/Test-ConsiliumScenarioSimulation.ps1` | `/think` (Plansız Analiz) & `/planner` (Uygulama Planı) Senaryo Simülasyonu | ✅ GEÇTİ |
| `tests/Test-AntiSlopDesignSystem.ps1` | Anti-Slop UI Tasarım Disiplini, `DESIGN.md` & `design-critic` Doğrulaması | ✅ GEÇTİ |
| `tests/Test-MultiSessionWorktree.ps1` | Hibrit Adaptif Çoklu Oturum İzolasyonu, Worktree Yol Kalkanı & Kontrollü 3-Way `/merge` Doğrulaması | ✅ GEÇTİ |
| `tests/Test-ContextSelectArchitecture.ps1` | Context Engineering `Select` Mimarisi, `KURALLAR.md` (< 10 KB) & `AGENTS.md` (< 3 KB) Doğrulaması | ✅ GEÇTİ |
| `tests/Test-VisualReportSystem.ps1` | Koşullu `/rapor` Görsel Değişiklik Raporu & 3 Katmanlı GitHub Push Kilidi Doğrulaması | ✅ GEÇTİ |
| `tests/Test-GitignoreAdvisor.ps1` | Akıllı `/gitignore` Teknoloji Tespiti, Budamalı Tarama & `-Untrack` Doğrulaması | ✅ GEÇTİ |
| `tests/Test-ContextTokenMeter.ps1` | Antigravity `PostInvocation` Bağlam Token Sayacı (`context-token-meter`) Doğrulaması | ✅ GEÇTİ |
| `tests/Chaos-ParallelProSessions.ps1` | Eşzamanlı Çift `/pro` Yarış Durumu, Ortak Dosya & `KURALLAR.md` Kural Çakışması Dayanıklılığı | ✅ PÜSKÜRTÜLDÜ |
| **KONSOLİDE RAPOR** | **Tüm Sistem Bileşenleri (15/15 Paket, 0 Kusur)** | **✅ %100 BAŞARILI** |

---

## 📄 Lisans
Bu proje MIT lisansı ile lisanslanmıştır. Dilediğiniz gibi geliştirebilir, ekiplerinizle paylaşabilir veya ticari projelerinizde kullanabilirsiniz.
