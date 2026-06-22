import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  static String get supabaseUrl => dotenv.env['SUPABASE_URL'] ?? '';
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY'] ?? '';
  static String get apiBaseUrl => dotenv.env['API_BASE_URL'] ?? 'http://10.0.2.2:8000';

  static bool get isSupabaseConfigured {
    return supabaseUrl.startsWith('https://') &&
        !supabaseUrl.contains('your-project') &&
        supabaseAnonKey.isNotEmpty &&
        supabaseAnonKey != 'your-anon-key';
  }
}
