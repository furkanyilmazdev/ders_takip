# Özel Ders Takip Uygulaması (geçici ad)

Özel ders veren hocalar için, haftalık dersleri, hatırlatmaları ve öğrenciyle iletişimi tek yerden yönetmeyi hedefleyen bir iOS uygulaması. Flutter ile geliştiriliyor, veri önce telefonda tutuluyor (local-first), sunucu ve cihazlar arası senkron sonraki aşamada eklenecek.

> **Durum:** Erken geliştirme aşaması (Hafta 3). Öğrenci ve ders kuralı ekleme, haftalık program ekranı çalışıyor; veri cihazda SQLite ile kalıcı tutuluyor. "Planlanan" ve "sonraki aşama" olarak işaretlenen her şey henüz yapılmadı.

## Problem

Özel ders veren hocalar dersleri çoğunlukla WhatsApp yazışmaları, platform panelleri ve hafızayla takip ediyor:

- Gün ve saat yazışmayla belirleniyor, saat değişince herkese tek tek yazılıyor.
- Haftalık programlar ayrıca bir platforma girilmek zorunda kalıyor.
- Ders öncesi hazırlık (materyal, ödev kontrolü) kolayca unutuluyor.
- Öğrenci sayısı arttıkça bu yük büyüyor.

Problemi kendim yaşıyorum çünkü matematik özel dersi veriyorum.

## Çözüm

- **Haftalık tekrar eden ders kuralı** *(uygulandı)*: Bir kez "her hafta Salı 19:00" tanımlanır, dersler otomatik oluşur.
- **İstisna yönetimi** *(uygulandı)*: Tek seferlik erteleme ve iptaller kuralı bozmadan işlenir; iptal edilen derse sonradan telafi saati verilebilir.
- **Müsaitlik** *(uygulandı)*: Haftalık boş saatler 30 dakikalık kutularla işaretlenir ve metin olarak kopyalanır. Ders olan saatler paylaşıma girmez.
- **Hatırlatmalar** *(planlanan)*: Ders günü, ders öncesi hazırlık ve haftalık programı sisteme girme bildirimi.
- **Hızlı iletişim** *(kısmen: Meet linki tek dokunuşla açılıyor)*: Meet bağlantısına tek dokunuşla erişim, değişiklikte öğrenciye gidecek mesajın hazır taslak olarak paylaşılması.
- **Ders notu ve hazırlık listesi** *(planlanan)*: Her ders için kısa not ve kontrol listesi.

## Teknolojiler ve nedenleri

| Teknoloji | Durum | Neden |
|---|---|---|
| Flutter (Dart) | Kullanılıyor | Tek kod tabanıyla iOS, ileride Android ve macOS. Hot reload ile hızlı geliştirme. |
| Git ve GitHub | Kullanılıyor | Sürüm takibi ve yedekleme (özel depo). |
| Repository katmanı | Kullanılıyor (SQLite; bellek içi sürüm testler için duruyor) | Ekranlar verinin nereden geldiğini bilmez. Sunucu eklenince arayüz baştan yazılmaz. |
| Riverpod (`flutter_riverpod`) | Kullanılıyor | Sayfalar arası ortak durum yönetimi. Veri widget'ların dışında tutulur, ekranlar izler. |
| Material 3 tema | Kullanılıyor | Tek tohum renkten açık/koyu tema, telefon ayarına göre otomatik geçiş. |
| `flutter_test` | Kullanılıyor | Haftalık program mantığı ve repository için birim testleri, uygulama için widget testi. |
| SQLite (Drift) | Kullanılıyor | Veri cihazda kalıcı tutulur, internet olmadan çalışır. İlişkisel yapı öğrenci, ders kuralı ve istisna ilişkileri için uygun. |
| Yerel bildirimler, iOS paylaş menüsü | Planlanan | Sunucusuz hatırlatma ve WhatsApp'a mesaj aktarma. |
| `url_launcher` | Kullanılıyor | Meet linkini kopyalamak yerine doğrudan açmak; açılamazsa link panoya kopyalanır. |
| FastAPI, PostgreSQL, Docker | Sonraki aşama | Cihazlar arası senkron. Kayıtlarda UUID, `updatedAt`, `deletedAt` alanları ve "son yazan kazanır" kuralı. |
| Planlama agent'ı | Sonraki aşama | WhatsApp Business API üzerinden taslak mesaj üretimi, hoca onayıyla. |

