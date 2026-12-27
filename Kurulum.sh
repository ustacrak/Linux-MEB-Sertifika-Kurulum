#!/usr/bin/env bash
# MEB kök sertifikasını indirir, parmak izini gösterip onay ister ve
# dağıtımın sistem sertifika deposuna ekler. --kaldir ile geri alır.
#
# Bu betik MEB (T.C. Millî Eğitim Bakanlığı) ile ilişkili değildir.
# Kök sertifika kurmanın anlamı için README.md içindeki "Güvenlik" bölümünü okuyun.

set -euo pipefail

CERT_URL="https://sertifika.meb.gov.tr/MEB_SERTIFIKASI.cer"
ANCHOR_NAME="meb-sertifikasi.crt"          # her dağıtımda aynı dosya adı
LEGACY_DIR="/usr/share/ca-certificates/meb" # betiğin eski sürümünün kullandığı yer
MAX_BYTES=65536                             # bir sertifika bundan büyük olamaz

ISLEM="kur"
DOSYA=""
BEKLENEN_IZ=""
EVET=0

kullanim() {
    cat <<'EOF'
Kullanım: sudo ./Kurulum.sh [seçenek]

  (seçenek yok)         Sertifikayı indirir, parmak izini gösterir, onay alıp kurar.
  --kaldir              Sertifikayı sistem deposundan kaldırır.
  --dosya YOL           İndirmek yerine bu .cer/.crt dosyasını kullanır.
  --parmak-izi SHA256   Beklenen SHA-256 parmak izi (iki nokta üst üste olsun
                        olmasın). Eşleşmezse kurulum durur; soru sorulmaz.
  --evet                Parmak izini yalnızca gösterir, onay sormaz (otomasyon için;
                        sertifikayı doğrulamadan kurar, dikkatli kullanın).
  -h, --yardim          Bu yardımı gösterir.
EOF
}

hata() { echo "HATA: $*" >&2; exit 1; }
bilgi() { echo "==> $*"; }

ARGLAR=("$@")   # aşağıdaki döngü "$@"ı tüketir; sudo ile yeniden başlatırken gerekli
while [ $# -gt 0 ]; do
    case "$1" in
        --kaldir) ISLEM="kaldir" ;;
        --dosya)
            [ $# -ge 2 ] || hata "--dosya bir yol bekliyor."
            DOSYA="$2"; shift ;;
        --dosya=*) DOSYA="${1#*=}" ;;
        --parmak-izi)
            [ $# -ge 2 ] || hata "--parmak-izi bir SHA-256 değeri bekliyor."
            BEKLENEN_IZ="$2"; shift ;;
        --parmak-izi=*) BEKLENEN_IZ="${1#*=}" ;;
        --evet) EVET=1 ;;
        -h|--yardim|--help) kullanim; exit 0 ;;
        *) kullanim >&2; hata "Bilinmeyen seçenek: $1" ;;
    esac
    shift
done

# -------------------------
# Root denetimi
# -------------------------
if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        bilgi "Root yetkisi gerekiyor, sudo ile yeniden başlatılıyor..."
        exec sudo -- bash "$0" ${ARGLAR[@]+"${ARGLAR[@]}"}
    fi
    hata "Bu betik root olarak çalışmalı: sudo ./Kurulum.sh"
fi

# -------------------------
# Geçici klasör (çıkışta her durumda silinir)
# -------------------------
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# -------------------------
# Dağıtım tespiti (ID ve ID_LIKE'a bakar)
# -------------------------
[ -r /etc/os-release ] || hata "/etc/os-release okunamadı, dağıtım tespit edilemedi."
# shellcheck disable=SC1091
. /etc/os-release
FAMILY=""
for kimlik in ${ID:-} ${ID_LIKE:-}; do
    case "$kimlik" in
        debian|ubuntu)                FAMILY="debian"; break ;;
        arch|manjaro)                 FAMILY="arch"; break ;;
        fedora|rhel|centos)           FAMILY="fedora"; break ;;
        opensuse*|suse|sles)          FAMILY="suse"; break ;;
    esac
done
[ -n "$FAMILY" ] || hata "Bu dağıtım desteklenmiyor: ${ID:-bilinmiyor} (ID_LIKE: ${ID_LIKE:-yok})"

case "$FAMILY" in
    debian) ANCHOR_DIR="/usr/local/share/ca-certificates"
            BUNDLE="/etc/ssl/certs/ca-certificates.crt" ;;
    arch)   ANCHOR_DIR="/etc/ca-certificates/trust-source/anchors"
            BUNDLE="/etc/ca-certificates/extracted/tls-ca-bundle.pem" ;;
    fedora) ANCHOR_DIR="/etc/pki/ca-trust/source/anchors"
            BUNDLE="/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem" ;;
    suse)   ANCHOR_DIR="/etc/pki/trust/anchors"
            BUNDLE="/etc/ssl/ca-bundle.pem" ;;
