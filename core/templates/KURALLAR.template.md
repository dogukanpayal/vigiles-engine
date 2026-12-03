# ŞİRKET ANAYASASI VE KALICI MÜHENDİSLİK KURALLARI (KURALLAR.md)
*Bu dosya projenin ince ve daima yüklü çekirdek anayasasıdır (< 10 KB). Alana özel teknik detaylar ilgili klasördeki `AGENTS.md` ve `core/skills/*/SKILL.md` dosyalarından seçilerek (`Select`) okunur.*

---

## 🏛️ 1. Temel Mühendislik İlkeleri
1. **Never Code Blindly (Kör Kodlama Yasağı):** Mimari plan çizilmeden, veri yapıları ve kabul kriterleri belirlenmeden doğrudan kod yazılamaz.
2. **Single Responsibility (Tek Sorumluluk):** Her ajan yalnızca kendi uzmanlık alanında çalışır. Mimar kod yazmaz, İşçi onay vermez, Yargıç kod üretmez.
3. **Closed-Loop TDD (Kapalı Döngü Test):** Kodu yazan İşçi, birim testlerini (unit/integration) yazmak ve yeşile çevirmekle yükümlüdür. Kullanıcıdan test yapması istenemez.
4. **Temiz İletişim (No-Noise Chat):** Ana sohbet ekranına devasa terminal logları, ham diff'ler veya ajanların iç tartışmaları basılamaz. Sonuç odaklı, net ve Türkçe iletişim esastır.

---

## 🛡️ 2. Güvenlik ve Gizlilik (Sıfır Sızıntı / Zero-Leak)
1. **Hassas Veri Yasağı:** `.env` dosyaları, veritabanı parolaları, Stripe/AWS/OpenAI API anahtarları veya JWT secret'ları ASLA doğrudan kodun içine gömülemez.
2. **Çevre Değişkeni Zorunluluğu:** Tüm gizli anahtarlar `process.env` veya ortam değişkenleri üzerinden okunmalı ve `.env.example` dosyasında dokümante edilmelidir.
3. **Sızıntı Taraması:** Gizli Veri Muhafızı uyarısı alan hiçbir kod commit edilemez veya Yargıç tarafından onaylanamaz.

---

## ⚡ 3. Performans ve Paket Yönetimi (Anti-Bloat)
1. **Şişkin Kütüphane Yasağı:** Basit işlemler için devasa (15MB+) harici paketler (örn: basit tarih için Moment.js, tek bir fonksiyon için tüm Lodash) projeye dahil edilemez.
2. **Yerel Alternatifler:** Mümkün olan her yerde yerel JavaScript/TypeScript API'leri ve hafif, ağaç-sallamalı (tree-shakeable) alternatifler tercih edilmelidir.
3. **Sorgu Verimliliği:** Veritabanı ve API çağrılarında N+1 sorgu kalıpları, gereksiz re-render'lar ve kapatılmamış stream/listener sızıntıları engellenmelidir.

---

## 🧪 4. Doğrulama ve Çift Kanatlı Test Standartları
1. **Görsel Kanıt Zorunluluğu:** Özel Tester, uygulamayı canlı ayağa kaldırıp kullanıcı akışını E2E olarak çalıştırmalı ve gerçek `.png` ekran görüntüsü üretmelidir.
2. **Kaos ve Stres Zorunluluğu:** Kaos Mühendisi butonları seri spamlamalı (minimum 300ms debounce kontrolü), sınır değerleri (10.000 karakter, boş payload) denemeli ve açık bulursa raporlamalıdır.
3. **Sıfır Güven (Zero-Trust):** Bağımsız Yargıç, hem birim testlerini hem görsel ekran görüntüsünü hem de kaos stres raporunu incelemeden ONAY MÜHRÜ basamaz.

---