## Mimari kararlar

- **Local-first:** Telefondaki veritabanı asıl kaynak olacak, sunucu sonradan kopya ve köprü olacak.
- **Senkrona hazır modeller:** Her kayıtta cihazın ürettiği benzersiz `id` (UUID), `updatedAt` ve silme yerine `deletedAt` işareti.
- **Katmanlı yapı (uygulandı):**
  - `lib/models/`: veri modelleri (`Student`, `Subject`, `LessonRule`, `LessonException`, `LessonOccurrence`, `AvailabilitySlot`)
  - `lib/data/`: repository'ler, Riverpod provider'ları ve örnek veri
  - `lib/data/database/`: Drift tablo tanımları ve veritabanı (`app_database.g.dart` otomatik üretilir)
  - `lib/logic/`: arayüzden bağımsız saf iş mantığı (haftalık program üretimi)
  - `lib/screens/`: ekranlar, diyaloglar ve alt sayfalar
  - `lib/widgets/`: tekrar kullanılan bileşenler (boş ekran, öğrenci avatarı)
  - `lib/theme/`: uygulama teması
  - `lib/utils/`: yardımcılar (Türkçe tarih/saat biçimleme, Meet linki)
  - `test/`: birim ve widget testleri
- **Sözleşme tabanlı veri erişimi:** `StudentRepository` ve `LessonRuleRepository` soyut sınıfları birer sözleşmedir. Bellek içi uygulama şimdilik onu yerine getirir, SQLite ve sunucu uygulamaları aynı sözleşmeyi yerine getirecek, ekranlar değişmeyecek.
- **Kural ve tekil ders ayrımı:** Veritabanında yalnızca kural (`LessonRule`) tutulur; ekranda gösterilen tekil dersler (`LessonOccurrence`) kurallardan hesaplanır. Tek seferlik iptal ve ertelemeler (`LessonException`) ayrı tabloda durur ve bu hesaplamanın üzerine uygulanır.
- **Veritabanı:** Tek bir `AppDatabase` bağlantısı `databaseProvider` üzerinden paylaşılır. Testler bu provider'ı bellek içi veritabanıyla değiştirir. Tablo yapısı değişince `schemaVersion` artırılıp geçiş (migration) yazılmalıdır, yoksa mevcut kullanıcıların verisi bozulur. Yabancı anahtarlar açık: olmayan öğrenciye ders kuralı eklenemez.
- **Zaman:** Kayıt zamanları UTC olarak tutulur ve veritabanında ISO-8601 metin olarak saklanır (`build.yaml`), böylece farklı saat dilimlerindeki cihazlarda "hangisi daha yeni" karşılaştırması doğru çalışır.
- **Sunucu şimdilik yok:** Öğrenci ve veli bilgileri çocuklara ait kişisel veri olduğundan, ilk sürümde veri yalnızca cihazda kalır.

## Yol haritası

- [x] Geliştirme ortamı kurulumu
- [x] İlk ders listesi ekranı (sahte veriyle)
- [x] Git ve GitHub kurulumu
- [x] Klasör yapısı ve temel veri modelleri (öğrenci, ders kuralı)
- [x] Repository katmanı (öğrenci için, bellek içi)
- [x] State management (Riverpod) ve öğrenci ekleme diyaloğu
- [x] Ders kuralı repository'si, ders kuralı ekleme formu ve "Bu hafta" (Program) ekranı
- [x] Alt gezinme, özel tema ve görsel yenileme
- [x] Yumuşak silme ve "Geri al"
- [x] İlk birim ve widget testleri
- [x] Kalıcı depolama (SQLite, Drift)
- [x] Haftalık müsaitlik tablosu ve boş saatleri kopyalama
- [x] İstisna modeli (tek seferlik erteleme ve iptal)
- [x] Meet linkini doğrudan açma (`url_launcher`)
- [ ] Bildirimler ve paylaş menüsü
- [ ] TestFlight ve ilk yayın (yerel sürüm)
- [ ] Sunucu ve cihazlar arası senkron
- [ ] Planlama agent'ı
- [ ] Öğrenci tarafı (takvim aboneliği, tek bağlantı sayfası, saat seçme bağlantısı)

