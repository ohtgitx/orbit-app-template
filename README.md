# Orbit Studio · Flutter webview şablonu

Panel ayarlarını (`/api/config/{token}`) build sırasında `assets/app_config.json` dosyasına indirir ve `build_id` ekler.

## Kurulum (Türkçe)
1. Bu şablonu kendi GitHub hesabınızda bir repo olarak yayınlayın (`.github/workflows/build.yml` dahil).
2. Repo > Settings > Secrets and variables > Actions > **CALLBACK_SECRET** oluşturun (panel `.env` içindeki `BUILD_CALLBACK_SECRET` ile birebir aynı değer).
3. GitHub'da `workflow` + `repo` izinli bir kişisel erişim token'ı (PAT) oluşturun.
4. Panel `.env` değerleri:
   ```
   GITHUB_TOKEN=ghp_xxx
   GITHUB_REPO=kullanici/bu-repo
   GITHUB_WORKFLOW=build.yml
   BUILD_CALLBACK_SECRET=uzun-rastgele-bir-deger
   ```
   Ardından `php artisan config:clear && php artisan migrate --force`.
5. Panel herkese açık bir URL'de olmalı (GitHub runner'ları `config_url`, `callback_url` ve keystore adresine erişir).

## İmzalama
- Android keystore panelde saklanır (`apps.keystore_b64`, `apps.keystore_pass`; Crypt ile şifreli, config çıktısında yer almaz).
- İlk build'de keystore `keytool` ile üretilir ve `POST /api/apps/{token}/keystore` ile panele kaydedilir; sonraki build'ler aynı anahtarı `GET` ile alır, böylece güncellemeler aynı imzayla çıkar.
- APK `apksigner` ile imzalanır. Uç noktalar `X-Callback-Secret` başlığıyla korunur.
- iOS imzalama yoktur (`--no-codesign`).

## Özellikler
URL izin listesi (dışı harici tarayıcıda), tel:/mailto:/intent bağlantıları, özel CSS/JS, WhatsApp ve paylaş butonları, açılış medyası (resim/gif/video), çevrimdışı sayfa, kamera/mikrofon/konum izinleri, AdMob banner, OneSignal push, güncelleme penceresi (zorunlu güncelleme dahil), günlük ping.

Not: Bu ortamda Flutter SDK olmadığı için kod derlenerek test edilmedi.
