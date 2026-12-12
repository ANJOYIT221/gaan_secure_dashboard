import 'package:shared_preferences/shared_preferences.dart';

/// Adresse du serveur GAAN Secure (sans /api/v1).
///
/// Par défaut : `--dart-define=API_ORIGIN=...` au build, sinon la démo.
/// Modifiable depuis l'écran de connexion (mémorisé sur l'appareil).
class AppConfig {
  AppConfig._();

  static const String defaultOrigin =
      String.fromEnvironment('API_ORIGIN', defaultValue: 'https://demo.anjoy-it.com');

  static const _kOrigin = 'api_origin';
  static const _kLang = 'ui_lang';

  static late SharedPreferences prefs;
  static String origin = defaultOrigin;

  static Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    origin = normalize(prefs.getString(_kOrigin) ?? defaultOrigin);
  }

  static String normalize(String v) {
    var s = v.trim();
    if (s.isEmpty) return defaultOrigin;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('/api/v1')) s = s.substring(0, s.length - 7);
    return s;
  }

  static Future<void> setOrigin(String v) async {
    origin = normalize(v);
    await prefs.setString(_kOrigin, origin);
  }

  static String get apiBase => '$origin/api/v1';
  static String get socketUrl => '$origin/realtime';

  static const _kSidebar = 'sidebar_compact';
  static bool get sidebarCompact => prefs.getBool(_kSidebar) ?? false;
  static Future<void> setSidebarCompact(bool v) => prefs.setBool(_kSidebar, v);

  static const _kRingtone = 'ringtone';
  static String get ringtoneId => prefs.getString(_kRingtone) ?? 'classic';
  static Future<void> setRingtoneId(String v) => prefs.setString(_kRingtone, v);

  static String? get savedLang => prefs.getString(_kLang);
  static Future<void> saveLang(String code) => prefs.setString(_kLang, code);
}
