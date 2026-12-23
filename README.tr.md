<p align="center"><b>Türkçe</b> · <a href="README.md">English</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a> · <a href="README.fr.md">Français</a> · <a href="README.pt-BR.md">Português (Brasil)</a></p>

<p align="center">
  <a href="https://github.com/Farukzbek/Mate-Notch/releases/latest"><img src="https://img.shields.io/github/v/release/Farukzbek/Mate-Notch?style=flat-square&color=8b7cff" alt="Latest release"></a>
  <a href="https://github.com/Farukzbek/Mate-Notch/releases"><img src="https://img.shields.io/github/downloads/Farukzbek/Mate-Notch/total?style=flat-square&color=5ab0ff" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?style=flat-square&logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/notarized-by%20Apple-5be0a0?style=flat-square" alt="Notarized by Apple">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Farukzbek/Mate-Notch?style=flat-square" alt="MIT license"></a>
  <a href="https://github.com/Farukzbek/Mate-Notch/stargazers"><img src="https://img.shields.io/github/stars/Farukzbek/Mate-Notch?style=flat-square&color=f5b301" alt="Stars"></a>
</p>

<p align="center">
  <img src="docs/icon.png" width="110" alt="Mate Notch icon">
</p>

<h1 align="center">Mate Notch</h1>

<p align="center">
  MacBook notch'unu müzik, takvim, pano ve kısayollarla dolu bir kontrol yüzeyine çeviren hafif macOS uygulaması.<br>
  <i>Turns the MacBook notch into a lightweight control surface: music with synced lyrics, calendar, clipboard history, shelf, timer and more.</i>
</p>

<p align="center">
  <a href="https://github.com/Farukzbek/Mate-Notch/releases/latest/download/Mate-Notch.dmg"><b>⬇️ macOS için indir (Mate-Notch.dmg)</b></a><br>
  <sub>macOS 14 veya üstü · Apple Silicon ve Intel · <a href="#kurulum">kurulum adımları</a></sub>
</p>

<p align="center">
  <img src="docs/screenshot-open.png" width="720" alt="Mate Notch: açık notch, Ana Sayfa">
</p>

## Özellikler

