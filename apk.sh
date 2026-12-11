#!/data/data/com.termux/files/usr/bin/bash
# بناء ملف APK على سيرفرات GitHub ثم تنزيله إلى هاتفك.
#   bash apk.sh          ← نسخة المالك «مركز القيادة» (الافتراضي)
#   bash apk.sh v1       ← التطبيق القديم (عامل واحد)
# يحتاج أن تكون قد شغّلت setup.sh أولاً. يستغرق البناء نحو 6-10 دقائق.
set -e
cd "$(dirname "$0")"
APP="${1:-owner}"
case "$APP" in owner|v1) ;; *) echo "❌ الخيارات: owner أو v1"; exit 1;; esac

git add -A
git commit -m "تحديث قبل بناء APK" >/dev/null 2>&1 || true
git push

# آخر تشغيل موجود قبل الإطلاق (حتى لا نتابع تشغيلاً قديمًا بالخطأ)
BEFORE="$(gh run list --workflow=build-apk.yml --limit 1 --json databaseId -q '.[0].databaseId' 2>/dev/null || true)"

echo "⏳ بدء بناء ($APP) على GitHub Actions…"
for i in 1 2 3 4 5; do
  gh workflow run build-apk.yml -f app="$APP" && break
  echo "   (الـ workflow لم يظهر بعد، إعادة المحاولة…)"
  sleep 6
done

RUN=""
for i in $(seq 1 20); do
  sleep 3
  RUN="$(gh run list --workflow=build-apk.yml --limit 1 --json databaseId -q '.[0].databaseId' 2>/dev/null || true)"
  [ -n "$RUN" ] && [ "$RUN" != "$BEFORE" ] && break
  RUN=""
done
[ -n "$RUN" ] || { echo "❌ لم يبدأ التشغيل. افتح تبويب Actions في المستودع وتحقق."; exit 1; }

if ! gh run watch "$RUN" --exit-status; then
  echo
  echo "❌ فشل البناء. آخر سطور السجل:"
  gh run view "$RUN" --log-failed 2>/dev/null | tail -70 || true
  echo
  echo "انسخ السطور أعلاه وأرسلها لي لأصلح المشكلة."
  exit 1
fi

OUT="$HOME/storage/downloads"
[ -d "$OUT" ] || OUT="$HOME"
rm -rf "$OUT/dist-apk"
gh run download "$RUN" -n app-apk -D "$OUT/dist-apk"
APK="$(ls "$OUT"/dist-apk/*.apk | head -1)"
echo "✅ الملف جاهز: $APK"
if command -v termux-open >/dev/null 2>&1; then
  termux-open "$APK" || true
fi
echo "إن لم يبدأ التثبيت: افتح الملف من تطبيق «الملفات» واسمح بالتثبيت من مصدر غير معروف."
