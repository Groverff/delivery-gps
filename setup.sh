#!/data/data/com.termux/files/usr/bin/bash
# تشغيل مرة واحدة من Termux:   bash setup.sh            (اسم المستودع الافتراضي: delivery-gps)
#                              bash setup.sh اسم-آخر
set -e
REPO="${1:-delivery-gps}"
cd "$(dirname "$0")"

echo "==> 1/5  تثبيت الأدوات (git + gh)"
pkg update -y
pkg install -y git gh

echo "==> 2/5  تسجيل الدخول إلى GitHub"
if ! gh auth status >/dev/null 2>&1; then
  echo "اختر: GitHub.com ثم HTTPS ثم Login with a web browser (انسخ الرمز وافتح github.com/login/device) أو الصق Token"
  gh auth login
fi
gh auth setup-git

USER_NAME="$(gh api user -q .login)"
USER_ID="$(gh api user -q .id)"
if [ -z "$(git config --global user.name || true)" ]; then git config --global user.name "$USER_NAME"; fi
if [ -z "$(git config --global user.email || true)" ]; then git config --global user.email "${USER_ID}+${USER_NAME}@users.noreply.github.com"; fi

echo "==> 3/5  تجهيز المستودع المحلي"
[ -d .git ] || git init -b main
git add -A
git commit -m "مسار التوصيل: النسخة الأولى" || true
git branch -M main

echo "==> 4/5  إنشاء المستودع على GitHub ورفع الملفات"
if gh repo view "$USER_NAME/$REPO" >/dev/null 2>&1; then
  git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$USER_NAME/$REPO.git"
  git push -u origin main
else
  gh repo create "$REPO" --public --source=. --remote=origin --push
fi

echo "==> 5/5  تفعيل GitHub Pages (الرابط الذي يفتح منه التطبيق)"
echo '{"source":{"branch":"main","path":"/"}}' | gh api -X POST "repos/$USER_NAME/$REPO/pages" --input - >/dev/null 2>&1 \
  || echo "(Pages مفعّلة مسبقاً أو قيد التفعيل)"

echo
echo "✅ تم! بعد 1-3 دقائق افتح هذا الرابط في Chrome على هاتفك:"
echo "   https://$USER_NAME.github.io/$REPO/"
echo "ثم القائمة ⋮ ← «تثبيت التطبيق» أو «إضافة إلى الشاشة الرئيسية»."
echo "لرفع أي تعديل لاحقاً:  bash update.sh \"وصف التعديل\""
