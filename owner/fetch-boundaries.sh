#!/data/data/com.termux/files/usr/bin/bash
# (اختياري) ينزّل حدود بلديات البليدة داخل التطبيق ليعمل بدون إنترنت من أول مرة.
# التطبيق يحمّلها تلقائيًا من الإنترنت عند أول فتح، فهذا الملف للاحتياط فقط.
# الاستعمال من مجلد المشروع:  bash owner/fetch-boundaries.sh && bash update.sh "حدود البلديات"
cd "$(dirname "$0")" || exit 1
mkdir -p data
URL="https://cdn.jsdelivr.net/npm/geoalgeria@2.7.0/data/geojson/commune-boundaries/9.geojson"
if curl -fL --retry 3 -o data/blida-communes.json "$URL"; then
  echo "✅ تم: $(wc -c < data/blida-communes.json) بايت — البيانات © مساهمو OpenStreetMap (ODbL)"
else
  rm -f data/blida-communes.json
  echo "❌ فشل التنزيل. لا مشكلة: التطبيق سيحمّلها بنفسه عند أول فتح مع الإنترنت."
fi