## Haftalık rapor

### Hafta 4

**Yapılanlar**

- Drift ile SQLite kalıcı depolama eklendi: `students` ve `lesson_rules` tabloları, UUID birincil anahtar, `updatedAt` ve `deletedAt` alanları.
- `DriftStudentRepository` ve `DriftLessonRuleRepository` mevcut sözleşmeleri yerine getiriyor. Ekranlarda hiçbir değişiklik gerekmedi; yalnızca `providers.dart` içindeki iki provider değişti.
- `databaseProvider`: uygulama boyunca tek veritabanı bağlantısı, kapanırken bağlantıyı kapatıyor.
- Zamanlar metin olarak saklanıyor, böylece UTC bilgisi okurken kaybolmuyor (test ile doğrulandı).
- Yabancı anahtar kontrolü açıldı (`PRAGMA foreign_keys = ON`).
- Örnek veri yükleyici, ilk öğrenciyi listedeki sıraya güvenmek yerine eklerken dönen kayıttan alıyor.
- Yeni testler: Drift repository'leri için bellek içi veritabanıyla 5 test (alanların korunması, sıra, yumuşak silme ve geri alma, ders kuralı, yabancı anahtar). Widget testi de bellek içi veritabanıyla çalışıyor. Toplam 13 test geçiyor.
- Simülatörde doğrulandı: veri eklendikten sonra uygulama yeniden başlatılınca kayıtlar duruyor.

**Öğrenilenler**

- Drift'te tablo sınıfı, kod üretimi (`build_runner`) ve `part` dosyası.
- Model ile veritabanı satırını ayırmak (`Student` / `StudentRow`) ve aralarında dönüştürme.
- Provider override ile testte gerçek veritabanı yerine bellek içi veritabanı kullanmak.
- `schemaVersion` ve migration'ın neden önemli olduğu.

**Açık konular**

- Örnek veri tek tek ekleniyor; yükleme yarıda kesilirse (uygulama kapanırsa) yarım veri kalabiliyor. Tek bir işlem (transaction) içine alınabilir.
- Öğrenci silindiğinde ona ait ders kuralları veritabanında kalıyor (programda gizleniyor). Senkron öncesinde kuralların da `deletedAt` ile işaretlenmesi düşünülebilir.

**Sonraki hafta**

- `LessonException` modeli ve tablosu (şema sürümü 2, ilk migration).
- Program ekranında tek seferlik erteleme ve iptal.

### Hafta 3

**Yapılanlar**

- Uygulamaya alt gezinme çubuğu eklendi: **Program** ve **Öğrenciler** sekmeleri (`HomeShell`, `NavigationBar`, `IndexedStack`).
- Özel tema: tek tohum renkten üretilen açık ve koyu tema; telefonun ayarına göre otomatik geçiş (`lib/theme/app_theme.dart`).
- Ders kuralı katmanı: `LessonRuleRepository` sözleşmesi, bellek içi uygulaması ve `LessonRulesNotifier`.
- Haftalık program üretimi: kurallardan bir haftanın derslerini üreten saf fonksiyon (`lib/logic/week_schedule.dart`). Tarih bileşenlerinden kurulduğu için yaz saati ve ay/yıl geçişlerinden etkilenmiyor.
- **Program ekranı:** hafta değiştirme okları, ders/saat/öğrenci özet kartı, “sıradaki ders” ve “şu an derste” göstergesi, 7 günlük şerit (bugün vurgulu), gün gün ders kartları. Geçmiş dersler soluk, devam eden ders çerçeveli.
- **Ders ekleme formu:** öğrenci, gün, saat (24 saat), süre seçimi ve canlı önizleme (“Her Salı 19:00 – 20:00”).
- **Öğrenciler ekranı:** öğrenciye özel renkli baş harf avatarı, haftalık ders sayısı, Meet linki durumu, öğrenci detay sayfası, kaydırarak silme ve “Geri al”.
- Öğrenci diyaloğuna Meet linki alanı ve doğrulama eklendi; Meet linki tek dokunuşla panoya kopyalanıyor.
- Yumuşak silme uygulamada: silme `deletedAt` ile işaretliyor, “Geri al” işareti kaldırıyor (`copyWith`).
- Boş ekranlar için açıklayıcı görünüm ve sunum/deneme için “Örnek verilerle doldur” düğmesi (uydurma isimler).
- İlk otomatik testler: haftalık program üretimi, sıradaki ders ve repository için birim testleri, uygulama için widget testi.

