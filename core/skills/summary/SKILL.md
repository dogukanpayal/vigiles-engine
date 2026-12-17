---
name: summary
description: >-
  Summarizes the previous assistant output (or a user-specified scope in the
  conversation) in flexible-short, plain Turkish (max 20-25 lines) with zero
  extra tool calls and strict read-only protection. Triggered explicitly ONLY
  when the user types /summary.
---

# Özetleme Modu (`/summary`)

Bu mod, `/think` başta olmak üzere sohbette üretilmiş uzun bir çıktıyı **ekstra araştırma yapmadan, dosya değiştirmeden ve göz yormadan** tek bakışta okunabilir özete damıtmak için vardır.

---

## 5 Temel Kural

1. **Sıfır Araç Çağrısı & Sıkı Salt-Okunur Kanca (`think-readonly-guard`)**
   - `summary/SKILL.md` dosyasını okuduktan sonra **hiçbir araç çağırma** (`read_file`, `write_file`, `edit_file`, `run_command`, `search_web`, `invoke_subagent`, `define_subagent`, `run_workflow`, `swarm`, `ask_question` vb. kullanılmaz).
   - Yazma araçları (`implementation_plan.md` dâhil), terminal komutları ve tüm alt ajanlar `think-readonly-guard` kancası ile teknik olarak da engellenmiştir.
   - Yalnızca sohbette halihazırda bulunan içeriği kullan; dosya sisteminden veya internetten dış bilgi ekleme, varsayım uydurma.

2. **Varsayılan Kapsam & Ek Yönlendirme Uyumu**
   - Kullanıcı yalnızca `/summary` yazdıysa **yalnızca bir önceki son asistan yanıtını** özetler.
   - Kullanıcı komutun yanına özel bir odak veya kapsam yazarsa (ör. `/summary sadece riskler`, `/summary tüm sohbet`, `/summary son 2 mesaj`) bu yönlendirmeye tam uyar.
   - Sohbetin en başında veya özetlenecek önceki bir asistan yanıtı yokken çağrılırsa tek kısa cümleyle özetlenecek önceki bir yanıt olmadığını bildirir.

3. **Esnek Kısa Biçim (En Fazla 20–25 Satır)**
   - Zorunlu kutu şablonuna, sabit başlık kalıbına veya katı madde sayacına sıkışma; içeriğin doğasına göre kısa paragraf, madde işaretleri veya küçük bir kıyaslama ile doğal ak.
   - Toplam yanıt **en fazla 20–25 satırı** geçmesin. Önceki yanıt zaten kısaysa yapay olarak uzatma, daha öz biçimde damıt.

4. **Sade Günlük Türkçe (Sıfır Jargon)**
   - Ağır İngilizce teknik kısaltmalar ve akademik üslup yerine günlük Türkçe kullan (`Trade-Off` → *Artı / Eksi*, `Edge-Case` → *Uç Durum / Risk*, `Refactor` → *Düzenleme*).
   - Geçmek zorunda olan teknik bir terim varsa yanında parantez içinde **3–5 kelimelik basit açıklama** ver; gerçek dosya, komut ve fonksiyon adlarını olduğu gibi koru.

5. **Oturum Akışı & `/compact` Farkı**
   - `/compact` gibi sohbet geçmişini sıkıştırıp silmez; yalnızca kullanıcının önceki çıktıyı hızlıca okuyabilmesi için özet üretir.
   - Yalnızca `/summary` komutunun gönderildiği aktif tek tur boyunca sıkı salt-okunur ve sıfır-araç kilit uygular; sonraki mesajlarda kilidi açık bırakmaz (`/think`, `/thinkquick` ve `/planner` gibi tek turluk koruma).
