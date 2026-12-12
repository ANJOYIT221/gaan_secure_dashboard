import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api.dart';
import '../core/i18n.dart';

enum AuthStatus { starting, offline, signedOut, signedIn }

/// Session utilisateur : restauration au démarrage, connexion, profil, déconnexion.
class AuthController extends ChangeNotifier {
  AuthController(this.api, this.i18n) {
    api.onSessionLost = () {
      if (status == AuthStatus.signedIn) _signedOut();
    };
  }

  final Api api;
  final I18n i18n;

  AuthStatus status = AuthStatus.starting;
  Map<String, dynamic>? user; // {id,email,role,firstName,lastName,language}
  Map<String, dynamic>? profile; // GET /me
  Timer? _retry;
  int _retryN = 0;

  /// Appelé à la connexion et à la déconnexion (socket, état temps réel).
  void Function(bool signedIn)? onSessionChanged;

  String get role => (profile?['role'] ?? user?['role'] ?? 'employee') as String;
  bool get isSecurity => role == 'security' || role == 'admin';
  bool get isAdmin => role == 'admin';
  String get firstName => (profile?['firstName'] ?? user?['firstName'] ?? '') as String;
  String get lastName => (profile?['lastName'] ?? user?['lastName'] ?? '') as String;
  String? get userId => (user?['id'] ?? profile?['id']) as String?;
  String get availability => (profile?['availability'] ?? 'available') as String;

  /// Au démarrage : un refresh réussi = connecté ; 401 = écran de connexion ;
  /// erreur réseau ou 429 = on garde le cookie et on réessaie.
  Future<void> restore() async {
    _retry?.cancel();
    try {
      final data = await api.refresh();
      await _signedIn(data);
    } catch (e) {
      final code = Api.status(e);
      if (code == 401 || code == 403 || code == 400) {
        status = AuthStatus.signedOut;
        notifyListeners();
      } else {
        status = AuthStatus.offline;
        notifyListeners();
        _retryN++;
        _retry = Timer(Duration(seconds: (2 * _retryN).clamp(2, 30)), restore);
      }
    }
  }

  Future<void> login(String email, String password) async {
    final data = await api.login(email.trim(), password);
    await _signedIn(data);
  }

  Future<void> _signedIn(Map<String, dynamic> data) async {
    _retryN = 0;
    user = Map<String, dynamic>.from(data['user'] as Map? ?? {});
    try {
      await loadProfile();
    } catch (_) {}
    final lang = (profile?['language'] ?? user?['language']) as String?;
    if (lang != null && lang.isNotEmpty && lang != i18n.lang) await i18n.use(lang);
    status = AuthStatus.signedIn;
    notifyListeners();
    onSessionChanged?.call(true);
  }

  Future<void> loadProfile() async {
    profile = Map<String, dynamic>.from(await api.get('/me') as Map);
    notifyListeners();
  }

  Future<void> updateMe(Map<String, dynamic> body) async {
    profile = Map<String, dynamic>.from(await api.patch('/me', body) as Map);
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    await i18n.use(code);
    if (status == AuthStatus.signedIn) {
      try {
        await updateMe({'language': code});
      } catch (_) {}
    }
  }

  Future<void> logout() async {
    onSessionChanged?.call(false);
    await api.logout();
    _signedOut();
  }

  void _signedOut() {
    api.accessToken = null;
    user = null;
    profile = null;
    status = AuthStatus.signedOut;
    onSessionChanged?.call(false);
    notifyListeners();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }
}
