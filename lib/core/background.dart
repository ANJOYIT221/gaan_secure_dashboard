import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Fonctionnement en arrière-plan (Android) : service de premier plan qui garde
/// la connexion temps réel, notifications des appels / urgences / alertes.
class Background {
  Background._();

  static const _ch = MethodChannel('gaan/background');
  static bool get supported => !kIsWeb && Platform.isAndroid;

  static Future<T?> _call<T>(String m, [Map<String, Object?>? a]) async {
    if (!supported) return null;
    try {
      return await _ch.invokeMethod<T>(m, a);
    } catch (_) {
      return null;
    }
  }

  static Future<void> start(String title, String text) => _call('start', {'title': title, 'text': text});
  static Future<void> stop() => _call('stop');

  /// [kind] : `call`, `emergency` ou `alert`.
  static Future<void> notify(int id, String kind, String title, String body) =>
      _call('notify', {'id': id, 'kind': kind, 'title': title, 'body': body});
  static Future<void> cancel(int id) => _call('cancel', {'id': id});

  /// Ramène l'app au premier plan ; `false` si l'autorisation de superposition manque.
  static Future<bool> bringToFront() async => await _call<bool>('bringToFront') ?? false;

  /// {notifications, battery, overlay, fullScreen} → accordé ou non.
  static Future<Map<String, bool>> status() async {
    final r = await _call<Map>('status');
    return r == null ? {} : r.map((k, v) => MapEntry('$k', v == true));
  }

  static Future<void> requestNotifications() => _call('requestNotifications');
  static Future<void> openBattery() => _call('openBattery');
  static Future<void> openOverlay() => _call('openOverlay');
  static Future<void> openFullScreen() => _call('openFullScreen');
}
