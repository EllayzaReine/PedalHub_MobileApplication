import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  static const String supabaseUrl = 'https://lnbdudfuqemarczocjcm.supabase.co';

  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImxuYmR1ZGZ1cWVtYXJjem9jamNtIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjY0MDI3MzksImV4cCI6MjA4MTk3ODczOX0.kgbxMMibojYuJpq2jikjh0NJ-TtkZI-oCBY4uS51YBQ';

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        // ✅ Enable persistent session storage
      ),
    );
  }

  static SupabaseClient get client => Supabase.instance.client;
}
