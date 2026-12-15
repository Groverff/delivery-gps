/// يُكتب هذا الملف تلقائيًا بواسطة setup-cloud.sh (رابط مشروع Supabase والمفتاح العام).
const String kSupabaseUrl = 'https://YOUR-PROJECT.supabase.co';
const String kSupabaseKey = 'YOUR-PUBLISHABLE-KEY';

bool get cloudConfigured => !kSupabaseUrl.contains('YOUR-') && !kSupabaseKey.contains('YOUR-');
