# Linux MEB Sertifika Kurulum

**English summary:** A small shell script for Linux users on school networks in Turkey that download the Ministry of National Education (MEB) root certificate, show its SHA-256 fingerprint for confirmation, and install it into the system CA store (Debian/Ubuntu, Arch/Manjaro, Fedora/RHEL, openSUSE). `sudo ./Kurulum.sh` installs it, `sudo ./Kurulum.sh --kaldir` removes it. This project is not affiliated with MEB. Installing a root CA lets its owner read your HTTPS traffic on networks that use it; install only if you need to, and remove it afterwards.

---

Okul ağında (MEB ağında) Linux kullanan öğrenci ve öğretmenler için: MEB'in **MEB_SERTIFIKASI.cer** kök sertifikasını indirir, parmak izini gösterip onayınızı alır ve sistemin sertifika deposuna ekler. İşiniz bitince tek komutla geri kaldırır.

> Bu proje **Millî Eğitim Bakanlığı ile resmî bir bağı olmayan**, bağımsız bir çalışmadır. Sertifikayı MEB'in kendi sitesinden indirir; üretmez, değiştirmez.

## Kurulum

```bash
git clone https://github.com/ustacrak/Linux-MEB-Sertifika-Kurulum.git
cd Linux-MEB-Sertifika-Kurulum
chmod +x Kurulum.sh
sudo ./Kurulum.sh
```

Betik sertifikanın **SHA-256 parmak izini** ve geçerlilik bilgisini gösterir, sonra `Kurulsun mu? [e/H]` diye sorar. Varsayılan cevap hayırdır.

Seçenekler:

| Seçenek | Ne yapar |
| --- | --- |
| `--kaldir` | Sertifikayı sistem deposundan kaldırır |
| `--dosya YOL` | İndirmek yerine elinizdeki `.cer`/`.crt` dosyasını kullanır |
| `--parmak-izi SHA256` | Beklenen parmak izini verirsiniz; eşleşmezse kurulum durur, soru sorulmaz |
| `--evet` | Onay sormaz (yalnızca otomasyon için; sertifikayı doğrulamadan kurar) |
| `-h`, `--yardim` | Yardımı gösterir |

## Kaldırma

```bash
sudo ./Kurulum.sh --kaldir
```

Betiğin eski sürümüyle kurduysanız onun bıraktığı dosyaları da temizler. Tarayıcıya elle eklediyseniz (aşağıya bakın) oradan da silmeniz gerekir. Okul ağını artık kullanmıyorsanız sertifikayı kaldırmanız önerilir.

## Betik ne yapar?

1. Root olup olmadığınıza bakar; değilseniz `sudo` ile kendini yeniden başlatır.
2. Dağıtımı `/etc/os-release` içinden (`ID` ve `ID_LIKE`) tespit eder. Eksik araç (openssl, curl, ca-certificates) varsa yalnızca onları kurar.
3. Sertifikayı **yalnızca HTTPS ile** `https://sertifika.meb.gov.tr/MEB_SERTIFIKASI.cer` adresinden, geçici bir klasöre indirir. İndirme başarısız olursa, dosya boşsa/çok büyükse, geçerli bir sertifika değilse, bir CA sertifikası değilse ya da süresi dolmuşsa durur.
4. Konu, veren, geçerlilik tarihleri ve SHA-256 parmak izini gösterir; onay alır.
5. Sertifikayı dağıtımın sertifika klasörüne kopyalar ve deposunu günceller:

   | Dağıtım ailesi | Dosya | Güncelleme komutu |
   | --- | --- | --- |
   | Debian, Ubuntu | `/usr/local/share/ca-certificates/meb-sertifikasi.crt` | `update-ca-certificates` |
   | Arch, Manjaro | `/etc/ca-certificates/trust-source/anchors/meb-sertifikasi.crt` | `update-ca-trust` |
   | Fedora, RHEL | `/etc/pki/ca-trust/source/anchors/meb-sertifikasi.crt` | `update-ca-trust` |
   | openSUSE | `/etc/pki/trust/anchors/meb-sertifikasi.crt` | `update-ca-certificates` |

6. Doğrular: sertifikanın sistemin birleşik sertifika paketinde gerçekten bulunduğunu `openssl verify` ile kontrol eder.
7. Geçici dosyaları her durumda siler. Betiği tekrar çalıştırmak güvenlidir (aynı dosya aynı yere yazılır).

Elle doğrulamak isterseniz:

```bash
trust list | grep -i -A3 fatihca        # Arch, Fedora, openSUSE
openssl x509 -in /yol/meb-sertifikasi.crt -noout -subject -fingerprint -sha256
```

## Hangi dağıtımlarda denendi?

Betik **atılabilir Docker konteynerlerinde** şu imajlarda uçtan uca denendi (kurulum, tekrar kurulum, kaldırma, tekrar kaldırma, yanlış parmak izi, terminalsiz onay, kalıntı kontrolü; Arch üzerinde ayrıca etkileşimli `e`/`h` cevabı):

