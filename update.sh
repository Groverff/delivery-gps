#!/data/data/com.termux/files/usr/bin/bash
# رفع أي تعديل إلى GitHub:   bash update.sh "وصف التعديل"
cd "$(dirname "$0")" || exit 1
git add -A
if git commit -m "${1:-تحديث}"; then
  git push
  echo "✅ تم الرفع. التحديث يظهر على الرابط خلال دقيقة تقريباً (أغلق التطبيق وافتحه مرتين)."
else
  echo "لا توجد تغييرات للرفع."
fi