esac
ANCHOR="$ANCHOR_DIR/$ANCHOR_NAME"

guncelle_depo() {
    case "$FAMILY" in
        debian|suse) update-ca-certificates >/dev/null ;;
        arch|fedora) update-ca-trust extract 2>/dev/null || update-ca-trust ;;
    esac
}

# Eski sürümün bıraktığı dosyaları (varsa) topla; bunlar yalnızca bizim adlarımız.
eski_kalintilari_sil() {
    local f degisti=0
    for f in "$LEGACY_DIR/MEB_SERTIFIKASI.cer" "$LEGACY_DIR/MEB_SERTIFIKASI.crt"; do
        if [ -e "$f" ]; then
            if [ "$FAMILY" != "debian" ] && command -v trust >/dev/null 2>&1; then
                trust anchor --remove "$f" >/dev/null 2>&1 || true
            fi
            rm -f -- "$f"; degisti=1
        fi
    done
    rmdir "$LEGACY_DIR" 2>/dev/null || true
    if [ "$FAMILY" = "debian" ] && [ -f /etc/ca-certificates.conf ] \
        && grep -q '^meb/MEB_SERTIFIKASI\.crt$' /etc/ca-certificates.conf; then
        sed -i '/^meb\/MEB_SERTIFIKASI\.crt$/d' /etc/ca-certificates.conf; degisti=1
    fi
    return $(( degisti == 1 ? 0 : 1 ))
}

# -------------------------
# KALDIRMA
# -------------------------
if [ "$ISLEM" = "kaldir" ]; then
    bulundu=0
    if [ -e "$ANCHOR" ]; then rm -f -- "$ANCHOR"; bulundu=1; fi
    if eski_kalintilari_sil; then bulundu=1; fi
    if [ "$bulundu" -eq 0 ]; then
        bilgi "Kurulu MEB sertifikası bulunamadı, yapılacak bir şey yok."
        exit 0
    fi
    if [ "$FAMILY" = "debian" ]; then
        update-ca-certificates --fresh >/dev/null
    else
        guncelle_depo
    fi
    if [ -e "$ANCHOR" ]; then hata "Dosya hâlâ duruyor: $ANCHOR"; fi
    bilgi "MEB sertifikası kaldırıldı. (Tarayıcıya elle eklediyseniz oradan da silin.)"
    exit 0
fi

# -------------------------
# Gerekli araçlar (yalnızca eksikse kurulur)
# -------------------------
araclari_hazirla() {
    local eksik=0
    command -v openssl >/dev/null 2>&1 || eksik=1
    if [ -z "$DOSYA" ]; then
        command -v curl >/dev/null 2>&1 || command -v wget >/dev/null 2>&1 || eksik=1
    fi
    case "$FAMILY" in
        debian|suse) command -v update-ca-certificates >/dev/null 2>&1 || eksik=1 ;;
        arch|fedora) command -v update-ca-trust >/dev/null 2>&1 || eksik=1 ;;
    esac
    [ "$eksik" -eq 1 ] || return 0

    bilgi "Eksik araçlar kuruluyor (openssl, ca-certificates, curl)..."
    case "$FAMILY" in
        debian) apt-get update && apt-get install -y --no-install-recommends openssl ca-certificates curl ;;
        arch)   pacman -S --needed --noconfirm openssl ca-certificates curl ;;
        fedora) dnf install -y openssl ca-certificates curl ;;
        suse)   zypper --non-interactive install openssl ca-certificates curl ;;
    esac
}
araclari_hazirla

# -------------------------
# Sertifikayı al (yalnızca HTTPS)
# -------------------------
HAM="$TMP/ham.cer"
if [ -n "$DOSYA" ]; then
    [ -f "$DOSYA" ] || hata "Dosya bulunamadı: $DOSYA"
    cp -- "$DOSYA" "$HAM"
else
    bilgi "İndiriliyor: $CERT_URL"
    if command -v curl >/dev/null 2>&1; then
        curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
             --max-time 30 --max-filesize "$MAX_BYTES" -o "$HAM" "$CERT_URL" \
            || hata "İndirilemedi. Ağınızı kontrol edin ya da dosyayı elle indirip --dosya ile verin."
    else
        wget --quiet --timeout=30 --max-redirect=0 -O "$HAM" "$CERT_URL" \
            || hata "İndirilemedi. Ağınızı kontrol edin ya da dosyayı elle indirip --dosya ile verin."
    fi