* Debian (`debian:stable-slim`)
* Fedora (`fedora:latest`)
* Arch Linux (`archlinux:latest`)
* openSUSE Tumbleweed (`opensuse/tumbleweed`)

Ubuntu, Manjaro, RHEL ve openSUSE Leap için kod aynı yolu izler ama **bu dağıtımlarda denenmedi**. Gerçek bir masaüstünde ve tarayıcılarda da denenmedi. Betik `shellcheck` ile uyarısız geçer.

## Güvenlik: kök sertifika kurmak ne demek?

* Sisteminize **kök (CA) sertifika** eklediğinizde bilgisayarınız, o sertifikanın sahibinin imzaladığı **her sitenin sertifikasına güvenir**. Sertifika sahibi, bir ağda şifreli trafiği aracı olarak çözebilen bir sistem (ör. okul ağındaki filtre) kurmuşsa, o ağdaki HTTPS trafiğinizi görebilir. MEB ağında bunun nasıl kullanıldığını bilmiyorum; en güvenlisi, bu sertifika kuruluyken okul ağındaki trafiğin görülebileceğini varsaymaktır.
* İndirdiğim sertifikada bir ad kısıtlaması (hangi alan adlarına imza atabileceğini sınırlayan alan) görünmüyor; yani teknik olarak her alan adı için sertifika üretebilir.
* Bu yüzden: **yalnızca gerçekten gerekiyorsa kurun** (ör. okul ağında bazı sitelerin sertifika hatası vermesi), işiniz bitince `--kaldir` ile kaldırın. Banka, e-posta gibi hassas girişleri bu sertifika kuruluyken okul ağında yapmayın.
* **Parmak izi doğrulaması:** MEB sertifika portalı (`https://sertifika.meb.gov.tr`) sertifikanın parmak izini yayımlamıyor; betik bu yüzden parmak izini sizin gözünüzün önüne koyar. 27 Aralık 2026'da HTTPS ile indirdiğim dosyanın değerleri şunlardı, ancak bunu **resmî bir MEB kaynağıyla karşılaştıramadım**; yani "resmî parmak izi" diye sunulmuyor:

  ```
  Konu/Veren : DC=tr, DC=gov, DC=mebca, CN=fatihca
  Geçerlilik : 9 Mart 2016 - 9 Mart 2036
  SHA-256    : C4:F8:04:D0:93:BA:78:5D:EB:C6:9B:59:17:F2:99:FE:6E:A9:E8:AA:2E:66:83:E8:3F:4D:C9:CD:51:C0:8E:75
  ```

  Emin olmak için okulunuzun bilgi işlem sorumlusuna ya da MEB'e bu parmak izini sorabilirsiniz. Eşleşmiyorsa onay vermeyin.
* Betik hiçbir veriyi dışarı göndermez; yalnızca yukarıdaki adresten sertifikayı indirir ve (gerekirse) paket yöneticisini çalıştırır. Kaynak kodu kısadır, çalıştırmadan önce okuyabilirsiniz.

---

# Tarayıcılara sertifika elle nasıl eklenir?

Bazı tarayıcılar kendi sertifika deposunu kullanır; bu yüzden sistem deposuna eklenen sertifika hepsine yansımayabilir. Kurulumdan sonra bir sitede hâlâ sertifika hatası görüyorsanız aşağıdaki adımları izleyin. Dosya olarak betiğin kurduğu `.crt` dosyasını (yukarıdaki tabloda yolu var) seçebilirsiniz.

## Firefox

Firefox varsayılan olarak sistem CA deposunu **kullanmaz**. Elle eklemek için:

1. Adres çubuğuna `about:preferences#privacy` yazın
2. Aşağıya inip **Sertifikalar → Sertifikaları Görüntüle** düğmesine tıklayın
3. **Yetkililer (Authorities)** sekmesine geçin
4. **İçe Aktar** düğmesine tıklayın ve `meb-sertifikasi.crt` dosyasını seçin
5. **Bu CA, web sitelerini tanımlayabilir** kutusunu işaretleyin

Kaldırmak için aynı pencerede sertifikayı (`fatihca`) seçip **Sil veya Güvenme** deyin.

## Google Chrome / Chromium / Edge / Brave

Bu tarayıcılar Linux'ta sürüme ve kuruluma göre sistem deposunu ya da kullanıcının NSS veritabanını kullanabilir; bu depoda hangisinin geçerli olduğu doğrulanmadı. Sistem kurulumundan sonra hata sürüyorsa elle ekleyin:

1. Ayarlar → Gizlilik ve Güvenlik → Güvenlik → **Sertifikaları yönet** (Brave'de `brave://settings/certificates`)
2. **Yetkililer (Authorities)** sekmesine gidin
3. **İçe Aktar** düğmesine basın ve `meb-sertifikasi.crt` dosyasını seçin
4. Web siteleri için güven seçeneğini işaretleyip onaylayın

Kaldırmak için aynı sekmeden sertifikayı silin.

---

## Lisans

[MIT](LICENSE)
