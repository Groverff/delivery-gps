#!/data/data/com.termux/files/usr/bin/bash
# (اختياري) بناء ملف APK على سيرفرات GitHub ثم تنزيله إلى هاتفك:   bash apk.sh
# يحتاج أن تكون قد شغّلت setup.sh أولاً. يستغرق البناء نحو 5-8 دقائق.
set -e
cd "$(dirname "$0")"

git add -A
git commit -m "تحديث قبل بناء APK" >/dev/null 2>&1 || true
git push

echo "⏳ بدء البناء على GitHub Actions…"
for i in 1 2 3 4 5; do
  gh workflow run build-apk.yml && break
  echo "   (الـ workflow لم يظهر بعد، إعادة المحاولة…)"
  sleep 5
done
sleep 8
RUN="$(gh run list --workflow=build-apk.yml --limit 1 --json databaseId -q '.[0].databaseId')"
gh run watch "$RUN" --exit-status

OUT="$HOME/storage/downloads"
[ -d "$OUT" ] || OUT="$HOME"
rm -rf "$OUT/delivery-gps-apk"
gh run download "$RUN" -n delivery-gps-apk -D "$OUT/delivery-gps-apk"
echo "✅ الملف جاهز: $OUT/delivery-gps-apk/app-debug.apk"
if command -v termux-open >/dev/null 2>&1; then
  termux-open "$OUT/delivery-gps-apk/app-debug.apk" || true
fi
echo "إن لم يبدأ التثبيت: افتح الملف من تطبيق «الملفات» واسمح بالتثبيت من مصدر غير معروف."
