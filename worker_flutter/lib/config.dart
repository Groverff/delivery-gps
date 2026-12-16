/// كُتب تلقائيًا بواسطة setup-cloud.sh (رابط مشروع Supabase والمفتاح العام).
const String kSupabaseUrl = 'https://qqwtdcglfgiqtbqsutpi.supabase.co';
const String kSupabaseKey = 'sb_publishable_TPG55vhnqWAqFfaWkGZjew_PLfP70bX';

bool get cloudConfigured => !kSupabaseUrl.contains('YOUR-') && !kSupabaseKey.contains('YOUR-');