fi

boyut=$(wc -c < "$HAM")
[ "$boyut" -gt 0 ] || hata "Dosya boş."
[ "$boyut" -le "$MAX_BYTES" ] || hata "Dosya beklenmedik şekilde büyük ($boyut bayt); sertifika olmayabilir."

# DER ya da PEM kabul et, hepsini PEM'e çevir
PEM="$TMP/meb.crt"
if ! openssl x509 -inform DER -in "$HAM" -out "$PEM" 2>/dev/null \
   && ! openssl x509 -inform PEM -in "$HAM" -out "$PEM" 2>/dev/null; then
    hata "Dosya geçerli bir X.509 sertifikası değil (indirme bir hata sayfası olabilir)."
fi

# Sertifikanın bir CA olduğunu doğrula
openssl x509 -in "$PEM" -noout -text | grep -q 'CA:TRUE' \
    || hata "Bu sertifika bir CA sertifikası değil (CA:TRUE yok); kök olarak kurulmaz."
openssl x509 -in "$PEM" -noout -checkend 0 >/dev/null \
    || hata "Sertifikanın geçerlilik süresi dolmuş."

# -------------------------
# Parmak izi: göster ve onaylat
# -------------------------
normalize() { printf '%s' "$1" | tr -d ': \n' | tr 'A-F' 'a-f'; }
IZ="$(openssl x509 -in "$PEM" -noout -fingerprint -sha256 | cut -d= -f2)"

echo
echo "  Konu      : $(openssl x509 -in "$PEM" -noout -subject | sed 's/^subject= *//')"
echo "  Veren     : $(openssl x509 -in "$PEM" -noout -issuer | sed 's/^issuer= *//')"
echo "  Başlangıç : $(openssl x509 -in "$PEM" -noout -startdate | cut -d= -f2)"
echo "  Bitiş     : $(openssl x509 -in "$PEM" -noout -enddate | cut -d= -f2)"
echo "  SHA-256   : $IZ"
echo
echo "  Bu bir KÖK sertifikadır: sahibi, onu kullanan ağdaki şifreli (HTTPS)"
echo "  trafiği açabilir. Yalnızca gerekiyorsa kurun."
echo

if [ -n "$BEKLENEN_IZ" ]; then
    [ "$(normalize "$IZ")" = "$(normalize "$BEKLENEN_IZ")" ] \
        || hata "Parmak izi beklenenle eşleşmiyor. Kurulum yapılmadı."
    bilgi "Parmak izi beklenen değerle eşleşti."
elif [ "$EVET" -eq 1 ]; then
    bilgi "--evet verildi, onay sorulmadan devam ediliyor."
else
    { : < /dev/tty > /dev/tty; } 2>/dev/null \
        || hata "Onay için terminal yok. --parmak-izi SHA256 ile çalıştırın."
    printf '  Parmak izini güvenilir bir kaynaktan doğruladınız mı? Kurulsun mu? [e/H] ' > /dev/tty
    read -r cevap < /dev/tty || cevap=""
    case "$cevap" in
        e|E|evet|Evet) ;;
        *) echo "Vazgeçildi, hiçbir şey kurulmadı."; exit 1 ;;
    esac
fi

# -------------------------
# Kur (tekrar çalıştırmak güvenli: aynı dosya aynı yere yazılır)
# -------------------------
eski_kalintilari_sil || true
mkdir -p "$ANCHOR_DIR"
if [ -f "$ANCHOR" ] && [ "$(normalize "$(openssl x509 -in "$ANCHOR" -noout -fingerprint -sha256 | cut -d= -f2)")" = "$(normalize "$IZ")" ]; then
    bilgi "Aynı sertifika zaten kurulu; depo yine de yenileniyor."
else
    install -m 0644 "$PEM" "$ANCHOR"
fi
guncelle_depo

# -------------------------
# Doğrulama
# -------------------------
bilgi "Doğrulanıyor..."
[ -f "$BUNDLE" ] || hata "Sistem sertifika paketi bulunamadı: $BUNDLE"
# Kendinden imzalı sertifika, paket içindeyse kendi kendini doğrular; değilse hata verir.
if openssl verify -CAfile "$BUNDLE" "$ANCHOR" >/dev/null 2>&1; then
    bilgi "Tamam: MEB sertifikası sistem deposunda (dağıtım: ${ID:-?}, aile: $FAMILY)."
    echo "    Dosya: $ANCHOR"
    echo "    Kaldırmak için: sudo ./Kurulum.sh --kaldir"
else
    hata "Sertifika kopyalandı ama sistem paketinde ($BUNDLE) görünmüyor."
fi