- **Notch'a uyumlu:** Fiziksel notch'un ölçüsünü okur, üzerine gelince yaylı bir animasyonla açılır. Notch'u olmayan Mac'lerde sanal bir hap gösterir.
- **Müzik (Apple Music + Spotify):** Albüm kapağı, ilerleme çubuğu, oynat/duraklat/ileri/geri. Kapak rengi arka plana yansır.
- **Senkron şarkı sözleri (Mate Lyrics altyapısı):** Müzik kartında 3 satır (önceki sönük, anlık parlak, sonraki sönük), kapalı notch'un altında 1 veya 2 satır. Sözü olmayan şarkıda alan hiç açılmaz. [lrclib.net](https://lrclib.net) kullanır. Sözlerin yanındaki ince çizgi sözlerin neresinde olduğunu gösterir; kaydırırken çalan satırı da işaretler.
- **Canlı etkinlikler (kapalıyken):** müzik göstergesi, zamanlayıcı, şarj, ekran kaydı. Gösterge simgesi seçilebilir (equalizer, ses dalgası, AirPods, HomePod, Apple logosu…).
- **Raf:** Dosyayı notch'a sürükle, sonra istediğin yere geri sürükle. Sağ tık: Aç, Hızlı Bakış, panoya kopyala, yolu kopyala, Finder'da göster, AirDrop ile gönder.
- **Pano geçmişi:** Kopyalayınca "Kopyalandı" bandı; arama, sabitleme (yeniden başlatınca da durur), tek tek veya toplu silme, ayarlanabilir boyut ve otomatik silme. Şifre yöneticisi kopyaları kaydedilmez.
- **Renk seçici:** Ekrandan bir rengi seç, hex kodu panoya kopyalansın.
- **Ekran görüntüsü düğmesi:** Seçilen alan, tam ekran, video kaydı veya sistem çekim aracı.
- **Yapay zeka:** Panodaki veya yazdığın metni özetle, düzelt, yeniden yaz, çevir, açıkla; takvimden günlük özet; serbest soru. Varsayılan olarak **cihaz içi Apple modeliyle** çalışır (anahtar gerekmez, veri Mac'inden çıkmaz; Apple Intelligence gerekir). İstersen Ayarlar'dan **Claude, ChatGPT veya Gemini** hesabını (kendi API anahtarınla) bağlarsın; anahtar Anahtarlık'ta saklanır.
- **AirDrop:** Raf sekmesinde dosyayı AirDrop alanına sürükle, alıcı seçici açılsın.
- **Önbellek temizleyici:** Gereksiz önbellek ve günlük dosyalarını neye ait olduklarını yazarak listeler; sen onaylamadan hiçbir şey silmez.
- **Otomatik güncelleme:** GitHub Releases'te yeni sürüm çıkınca denetler, doğrular (SHA-256 + imza) ve kendini günceller (ayarlardan kapatılabilir).
- **Günlük kullanım:** Apple **Kısayollar** düğmesi, toplantı bağlantısı varsa **Katıl** düğmesi ve 5 dk önce uyarı (Zoom, Meet, Teams…), **Pomodoro** (25/5, her 4. molada 15), ses çıkışı seçici, rafın belirli günde bir otomatik temizlenmesi.
- **Odak ve hava durumu:** Odak açıkken ay simgesi; Ana Sayfa'da seçtiğin şehrin hava durumu (°C/°F), konum erişimi olmadan.
- **Piller ve uyarılar:** Mac, kulaklık, fare ve klavye pilleri; iki aşamalı düşük pil uyarısı; kulaklık bağlanınca bant.
- **İzin sihirbazı ve özellik turu:** İlk açılışta dil seçimi, izinler ve her özelliği tek tek açıp deneme/atlama; sonradan menüden açılır. Güncellemeden sonra **Yenilikler** penceresi.
- **Maskot (isteğe bağlı):** Kapalı notch'un sağ kanadında küçük bir arkadaş; kopyaladığında uzanıp alır, el sallar, müzikle ritim tutar, pil azalınca yorulur, kulaklık takar, ses/parlaklık uç noktalarına, toplantı, indirme ve Odak olaylarına tepki verir, boşta uyur. Her davranış ayrı kapatılabilir (Ayarlar › Maskot).

<p align="center"><img src="docs/buddy.gif" width="440" alt="Maskot kopyalanan metni alıyor"></p>

- **Diller:** Türkçe, İngilizce, Almanca, İspanyolca, Fransızca ve Brezilya Portekizcesi (Ayarlar › Davranış ve sekmeler › Dil ya da kenar çubuğunun altındaki 🌐 düğmesi).
- **Ses ve parlaklık göstergesi:** macOS'un ortadaki karesi yerine notch'ta şık bir gösterge (Erişilebilirlik izniyle sistem göstergesi gizlenir); stil, süre ve tuş adımı ayarlanır. Ses tuşları adımın katlarına oturur ve sıfırda sesi tamamen kapatır. Kulaklık takılıyken göstergede kulaklık simgesi çıkar; Apple dışı kulaklıkların simgesini kendin seçebilirsin. Otomatik parlaklık değişimleri, ayarını açmadıkça gösterilmez. İstersen Mac'in kendi trackpad'inde iki parmakla sağ kenardan sesi, sol kenardan parlaklığı %1'lik adımlarla ayarlarsın.
- **Ayarları yedekle:** Ayarlar › Genel'den dışa/içe aktar.
- **Zamanlayıcı, sistem durumu (CPU / bellek / disk), uyanık tut, takvimde sıradaki etkinlik.**
- **Görünüm:** Siyah, düz renk, albüm rengi veya **Liquid Glass** (yoğunluk ve cam tipi ayarlı); açık/kapalı boyut, açılma alanı ve gecikmeleri ayarlanabilir.
- **Notlar sekmesi:** Notch'ta tek satırlık not defteri. Notu tıklayınca panoya kopyalanır; notu (ya da hepsini) Notlar uygulamasına aktarabilirsin.
- **Ses mikseri:** Ses çalan her uygulamanın seviyesini dikey kanallarla ayrı ayarla; simgeye tıklayınca o uygulamayı sustur. Seviyeler hatırlanır.
- **Kamera aynası:** Kameranı ayna gibi kullan, fotoğraf çek (Masaüstü, pano ve rafa kaydedilir) ve seviyesi, kalınlığı ve rengi (beyaz, sarı, mavi) ayarlanabilen ışığı aç; ister ekranın tüm çerçevesi ister notch'un kendisi ışık olsun; ışık açıkken ekran parlaklığı sona çıkar, kapanınca eski hâline döner. Kamera yalnızca sekme açıkken çalışır.
- **Kestirmeler sekmesi:** Apple Kestirmeler'i kendi simge ve renklerinle sabitle, tek tıkla çalıştır.
- **Işıklar sekmesi (Nowlight):** Evinde [Nowlight](https://github.com/Farukzbek/Nowlight) köprüsü varsa ışıklarını notch'tan aç/kapat; düğmeleri noktalı ızgarada istediğin yere taşı ve boyutlandır. Varsayılan olarak kapalıdır. İstersen düğmelerin yanında kendi 3D oda modelin de durur (lambaya tıklayınca açılıp kapanır); model Mac'indeki bir dosyadan okunur.
- **Etkileşimli rehber:** Kurulumdan sonra adım adım bir rehber her özelliği notch'ta ışık karesiyle gösterir; menü çubuğu simgesinden istediğin zaman yeniden başlatılır.
- **Müzikte ekstralar:** Uyku zamanlayıcısı (15–90 dk sonra ya da şarkı bitince durdur), Apple Music'te şarkıyı beğenme kalbi ve sözlerin arayüz diline yapay zekayla isteğe bağlı çevirisi.
- **Raf araçları:** Gerçek önizleme küçük resimleri; tıklayıp seç, Boşluk'a basınca macOS Hızlı Bakış paneli açılır (← → ile gezin). Resme sağ tıkla: dönüştür (PNG, JPEG, HEIC, TIFF), küçült ya da ok, kutu, kalem, vurgu ve siyah kutuyla işaretle.
- **Dünya saati ve ağ hızı:** Sistem sekmesinde saat farkıyla birlikte en fazla üç şehir ve canlı indirme/yükleme hızı (Mbps ya da MB/s).
- Kısayol: `⌃⌥Space` aç/kapat; her sekmeye kendi genel kısayolunu da atayabilirsin (Ayarlar › Davranış ve sekmeler › Kısayol). Menü çubuğunda gülen yüzlü simge; Dock'ta yer kaplamaz.

## Kurulum

**Homebrew ile:**

```bash
brew tap farukzbek/tap
brew install --cask mate-notch
```

**Ya da elle:**

1. [Mate-Notch.dmg](https://github.com/Farukzbek/Mate-Notch/releases/latest/download/Mate-Notch.dmg) dosyasını indir.
2. DMG'yi aç, **Mate Notch**'u **Uygulamalar** klasörüne sürükle.
3. Uygulamalar'dan aç. İzin isteklerini (Müzik/Spotify, Takvim) onayla.

Uygulama Developer ID ile imzalı ve Apple tarafından onaylıdır (notarized); ilk açılışta ek bir adım gerekmez.

Ayarlar: menü çubuğundaki simge › **Ayarlar…** (veya açık notch'taki ⚙).

## Kaynaktan derleme

Xcode 15+ (veya Swift 5.9+ araçları) gerekir.

```bash
git clone https://github.com/Farukzbek/Mate-Notch.git
cd Mate-Notch
./build.sh              # hızlı derleme → "Mate Notch.app"
./build.sh --release    # evrensel uygulama + DMG → dist/
```

## Sürüm yayınlama

```bash
VERSION=1.0.0 ./build.sh --release     # dist/Mate-Notch.dmg üretir
```

`dist/Mate-Notch.dmg` dosyasını GitHub **Releases** sayfasına yükle (dosya adı `Mate-Notch.dmg` kalmalı; README'deki indirme bağlantısı buna işaret eder).
Apple Developer ID sertifikan varsa `SIGN_ID="Developer ID Application: …" ./build.sh --release` ile imzalayabilir, notarize edince yukarıdaki "Yine de Aç" uyarısı kalkar.

İmzalama ve Apple onayı (notarization) için bkz. [docs/IMZA.md](docs/IMZA.md).

## Projeyi destekle

Mate Notch işine yarıyorsa GitHub'da bir ⭐ vermen başkalarının onu bulmasına yardım eder, bir arkadaşına göstermen daha da çok. Hata ve fikirler [Issues](https://github.com/Farukzbek/Mate-Notch/issues) bölümünde; kod ya da çeviriyle yardım etmek için [CONTRIBUTING.md](CONTRIBUTING.md) dosyasına bak.

## Lisans

MIT — bkz. [LICENSE](LICENSE).
