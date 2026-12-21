#!/data/data/com.termux/files/usr/bin/bash
# ينشئ «مفتاح توقيع» دائمًا مرة واحدة ويحفظه في أسرار GitHub (Secrets) — لا يُرفع إلى المستودع أبدًا.
# فائدته: كل نسخة جديدة من التطبيق تحمل نفس التوقيع، فيثبّتها أندرويد فوق النسخة القديمة (تحديث) دون حذف التطبيق.
# يعمل تلقائيًا من apk.sh؛ ولا يفعل شيئًا إن كان المفتاح موجودًا.
set -e
cd "$(dirname "$0")"

command -v gh >/dev/null 2>&1 || { echo "❌ أداة gh غير مثبتة (شغّل setup.sh أولًا)."; exit 1; }

# هل المفتاح محفوظ مسبقًا؟ (إن فشل الاتصال نتوقف ولا نُنشئ مفتاحًا جديدًا بالخطأ)
LIST="$(gh secret list 2>&1)" || { echo "❌ تعذّر الاتصال بـ GitHub. تحقق من الإنترنت وأعد الأمر."; exit 1; }
if printf '%s\n' "$LIST" | grep -q '^DJILOX_KS_B64' && printf '%s\n' "$LIST" | grep -q '^DJILOX_KS_PASS'; then
  echo "✅ مفتاح التوقيع موجود بالفعل في GitHub."
  exit 0
fi

B="$HOME/.djilox-signing"

if [ ! -s "$B/djilox.p12" ] || [ ! -s "$B/password.txt" ]; then
  if ! command -v openssl >/dev/null 2>&1; then
    echo "⏳ تثبيت أداة openssl (مرة واحدة)…"
    pkg install -y openssl-tool >/dev/null 2>&1 || pkg install -y openssl >/dev/null 2>&1 || true
  fi
  command -v openssl >/dev/null 2>&1 || { echo "❌ تعذّر تثبيت openssl. شغّل: pkg install openssl-tool ثم أعد الأمر."; exit 1; }

  # مجلد مؤقت خارج المستودع كي لا يُرفع المفتاح بالخطأ
  W="$(mktemp -d)"
  trap 'rm -rf "$W"' EXIT
  PW="$(openssl rand -hex 16)"
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$W/k.pem" -out "$W/c.pem" -days 36500 \
    -subj "/CN=Djilox/O=Djilox/C=DZ" >/dev/null 2>&1
  openssl pkcs12 -export -inkey "$W/k.pem" -in "$W/c.pem" -name djilox -out "$W/ks.p12" -passout "pass:$PW" >/dev/null 2>&1
  [ -s "$W/ks.p12" ] || { echo "❌ تعذّر إنشاء المفتاح."; exit 1; }
  # نسخة احتياطية في مجلد تيرموكس الخاص (خارج المستودع). إن فشل الرفع لاحقًا نعيد استعمالها بدل إنشاء مفتاح آخر
  mkdir -p "$B"
  chmod 700 "$B" 2>/dev/null || true
  cp "$W/ks.p12" "$B/djilox.p12"
  printf '%s' "$PW" > "$B/password.txt"
  chmod 600 "$B/djilox.p12" "$B/password.txt" 2>/dev/null || true
fi

base64 -w0 "$B/djilox.p12" | gh secret set DJILOX_KS_B64
gh secret set DJILOX_KS_PASS < "$B/password.txt"

echo "✅ تم حفظ مفتاح التوقيع الدائم في GitHub."
echo "   نسخة احتياطية خاصة: $B (لا ترسلها لأحد)"