## 🚦 5. Karar Süzgeci Matrisi (Ne Zaman Pop-Up Sorulur?)
1. **Tek Yönlü Kapılar (Irreversible):** Veritabanı şeması değişiklikleri, kimlik doğrulama mimarisi seçimi, dış ödeme sağlayıcısı ve geri alınması maliyetli kararlarda ASLA varsayımda bulunulamaz. Anında `ask_question` pop-up'ı açılarak Şirket Sahibine sorulur.
2. **İki Yönlü Kapılar (Reversible):** Değişken isimlendirmeleri, CSS/Tailwind stilleri, dosya içi refactoring gibi geri dönülebilir kararlar otonom olarak çözülür; kullanıcı gereksiz yere rahatsız edilmez.

---

## 🧠 6. Yaşayan Kurumsal Hafıza (Özet Çekirdek Kurallar)
*Hafıza Uzmanı genel ve güvenlik ilkelerini buraya **1–2 cümle** olarak ekler; klasöre özel uygulama detaylarını ilgili `AGENTS.md` dosyasına yazar.*

* [KURAL-001]: Tüm kullanıcı form butonlarında çift tıklama ve race condition'ları önlemek için minimum 300ms debounce uygulanmalıdır.
* [KURAL-002]: Dış dünyaya açık tüm API endpoint'lerinde gelen veriler controller/handler sınırında katı şema doğrulaması ile filtrelenmelidir.
* [KURAL-003]: Güvenli parola doğrulamasında salt uzunluğu minimum 16 byte olmalı ve timing-attack saldırılarına karşı sabit zamanlı karşılaştırma (timing-safe equal) zorunludur.
* [KURAL-004]: Finansal ve tek kullanımlık işlemlerde (kupon, bakiye harcama) thread-safe kilit (lock/mutex) ile çift harcama engellenmelidir.
* [KURAL-005]: Cüzdan bakiyelerinde kesin tavan sınırı uygulanmalı; negatif harcama ve aşım girişimleri kilit altında reddedilmelidir.
* [KURAL-006]: OTP/2FA kodları kriptografik rastgele üretilmeli, doğrulandığında anında imha edilmeli ve 3 hatalı denemede brute-force koruması devreye girmelidir.
* [KURAL-007]: Sıfır Otomatik Git (Zero Auto-Git): Ajanlar kendi inisiyatifiyle `git add`/`commit`/`push` yapamaz; dağıtım yalnızca `/pushprep` -> `/push` akışıyla yürütülür (`core/skills/push/SKILL.md`).
* [KURAL-008]: On-Demand `/live` İzolasyonu: Port 9999 SSE ve `live_mission_control.html` yan paneli yalnızca açık `/live` komutunda `ensure_live_mission_control.ps1` tarafından başlatılır (`core/skills/live/SKILL.md`).
* [KURAL-009]: Hızlı Yanıt Prensibi (Zero-Tool Fast Response): Kancalarca hazırlanan `/live` gibi komutlarda gereksiz disk taraması yapılmadan anında (< 2s) yanıt verilir.
* [KURAL-010]: Canlı Telemetri Akışı: Mimari aşamalar (Mimar -> Testçi -> Kaos -> Hafıza) canlı SSE telemetrisi olarak kesintisiz yansıtılır.
* [KURAL-012]: UTF-8 BOM & Mojibake Koruması: Tüm `.ps1` betikleri `UTF-8 BOM (EF BB BF)` ile kaydedilir; arayüzde Türkçe karakter onarımı zorunludur (detay: `core/scripts/AGENTS.md`, `core/templates/AGENTS.md`).
* [KURAL-013]: Çoklu Oturum Telemetri İzolasyonu: Tüm telemetri olayları `conversationId` ile etiketlenir ve istemciler `?cid=` kanalıyla izole edilir (cross-talk yasağı).
* [KURAL-014]: Çift Vitesli Mimari: Büyük/mimari işler için 19 elemanlı `/pro`, küçük cerrahi işler için 0-subagent `/lite` kullanılır; Zero-Leak ve Zero Auto-Git ikisinde de zorunludur.
* [KURAL-015]: Sınırsız Dinamik İşçi Ağacı: Aktif alt ajanlar HUD'da üst limit olmadan dinamik alt ağaç olarak gösterilir ve iş bitince gizlenir.
* [KURAL-016]: Tefekkür ve Sıfır Kod Dokunulmazlığı: `/think` ve `/thinkdeep` modlarında dosya yazma/düzenleme `think-readonly-guard` ile kesin olarak engellenir.
* [KURAL-017]: Akıllı Rol Dağıtımı: Salt-okunur depo/dosya keşifleri `node-architect`, `KURALLAR.md`/`AGENTS.md` yazımları `node-memory`, gerçek git dağıtımı `node-pr` düğümünü yakar (`core/scripts/sentinel_guard.ps1`).
* [KURAL-018]: Yardımcı ve Standby Elemanlar İzolasyonu: 14, 17, 18, 19 numaralı yardımcı birimler HUD'da `#auxiliary-section` altında uyur ve yalnızca tetiklendiğinde canlanır.
* [KURAL-019]: Çift Bayraklı İzolasyon: `.vigiles_active` güvenlik/yerel kaydı, `.live_active` canlı yayını açar; normal sohbetlerde kancalar sıfır telemetri ile `exit 0` döner.
* [KURAL-020]: Resmi Sohbet İsimleri Aynası: Başlık ve proje bilgisi Antigravity `conversation_summaries.db` veritabanından `agy-node.cmd` ile salt-okunur okunur.
* [KURAL-021]: Tek Kaynak Mimari & Taşınabilir Kurulum: Şablonlar yalnızca `core/templates/` altında tutulur; yollar `$HOME`/`$PSScriptRoot` ile çözülür ve `install.ps1` kullanıcı kancalarını ezmeden birleştirir (`core/templates/AGENTS.md`).
* [KURAL-022]: Seçici Git PushPrep & Zero-Leak: `/pushprep`, `/pushremove`, `/pushadd` ve `/push` manifestosunda `Stage == Manifesto` ve `.env`/secret engeli zorunludur (`core/skills/pushprep/SKILL.md`).
* [KURAL-023]: Anti-Slop Tasarım Sözleşmesi: UI görevlerinde `design` skill'i ile `DESIGN.md` hazırlanır ve HUD'da `node-figma` yanar; `/pro` büyük UI işlerinde `design-critic.md` onayı olmadan Yargıç mühür basamaz (`core/skills/design/SKILL.md`).
* [KURAL-024]: Evrensel Sıkışan Komut Kalkanı: `command_watchdog.ps1` watch-mode/REPL komutlarını reddeder, eksik timeout'ları doldurur ve donan süreç ağaçlarını `taskkill /T /F` ile keser (`core/scripts/AGENTS.md`).
* [KURAL-025]: Hibrit Paralel Worktree İzolasyonu: `DURUM.md` `<artifactDirectoryPath>` içinde tutulur; eşzamanlı 2.+ `/pro` otomatik `.worktrees/pro-<id>` açar ve `/merge` ile `KURALLAR.md` akıllı numaralandırılarak birleştirilir (`core/skills/merge/SKILL.md`).
* [KURAL-026]: Çoklu Sohbet Dosya Zimmeti: `session_file_ledger.ps1` değişiklikleri `file_ledger.json` defterine işler; başka sohbete ait dosyalar `LOCKED_OTHER_CHAT` olarak `/pushadd`'de bile kilitlenir.
* [KURAL-027]: Salt-Okunur `/chatdiff` Görünümü: `chat_diff_viewer.ps1` yalnızca seçili sohbete ait bekleyen değişiklikleri, worktree ve unpushed commit'leri Zero-Mutation ve Zero-Leak maskesiyle listeler (`core/skills/chatdiff/SKILL.md`).
* [KURAL-028]: Bağlam Seçerek Yükleme (Select & Context Budget): `KURALLAR.md` ve `KURALLAR.template.md` 10 KB altında ince çekirdek olarak tutulur; klasöre özel kurallar ilgili `AGENTS.md` dosyalarında (`< 3 KB`) barındırılır ve yalnızca ilgili görevde okunur.
* [KURAL-029]: Koşullu /rapor & Push Yasağı: `/pro` ve `/lite` yalnızca UI değişikliğinde `/rapor` önerir; üretilen HTML raporlar `.vigiles-raporlar/` altında `.gitignore`'a eklenir ve `/pushadd` dâhil GitHub'a pushlanması kesin engellenir (`core/skills/rapor/SKILL.md`).
