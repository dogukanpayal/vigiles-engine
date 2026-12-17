---
name: push
description: >-
  Stages all changed files, inspects the staged diff to write a clean English
  Conventional Commit message, commits, and pushes safely to the remote repository
  automatically when the user explicitly types /push. Triggered explicitly ONLY
  when the user types /push; NEVER self-activate for general requests.
---

# 🚀 Sade ve Güvenli Git Push Protokolü (`/push`)

Bu yetenek (skill), **yalnızca kullanıcı sohbette açıkça `/push` yazdığında** tetiklenir. Önceki karmaşık çok komutlu akışlar (`/pushprep`, `/pushadd`, `/pushremove`, sohbet dosya defteri) olmadan, çalışılan projedeki değişiklikleri tek seferde inceleyip güvenli biçimde uzak depoya gönderir.

---

## 🛡️ 1. Tetikleme Sınırı ve Evrensel Güvenlik İlkeleri

1. **Yalnızca Açık `/push` Turu:** Bu yetenek başka hiçbir görevde (`/pro`, `/lite`, normal sohbet) kendiliğinden çalıştırılamaz. `project_write_lock.ps1` kancası, Git yazma komutlarına yalnızca son kullanıcı mesajı `/push` ile başlayan o tek tur boyunca izin verir.
2. **Ayrı Adımlar Zorunluluğu:** `git add`, `git commit` ve `git push` komutları **asla tek terminal çağrısında zincirlenmez**. Her adım ayrı `run_command` çağrısıyla yürütülür ki sahnelenmiş kod farkı (`diff`) gerçekten okunabilsin ve kanca sızıntı taramasını eksiksiz yapabilsin.
3. **Tam Otomatik Akış & Tehlikede Durma:** Ortam temizse ek onay sormadan `add` → `diff inceleme` → `commit` → `push` tamamlanır. Aşağıdaki tehlikelerden biri varsa işlem **anında durdurulur** ve kullanıcı uyarılır:
   - `.gitignore` dışı `.env` / `.env.*` (`.env.example`, `.env.template`, `.env.sample` hariç) veya özel anahtar dosyaları (`*.pem`, `*.key`, `*.p12`, `*.pfx`, `id_rsa`, `id_ed25519`).
   - `.vigiles-raporlar/`, `*.vigiles-rapor.html` veya `visual_changes.json` dosyaları.
   - Sahnelenmiş kod farkında açık API anahtarı, token veya özel anahtar (`Zero-Leak`).
   - Uzak deponun yerelden önde olması (non-fast-forward / çakışma) veya `detached HEAD` durumu.
4. **Zorla Gönderme (`--force`) Kesin Yasaktır:** `--force`, `-f`, `--force-with-lease`, `--mirror` veya `+dal` refspec asla kullanılamaz.

---

## 📋 2. İcra Akışı (Adım Adım)

### Adım 1: Salt-Okunur Ön Durum Kontrolü
Tek bir salt-okunur komutla depo, dal, uzak adres ve dosya durumunu kontrol et:
```powershell
git rev-parse --is-inside-work-tree; git branch --show-current; git remote -v; git -c core.quotepath=false status -sb; git -c core.quotepath=false status --porcelain=v1 -uall
```
- **Git deposu değilse:** İşlemi durdur ve mevcut klasörün Git deposu olmadığını Türkçe bildir.
- **Dal adı boşsa (`detached HEAD`):** İşlemi durdur ve kullanıcıyı uyar.
- **Uzak depo (`remote`) yoksa:** İşlemi durdur ve önce remote eklenmesi gerektiğini bildir.
- **Çalışma dizini temizse:**
  - Yerel dal uzak dalın önündeyse (`ahead N`): Adım 2–4'ü atla ve doğrudan **Adım 5 (Push)** aşamasına geç.
  - Ne yeni değişiklik ne de gönderilmemiş commit varsa: *"Gönderilecek yeni değişiklik veya bekleyen commit bulunmuyor."* diyerek temizce bitir.