**Öğrenilenler**

- `ConsumerStatefulWidget`: hem yerel durum (gösterilen hafta) hem Riverpod.
- `showModalBottomSheet` ve record ile formdan birden çok değer döndürme.
- `Dismissible` ile kaydırarak silme; ekranın beklemeden güncellenmesi için Notifier'da önce durumu güncelleme (iyimser güncelleme).
- `CustomScrollView` ve `SliverAppBar.large` ile iOS tarzı büyük başlık.
- `flutter test` ile ekransız mantık testi.

**Açık konular**

- Veri hâlâ yalnızca bellekte; uygulama yeniden başlayınca silinir.
- Meet linki şimdilik kopyalanıyor; doğrudan açmak için `url_launcher` paketi eklenebilir.
- İstisnalar (tek seferlik erteleme/iptal) henüz yok.

**Sonraki hafta**

- SQLite (Drift) ile kalıcı depolama.
- `LessonException` modeli ve “Bu hafta” ekranında erteleme/iptal.

### Hafta 2

**Yapılanlar**

- Kod `models/`, `data/` ve `screens/` olarak üç katmana ayrıldı. Eski oyuncak `Ders` sınıfı ve ona bağlı ekranlar silindi.
- Gerçek veri modelleri yazıldı: `Student`, `Subject` ve `LessonRule` (haftanın günü, dakika olarak başlangıç saati, süre). Hepsinde UUID, `updatedAt` (UTC) ve `deletedAt` alanları var.
- Repository sözleşmesi (`StudentRepository` soyut sınıfı) ve bellek içi uygulaması yazıldı.
- Riverpod eklendi: repository için `Provider`, öğrenci listesi için `AsyncNotifier`, ekran için `ConsumerWidget`. Veri gelme, bekleme ve hata durumları ayrı ayrı çiziliyor.
- Öğrenci ekleme diyaloğu yapıldı: metin kutusu, boş isim kontrolü, "Vazgeç" ve "Ekle" davranışları, Enter ile gönderme.
- Her adımdan sonra `flutter analyze` ile kontrol edip küçük, anlamlı commit'lerle GitHub'a gönderme düzeni oturdu.

**Öğrenilenler**

- Constructor, zorunlu isimli parametreler (`required`), `null` olabilen alanlar (`String?`) ve `final` ile `const` farkı.
- UUID ve UTC zamanın senkronda neden gerektiği; silmek yerine `deletedAt` ile işaretlemenin nedeni.
- `abstract class`, `implements` ve `@override`: sözleşme tabanlı tasarım.
- `Future`, `async` ve `await`: sonradan gelecek verilerle çalışma.
- Riverpod: `ref.watch` ile `ref.read` farkı (`build` içinde izle, butonda bir kez oku), `AsyncValue.when`.
- `StatefulWidget` neden gerekir: `TextEditingController` gibi nesnelerin widget yenilense bile yaşaması için. `dispose()` ile temizlik.
- `showDialog` ile diyaloğun değer döndürmesi (`Navigator.pop(context, değer)`) ve `null` kontrolü.
- Git geçmişine bakma (`git log`, `git status`, `git show`).

**Karşılaşılan sorunlar ve çözümleri**

