# Müsaitlik slotları — tasarım (Aşama A)

Tarih: 2026-12-20

## Amaç ve neden

Öğretmen, haftanın hangi saatlerinde ders verebileceğini 30 dakikalık slotlar
halinde işaretler. Öğrenci bu boş saatleri görüp dersini ona göre seçer.

Proje iki aşamalı:

- **Aşama A (bu belge):** Uygulama yalnızca öğretmenin telefonunda çalışır.
  Öğretmen müsait slotları işaretler, boş saatleri metin olarak kopyalayıp
  öğrenciye (ör. WhatsApp'tan) gönderir. Öğrenci mesajla cevap verir, öğretmen
  dersi mevcut "Ders ekle" akışıyla ekler.
- **Aşama B (zorunlu, sonra):** Öğrenci de uygulamayı kullanır. Sunucu, giriş
  ve senkronizasyon gerekir. Ayrı bir tasarım belgesiyle ele alınacak. A'daki
  veri yapısı B'ye taşınabilecek şekilde kurulur.

## Hedefler

- Haftalık, tekrar eden müsaitlik (öğretmenin düzeni genelde sabit).
- Tüm haftayı tek ekranda gösteren tablo: 7 sütun (Pzt–Paz) × 30 dakikalık
  satırlar.
- Dokununca müsait/kapalı değişir; parmakla sürükleyerek birden çok kutu
  boyanabilir.
- Ders olan saatler otomatik dolu görünür.
- "Paylaş" ile boş saatler aralık olarak panoya kopyalanır.

## Hedef olmayanlar (A için)

- Tarihe bağlı istisnalar ("bu Salı yokum"). İleride eklenebilir.
- Öğrencinin uygulamadan seçim yapması, rezervasyon, bildirim (Aşama B).
- Sunucu, hesap, senkronizasyon (Aşama B).

## Başarısızlık sayılacaklar

- Veritabanı geçişinde mevcut öğrenci ve ders verisinin kaybolması.
- Bir akşamı işaretlemenin zahmetli olması (tek tek 6 dokunuş gibi).
- Paylaşılan metinde aslında ders olan bir saatin boş görünmesi.

## Kısıtlar

- Flutter + Riverpod + Drift (SQLite), mevcut yapı korunur.
- Yeni paket eklenmez (paylaşım panoya kopyalama ile, `share_plus` yok).
- Dersler 45/60/90/120 dk sürebilir ve başlangıç saati serbesttir
  (ör. 19:15); slotlarla hizalı olmak zorunda değildir.
- Modeller B için `id` (uuid), `updatedAt` (UTC), `deletedAt` (yumuşak silme)
  desenini izler.

## Yaklaşımlar

1. **Her müsait slot ayrı satır** — `(gün, başlangıç dakikası)`. Dokunuş bir
   satırı açar ya da yumuşak siler. En basit kod; B'de iki cihaz farklı
   kutuları değiştirince birbirini ezmez. En fazla 7 × 30 = 210 satır.
   **Seçilen.**
2. Saat aralıkları olarak saklamak — daha az satır, ama aralık bölme/birleştirme
   mantığı hataya açık, B'de çakışma çözümü zor.
3. Gün başına tek satır, slotlar bit olarak — çok kompakt, okunması/hata
   ayıklaması zor, B'de aynı güne yapılan değişiklikler birbirini ezer.

Öğretmen 1'i seçti, nedeni: basitlik ve B'deki senkronizasyona uygunluk.

## Öğretmenin kararları

- Haftalık tekrar eden müsaitlik (tarihe bağlı değil).
- Önce A, sonra B; B mutlaka yapılacak.
- Ekran düzeni: haftalık tablo (gün gün liste değil).
- Ders olan saatler yeşil görünür.
- Saklama: yaklaşım 1.

## Tasarım

### Veri

Yeni model `lib/models/availability_slot.dart`:

```
AvailabilitySlot { id, weekday (1–7), startMinutes (0, 30, ..., 1410),
                   updatedAt, deletedAt }
```

Yeni Drift tablosu `AvailabilitySlots`, `(weekday, startMinutes)` üzerinde
tekil kısıt. Bir kutu kapatılıp yeniden açılınca **aynı satır** geri getirilir
(`deletedAt` temizlenir); yeni satır açılmaz. Böylece B'de bir kutunun tek bir
kimliği olur.

`schemaVersion` 1 → 2; `onUpgrade` içinde yalnızca yeni tablo oluşturulur,
mevcut tablolara dokunulmaz.

Depo: `AvailabilityRepository` (arayüz), `DriftAvailabilityRepository` ve
testler için `InMemoryAvailabilityRepository` — mevcut öğrenci/ders deposu
deseniyle aynı. Metotlar: `getAll()` ve birden çok kutuyu tek işlemde
açıp kapatan `setOpen(List<(int weekday, int startMinutes)>, bool open)`.

Provider: `availabilityProvider` (`AsyncNotifier`), mevcut
`lessonRulesProvider` gibi.

### Mantık (`lib/logic/availability.dart`, saf fonksiyonlar)

- `isSlotBusy(rules, weekday, slotStart)`: Silinmemiş bir ders slotla az da
  olsa çakışıyorsa dolu. Uç uca değme çakışma değildir (mevcut
  `findConflicts` kuralıyla aynı). Örnek: 18:00–18:45 dersi 18:00 ve 18:30
  slotlarını doldurur; 19:00 slotunu doldurmaz.
- `freeRanges(slots, rules)`: Her gün için müsait **ve** dolu olmayan
  ardışık slotları birleştirip aralık listesi döner.
- `formatShareText(ranges)`: Örnek çıktı:

  ```
  Müsait olduğum saatler:
  Salı: 16:00–18:00, 19:00–20:30
  Perşembe: 17:00–19:00
  ```

  Günler Pazartesi'den Pazar'a; boş günler yazılmaz. Gün adları
  `turkish_format.dart` içindeki `weekdayLong`'dan, saatler `formatMinutes`
  ile.

Bir kutu hem müsait işaretli hem dersle doluysa müsaitlik kaydı silinmez,
yalnızca dolu gösterilir ve paylaşıma girmez. Ders silinirse kutu kendiliğinden
yeniden müsait görünür.

### Ekran (`lib/screens/availability_screen.dart`)

- Alt menüde üçüncü sekme: "Müsaitlik" (`HomeShell`'deki `IndexedStack`'e ve
  `NavigationBar`'a eklenir).
- Tablo: başlık satırında `weekdayShort`, solda saat etiketleri; 08:00–22:30
  arası 30 satır (son slot 22:30–23:00), dikey kaydırılır.
- Renkler: **ders var = yeşil** (öğretmenin isteği; örn. `0xFF43A047`),
  müsait = açık tema mavisi (`seed` `0xFF3D5AFE` tonu), kapalı = boş/gri.
  Üç durum birbirinden net ayrılmalı.
- Dokunma: kutu müsait ↔ kapalı değişir. Dolu kutuya dokununca o saatteki
  dersi (öğrenci adı ve saati) kısa bir SnackBar ile gösterir, durumu
  değiştirmez.
- Sürükleme: ilk dokunulan kutunun yeni durumu (açılıyor ya da kapanıyor)
  sürükleme boyunca geçen tüm kutulara uygulanır; dolu kutular atlanır.
  Ekran anında güncellenir, veritabanına parmak kalkınca tek işlemde yazılır.
- Sürüklemenin dikey kaydırmayla karışmaması için: tablo içinde başlayan
  dikey sürükleme boyama sayılır; kaydırma saat etiketleri sütunundan
  yapılır.
- Paylaş: bu sekmede FAB "Boş saatleri paylaş". Metni panoya kopyalar ve
  "Boş saatler panoya kopyalandı" SnackBar'ı gösterir (`copyMeetLink` ile aynı
  desen). Hiç boş saat yoksa "Paylaşılacak boş saat yok" der.

### Testler

- `availability` mantığı: dolu tespiti (45 dk, serbest başlangıç, uç uca
  değme), aralık birleştirme, metin biçimi, boş durum.
- Drift deposu: aç / kapat / yeniden aç aynı satırı kullanır; şema 1'den 2'ye
  geçişte eski veri korunur.
- Widget: kutuya dokununca renk değişir; dolu kutuya dokunmak durumu
  değiştirmez.

## Benim kararlarım (öğretmenin kontrol etmesi için)

- Saat aralığı 08:00–23:00, sabit (ayar ekranı yok).
- Ders yeşil olunca müsait kutular açık mavi oldu.
- Bir derse az da olsa denk gelen slot dolu sayılır.
- Kaydırma saat sütunundan, boyama tablodan.
- Paylaşım panoya kopyalama ile; sistem paylaşım menüsü yok.
- 30 dakikalık tek başına kalan boş aralıklar da paylaşıma dahil edilir
  (en kısa ders 45 dk olsa bile; öğretmen metni göndermeden düzenleyebilir).

## Uygulayıcıya kalanlar

- Widget'ların iç yapısı, dosya içi düzen, test dosyası isimleri.
- Tam renk tonları (temadaki mevcut renklerden).

## Aşama B için notlar

- Slot `id` her (gün, başlangıç) için rastgele uuid üretiliyor; iki cihaz
  senkron olmadan aynı slotu oluşturursa benzersiz anahtarda çakışır. Aşama B
  deterministik bir id kullanmalı (ör. uuid v5 ya da "gün-başlangıç") veya
  doğal anahtar (gün, başlangıç) üzerinden birleştirmeli.
- `getAll()` yalnızca silinmemiş satırları döndürür; senkron için silinmiş
  (soft-deleted) satırları da içeren ayrı bir sorgu gerekir.