### Adım 2: Hassas Dosya Ön Denetimi
`git status --porcelain=v1 -uall` çıktısındaki tüm eklenen/değişen/izlenmeyen dosyaları kontrol et:
- `.env` / `.env.*` (`.env.example`, `.env.template`, `.env.sample` hariç), `*.pem`, `*.key`, `id_rsa`, `id_ed25519` veya `.vigiles-raporlar/` / `*.vigiles-rapor.html` / `visual_changes.json` dosyası varsa **`git add -A` çalıştırma!**
- Tespit edilen dosya yollarını kullanıcıya açıkça listele ve önce `.gitignore` (veya `/gitignore`) ile hariç tutulmasını ya da temizlenmesini iste.

### Adım 3: Tüm Değişiklikleri Sahnele ve Gerçek Farkı İncele
1. Ayrı komut olarak tüm değişiklikleri sahnele:
   ```powershell
   git add -A
   ```
2. Sahnelenmiş değişiklikleri gerçekten incele (ham devasa farkı sohbete basma):
   ```powershell
   git -c core.quotepath=false diff --cached --stat
   git -c core.quotepath=false diff --cached
   ```
   *(Diff çok büyükse dosya özetini ve temel değişiklik bloklarını odaklı incele.)*
3. Sahnelenmiş farkta yanlışlıkla eklenmiş açık şifre, API anahtarı veya özel anahtar görürsen derhal `git reset` ile sahneyi geri al ve kullanıcıyı uyar.

### Adım 4: İngilizce Conventional Commit Mesajı Hazırla ve Commit Et
İncelenen gerçek `diff` içeriğine dayanarak (varsayım yapmadan) her zaman **İngilizce standart önekli** bir commit mesajı üret:
- **Biçim:** `<type>(<optional-scope>): <imperative lowercase summary>`
- **İzinli Önekler:** `feat`, `fix`, `refactor`, `docs`, `test`, `chore`, `style`, `perf`, `ci`, `build`.
- **Kalite Kuralları:**
  - Başlık satırı kısa, net ve en fazla 72 karakter olsun (sonunda nokta olmasın).
  - Birden fazla belirgin alt değişiklik varsa ikinci `-m` ile kısa ve öz açıklama eklenebilir.
  - PowerShell 5.1 kaçış güvenliği için mesajı tek tırnak (`'...'`, içindeki tek tırnaklar `''`) veya güvenli çift tırnak ile daima `-m` parametresi üzerinden ver (editör açtırma).
  - *(Not: `.vigiles_active` açık bir oturumda mesaj gövdesinde gereksiz yere ham `.env` veya `.vigiles-raporlar` dizgisi yerine `environment files` / `visual reports` gibi açıklayıcı ifadeler tercih et.)*
- Ayrı komut olarak commit et:
  ```powershell
  git commit -m 'feat(scope): concise imperative summary'
  ```

### Adım 5: Güvenli Uzak Depo Aktarımı (`git push`)
1. Mevcut dalın uzak takip eşlemesini (`upstream`) kontrol et:
   ```powershell
   git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null
   ```
2. Eşleme varsa standart push, yeni dalda eşleme yoksa `-u` ile push çalıştır (ayrı komut):
   ```powershell
   # Upstream varsa:
   git push

   # Upstream yoksa:
   git push -u origin <branch>
   ```
3. Uzak depo öndeyse (`non-fast-forward` / `rejected`): **ASLA `--force` kullanma**, izinsiz `rebase` yapma; durumu sade Türkçeyle bildirip kullanıcının yönlendirmesini iste.

---

## 📊 3. Temiz Türkçe Teslimat Özeti (No-Noise)

İşlem tamamlandığında ham terminal çıktısı basmadan yalnızca şu kısa özeti sun:
* **Dal (`Branch`):** `<branch>` → `<remote>`
* **Commit:** `<kısa-sha>` — `<commit mesajı>`
* **Değişiklik Özeti:** `<dosya sayısı ve kısa özet>`
* **Durum:** ✅ Değişiklikler başarıyla uzak depoya gönderildi.
