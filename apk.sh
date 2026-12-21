#!/data/data/com.termux/files/usr/bin/bash
# بناء ملف APK على سيرفرات GitHub ثم تنزيله إلى هاتفك.
#   bash apk.sh owner-app ← تطبيق المالك الجديد «مركز القيادة» (Flutter)
#   bash apk.sh worker    ← تطبيق العامل «نبض التوزيع» (Flutter)
#   bash apk.sh owner     ← نسخة المالك القديمة (ويب)
#   bash apk.sh v1        ← التطبيق القديم (عامل واحد)
# يحتاج أن تكون قد شغّلت setup.sh أولاً. يستغرق البناء نحو 6-10 دقائق.
# إن انقطع الإنترنت أثناء الانتظار يعيد السكربت المحاولة تلقائيًا ولا يعلن فشلًا كاذبًا.
set -e
cd "$(dirname "$0")"
APP="${1:-owner}"
case "$APP" in owner|v1|worker|owner-app) ;; *) echo "❌ الخيارات: owner-app أو worker أو owner أو v1"; exit 1;; esac
WF=build-apk.yml
[ "$APP" = worker ] && WF=build-worker.yml
[ "$APP" = owner-app ] && WF=build-owner-app.yml

# ينفّذ أمرًا ويعيد المحاولة عند انقطاع الشبكة (5 مرات)
retry() {
  local n=0
  until "$@"; do
    n=$((n + 1))
    [ "$n" -ge 5 ] && return 1
    echo "   (تعذّر الاتصال، إعادة المحاولة $n/5…)"
    sleep 6
  done
}

# مفتاح التوقيع الدائم (يُنشأ مرة واحدة تلقائيًا): بفضله تتثبّت كل نسخة جديدة فوق القديمة دون حذف التطبيق
if [ "$APP" = worker ] || [ "$APP" = owner-app ]; then
  bash ./setup-signing.sh || echo "⚠️ تعذّر ضبط مفتاح التوقيع الآن؛ سيُبنى التطبيق بتوقيع مؤقت (لن يتحدّث فوق القديم). أعد الأمر لاحقًا."
fi

retry git add -A 2>/dev/null || true
git commit -m "تحديث قبل بناء APK" >/dev/null 2>&1 || true
retry git push || { echo "❌ تعذّر رفع التغييرات (تحقق من الإنترنت) ثم أعد الأمر."; exit 1; }

# آخر تشغيل موجود قبل الإطلاق (حتى لا نتابع تشغيلاً قديمًا بالخطأ)
last_run() { gh run list --workflow="$WF" --limit 1 --json databaseId -q '.[0].databaseId' 2>/dev/null; }
BEFORE="$(last_run || true)"

echo "⏳ بدء بناء ($APP) على GitHub Actions…"
for i in 1 2 3 4 5; do
  if [ "$APP" = worker ] || [ "$APP" = owner-app ]; then gh workflow run "$WF" && break; else gh workflow run "$WF" -f app="$APP" && break; fi
  echo "   (الـ workflow لم يظهر بعد، إعادة المحاولة…)"
  sleep 6
done

RUN=""
for i in $(seq 1 30); do
  sleep 3
  RUN="$(last_run || true)"
  [ -n "$RUN" ] && [ "$RUN" != "$BEFORE" ] && break
  RUN=""
done
[ -n "$RUN" ] || { echo "❌ لم يبدأ التشغيل. افتح تبويب Actions في المستودع وتحقق."; exit 1; }
echo "رقم التشغيل: $RUN"

# ننتظر بالاستطلاع (لا gh run watch) كي لا يُحسب انقطاع الإنترنت فشلًا في البناء
RESULT=""
LOST=0
TICK=0
while true; do
  ST="$(gh run view "$RUN" --json status,conclusion -q '.status + " " + (.conclusion // "")' 2>/dev/null || true)"
  if [ -z "$ST" ]; then
    LOST=$((LOST + 1))
    if [ "$LOST" -ge 60 ]; then RESULT=unknown; break; fi
    [ $((LOST % 3)) -eq 1 ] && echo "   (لا يوجد اتصال الآن، سأواصل المحاولة…)"
    sleep 10
    continue
  fi
  LOST=0
  case "$ST" in
    "completed success") RESULT=success; break;;
    completed*) RESULT=failed; break;;
  esac
  TICK=$((TICK + 1))
  [ $((TICK % 3)) -eq 1 ] && echo "   … ${ST%% *}"
  sleep 10
done

if [ "$RESULT" = unknown ]; then
  echo
  echo "⚠️ انقطع الاتصال طويلًا ولا أعرف نتيجة البناء. ليس فشلًا مؤكدًا."
  echo "عندما يعود الإنترنت شغّل:"
  echo "   gh run view $RUN"
  echo "فإن كان success نزّله بالأمر:"
  echo "   gh run download $RUN -n app-apk -D ~/storage/downloads/dist-apk/$APP"
  exit 2
fi

if [ "$RESULT" = failed ]; then
  echo
  echo "❌ فشل البناء. آخر سطور السجل:"
  retry gh run view "$RUN" --log-failed 2>/dev/null | grep -v "Unzipping" | sed -E 's/^[^\t]*\t[^\t]*\t[0-9T:.Z-]+ ?//' | tail -140 || true
  echo
  echo "انسخ السطور أعلاه وأرسلها لي لأصلح المشكلة."
  exit 1
fi

OUT="$HOME/storage/downloads"
[ -d "$OUT" ] || OUT="$HOME"
DEST="$OUT/dist-apk/$APP"
rm -rf "$DEST"
retry gh run download "$RUN" -n app-apk -D "$DEST" || {
  echo "✅ البناء نجح لكن التنزيل تعذّر (الإنترنت). عندما يعود شغّل:"
  echo "   gh run download $RUN -n app-apk -D $DEST"
  exit 2
}
APK="$(ls "$DEST"/*.apk | head -1)"
echo "✅ الملف جاهز: $APK"
if command -v termux-open >/dev/null 2>&1; then
  termux-open "$APK" || true
fi
echo "إن لم يبدأ التثبيت: افتح الملف من تطبيق «الملفات» واسمح بالتثبيت من مصدر غير معروف."
