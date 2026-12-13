---
name: gitignore
description: >-
  Offline .gitignore advisor and safe rule applier (/gitignore). Scans repository technology stack,
  disk artifacts, secrets, large files, and Git-tracked leaks read-only, then applies user-selected
  rules and optionally untracks cached files without deleting local files. Triggered when the user
  types /gitignore or asks to inspect, create, or update .gitignore.
---

# 🛡️ Vigiles Engine - Çevrimdışı .gitignore Danışmanı (/gitignore)

Bu yetenek (skill), kullanıcı **`/gitignore`** yazdığında veya proje için `.gitignore` önerisi, incelemesi ya da güncellemesi istediğinde tetiklenir. Tüm analiz **%100 çevrimdışı** yürütülür ve kullanıcı onayı olmadan `.gitignore` dosyasına veya Git indeksine yazım yapılmaz.

---

## 🔍 1. Zorunlu İlk Adım: Salt-Okunur Tarama (`-Action Scan`)

Her `/gitignore` çağrısında **önce mutlaka salt-okunur tarama** çalıştır:

```powershell
$advisor = if (Test-Path ".\core\scripts\gitignore_advisor.ps1") { ".\core\scripts\gitignore_advisor.ps1" } else { "$HOME\.gemini\config\scripts\gitignore_advisor.ps1" }
powershell -NoProfile -ExecutionPolicy Bypass -File $advisor -Action Scan -Json
```

*(İsteğe bağlı olarak `-LargeFileMB <sayi>` veya başka bir klasör için `-RepoPath "<yol>"` eklenebilir.)*

Tarama şunları denetler:
1. **Teknoloji Yığını:** `package.json` bağımlılıkları ve en fazla 2 alt seviye işaretçi dosyalarla (`requirements.txt`, `Cargo.toml`, `*.csproj`, `pubspec.yaml`, `go.mod`, `Dockerfile` vb.) aktif profilleri algılar.
2. **Budamalı Disk Taraması:** `node_modules`, `.venv`, `.git`, `.worktrees`, `dist`, `target` gibi ağır klasörlere ve symlink/junction noktalarına inmeden; diskteki gizli anahtarları (`.env`, `*.pem`, `*.key`), günlük/geçici dosyaları, Vigiles çalışma zamanı çıktılarını ve `>= LargeFileMB` büyük dosyaları tespit eder.
3. **Tekrar Önleme & Takip Kontrolü:** Mevcut `.gitignore` ve `.git/info/exclude` kurallarını `git check-ignore --no-index` + desen normalizasyonu ile denetler (asla kopya üretmez); `git ls-files -z` ile hali hazırda Git tarafından izlenen dosyaları yakalar.

---

## 📊 2. Kullanıcıya Sunulacak Numaralı Öneri Tablosu

Tarama çıktısında öneri varsa kullanıcıya **tespit edilen teknolojileri** kısaca özetle ve tüm önerileri aşağıdaki numaralı tabloda sun:

| # | Desen | Seviye | Durum | Neden? |
|---|-------|--------|-------|--------|
| 1 | `.env.*` | `Kesin` | `Diskte Var` | Kısa 1 cümle Türkçe gerekçe |
| 2 | `node_modules/` | `Kesin` | `⚠️ Git Takibinde` | Kısa 1 cümle Türkçe gerekçe |
| 3 | `.vscode/` | `İsteğe Bağlı` | `Teknoloji Tahmini` | Kısa 1 cümle Türkçe gerekçe |

Seviye ve Durum etiketlerini şu Türkçe karşılıklarla göster:
- **Seviye (`level`):** `critical` → **`Kesin`**, `recommended` → **`Önerilen`**, `optional` → **`İsteğe Bağlı`**
- **Durum:** `onDisk = true` → **`Diskte Var`**, `onDisk = false` → **`Teknoloji Tahmini`**, `alreadyTracked = true` ise yanına **`⚠️ Git Takibinde`** (`trackedCount` ve `trackedSample` bilgisiyle) ekle.

---

## ✍️ 3. Seçim İsteme ve Güvenli Uygulama (`-Action Apply`)

Tabloyu sunduktan sonra **doğrudan yazım yapma**; kullanıcıya hangi numaraları eklemek istediğini sor:
- Örnek yanıt biçimleri: **`1,2,4`**, **`1-5`**, **`hepsi`** veya özel bir desen (örn. `*.bak`).
- Kullanıcı seçimini onayladıktan sonra uygula (önizleme istenirse `-DryRun` ekle):

```powershell
# Belirli numaralar veya araliklar icin:
powershell -NoProfile -ExecutionPolicy Bypass -File $advisor -Action Apply -Targets "1,2,4"

# Tum oneriler icin:
powershell -NoProfile -ExecutionPolicy Bypass -File $advisor -Action Apply -All
```

*Not: `.env.*` eklendiğinde `!.env.example`, `!.env.template`, `!.env.sample` istisnaları otomatik korunur; `.gitignore` değişikliği bu sohbetin `file_ledger.json` kaydına işlenir.*

---

## ⚠️ 4. `⚠️ Git Takibinde` (`alreadyTracked`) İçin Ayrı Onay Kuralı

`.gitignore` dosyasına yeni bir kural eklemek, **daha önce Git'e eklenmiş** dosyaları otomatik olarak takipten çıkarmaz.

Eğer kullanıcının seçtiği maddelerden herhangi biri `alreadyTracked = true` (**`⚠️ Git Takibinde`**) içeriyorsa:
1. İlgili kuralı `.gitignore`'a ekledikten sonra (veya uygulamadan önce) kullanıcıya örnek takip edilen dosyaları (`trackedSample`) göstererek **ayrı ve açık bir onay** iste.
2. Kullanıcıya şu güvenceyi netçe belirt:
   > **"Bu işlem yerel dosyalarınızı diskten ASLA silmez; yalnızca Git indeksindeki takibini kaldırır (`git rm -r --cached`)."**
3. Yalnızca kullanıcı bu ayrı onayı verdikten sonra `-Untrack` anahtarını ekle:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $advisor -Action Apply -Targets "<secilenler>" -Untrack
```

> **Önemli Not (Takip Eden `-Untrack` Çağrısı):** Eğer `.gitignore` dosyası bir önceki adımda zaten güncellendiyse, takip eden `-Untrack` komutunda önceki taramadan kalan **sayısal ID'yi değil, mutlaka açık desen adını** geçin (örn. `-Targets "node_modules/" -Untrack` veya `-Targets ".env.*" -Untrack`). Çünkü `.gitignore`'a eklenen desenler artık yeni tarama listesinde yer almaz; eski numara farklı bir öneriye kayabilir veya aralık dışı kalabilir.

---

## 🔒 5. Mutlak Yasaklar

- Otomatik `git add`, `git commit` veya `git push` çalıştırma.
- Yerel dosyaları silen (`rm` / `Remove-Item` / `git rm` `--cached` olmadan) komutlar çalıştırma.
- Kullanıcı değişikliği gözden geçirip göndermek isterse **`/chatdiff`**, **`/pushprep`** veya **`/push`** komutlarını hatırlat.
