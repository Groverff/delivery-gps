#!/data/data/com.termux/files/usr/bin/bash
# يربط التطبيقين (المالك + العامل) بمشروع Supabase الخاص بك:
#   bash setup-cloud.sh                       ← يسألك عن الرابط والمفتاح
#   bash setup-cloud.sh "https://xxxx.supabase.co" "sb_publishable_..."
# المفتاح العام (publishable / anon) آمن للنشر: الحماية الفعلية في قاعدة البيانات (RLS).
# لا تضع هنا أبدًا مفتاح service_role أو secret.
set -e
cd "$(dirname "$0")"
URL="$1"; KEY="$2"
[ -n "$URL" ] || read -r -p "رابط المشروع (https://xxxx.supabase.co): " URL
[ -n "$KEY" ] || read -r -p "المفتاح العام (publishable/anon): " KEY
URL="${URL%/}"; URL="${URL%/rest/v1}"
case "$URL" in https://*.*) ;; *) echo "❌ الرابط يجب أن يبدأ بـ https:// ويشبه https://xxxx.supabase.co"; exit 1;; esac
echo "$URL" | grep -Eq '^https://[A-Za-z0-9.-]+$' || { echo "❌ رموز غير مقبولة في الرابط"; exit 1; }
echo "$KEY" | grep -Eq '^[A-Za-z0-9._-]{20,}$' || { echo "❌ المفتاح غير صالح (حروف وأرقام ونقاط وشرطات فقط)"; exit 1; }
case "$KEY" in *service_role*|sb_secret_*) echo "❌ هذا مفتاح سري! استعمل المفتاح العام فقط."; exit 1;; esac
# مفتاح JWT قديم: تأكد أنه ليس service_role
if echo "$KEY" | grep -q '^eyJ'; then
  PAY="$(echo "$KEY" | cut -d. -f2 | tr '_-' '/+')"; while [ $(( ${#PAY} % 4 )) -ne 0 ]; do PAY="$PAY="; done
  if echo "$PAY" | base64 -d 2>/dev/null | grep -q 'service_role'; then echo "❌ هذا مفتاح service_role السري! استعمل anon/publishable."; exit 1; fi
fi

cat > worker_flutter/lib/config.dart <<DART
/// كُتب تلقائيًا بواسطة setup-cloud.sh (رابط مشروع Supabase والمفتاح العام).
const String kSupabaseUrl = '$URL';
const String kSupabaseKey = '$KEY';

bool get cloudConfigured => !kSupabaseUrl.contains('YOUR-') && !kSupabaseKey.contains('YOUR-');
DART

cat > owner/js/cloud-config.js <<JS
/* كُتب تلقائيًا بواسطة setup-cloud.sh (رابط مشروع Supabase والمفتاح العام).
   يمكنك أيضًا إدخالهما يدويًا من: الإعدادات ▸ الربط السحابي. */
export const CLOUD = { url: '$URL', key: '$KEY' };
JS

echo "✅ كُتبت الإعدادات في worker_flutter/lib/config.dart و owner/js/cloud-config.js"
bash update.sh "ربط التطبيقين بمشروع Supabase"
echo
echo "الخطوة التالية:"
echo "  bash apk.sh worker    ← بناء تطبيق العامل"
echo "  bash apk.sh owner     ← إعادة بناء تطبيق المالك (ليحمل الإعدادات)"