- Yeni `main` fonksiyonu eskisinin içine yazılınca ve eski ekran silinince çok sayıda hata çıktı: Kullanılmayan eski kodu silip `main.dart`'ı temiz bir halde baştan yazarak çözüldü.
- `Student` sınıfı tanınmadı: Dart'ta bir dosyayı import etmek, o dosyanın kendi import ettiklerini getirmez, gerekli import'u açıkça yazmak gerekiyor.
- Commit mesajındaki `!` terminalin kapanmamış tırnak beklemesine yol açtı: Komut iptal edilip özel karakter içermeyen mesajla tekrarlandı.
- Simülatörde telefon klavyesi görünmüyor: Simülatör Mac klavyesini telefon klavyesi sayıyor, ekran klavyesi Device Hub araç çubuğundan ayrıca açılmalı. Gerçek cihazda test edilecek.

**Açık konular**

- Veri şimdilik yalnızca bellekte, uygulama yeniden başlatılınca sıfırlanıyor.
- Öğrenci ekleme diyaloğunda henüz Meet linki alanı yok (modelde alan hazır).

**Sonraki hafta**

- SQLite ile kalıcı depolama (bellek içi repository'nin yerine geçecek).
- Ders kuralı repository'si ve ekleme formu, "Bu hafta" ekranı.

### Hafta 1

**Yapılanlar**

- Mac üzerinde Flutter, Xcode, CocoaPods ve VS Code kurulumu tamamlandı.
- Uygulama iOS simülatöründe çalıştırıldı ve hot reload test edildi.
- `ders_takip` projesi oluşturuldu (`flutter create --org ...`).
- Demo sayaç uygulaması, sabit veriyle çalışan bir ders listesine dönüştürüldü: `Ders` sınıfı, `ListView.builder` ve `setState` ile listeye eleman ekleme.
- Git ile yerel depo oluşturuldu, GitHub'da özel depoya bağlandı ve ilk kayıt gönderildi.
- Projenin mimarisi (local-first, repository, sunucunun sonradan eklenmesi) planlandı.

**Öğrenilenler**

- Flutter'da ekran bir widget ağacıdır; `StatelessWidget` ve `StatefulWidget` farkı.
- `build` fonksiyonu ve `setState`: veri değişse bile ekran, Flutter'a haber verilmeden yenilenmez.
- `child` ve `children` parametreleri, `final` ile `const` farkı.
- Sınıf, constructor ve nesne kavramları.
- Git (yerel depo, commit) ile GitHub (uzak depo, push) arasındaki fark.

**Karşılaşılan sorunlar ve çözümleri**

- `flutter` komutu bulunamadı: Klasör ana dizinde değil masaüstündeydi, PATH ayarı yanlış yolu gösteriyordu. Klasör taşınarak çözüldü.
- Xcode 27'de Simulator uygulaması yok: Yerine geçen Device Hub üzerinden simülatör başlatıldı.
- VS Code'dan kaydedince hot reload çalışmadı: Klasör "Restricted Mode"daydı. Şimdilik uygulama terminalden çalıştırılıyor.
- Xcode lisansı kabul edilmediği için `flutter doctor` hata verdi: `sudo xcodebuild -license` ile çözüldü.

## Çalıştırma

Flutter ve Xcode kurulu olmalı. Proje klasöründe:

```
flutter pub get
flutter run
```

Veritabanı tabloları değişirse üretilen kodu yenilemek için:

```
dart run build_runner build
```

Testleri ve statik analizi çalıştırmak için:

```
flutter test
flutter analyze
```

Boş uygulamada "Örnek verilerle doldur" düğmesi, deneme için uydurma öğrenci ve derslerle ekranları doldurur.

## Gizlilik

Öğrenci ve veli bilgileri çocuklara ait kişisel veri olduğundan gereksiz veri toplanmayacak. İlk sürümde veri yalnızca cihazda kalacak, sunucu aşamasında KVKK uyumu ayrıca ele alınacak. Bu depoya gerçek öğrenci verisi eklenmemelidir.
