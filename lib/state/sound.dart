import 'package:audioplayers/audioplayers.dart';

import '../core/config.dart';

/// Une sonnerie d'appel au choix (fichier dans assets/sounds/).
class Ringtone {
  const Ringtone(this.id, this.labelKey, this.asset);
  final String id;
  final String labelKey;
  final String asset;
}

/// Sonnerie d'appel visiteur (au choix de l'utilisateur) et alarme d'évacuation, en boucle.
class SoundService {
  SoundService() {
    for (final p in [_ring, _alarm, _preview]) {
      p.setAudioContext(_ctx);
    }
    _ring.setReleaseMode(ReleaseMode.loop);
    _alarm.setReleaseMode(ReleaseMode.loop);
  }

  static const ringtones = [
    Ringtone('classic', 'x.rt.classic', 'sounds/sonnerie_visiteur.wav'),
    Ringtone('chime', 'x.rt.chime', 'sounds/ring_carillon.wav'),
    Ringtone('soft', 'x.rt.soft', 'sounds/ring_douce.wav'),
    Ringtone('phone', 'x.rt.phone', 'sounds/ring_telephone.wav'),
    Ringtone('beeps', 'x.rt.beeps', 'sounds/ring_bips.wav'),
  ];

  static final _ctx = AudioContext(
    android: const AudioContextAndroid(
      usageType: AndroidUsageType.alarm,
      contentType: AndroidContentType.sonification,
      audioFocus: AndroidAudioFocus.gainTransient,
      stayAwake: true,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
  );

  final _ring = AudioPlayer(playerId: 'ring');
  final _alarm = AudioPlayer(playerId: 'alarm');
  final _preview = AudioPlayer(playerId: 'preview');
  bool _ringOn = false, _alarmOn = false;

  /// Sonnerie choisie (mémorisée sur l'appareil).
  Ringtone get ringtone =>
      ringtones.firstWhere((r) => r.id == AppConfig.ringtoneId, orElse: () => ringtones.first);

  Future<void> setRingtone(String id) async {
    await AppConfig.setRingtoneId(id);
    // Si un appel sonne déjà, on passe tout de suite à la nouvelle sonnerie.
    if (_ringOn) {
      _ringOn = false;
      await ringing(true);
    }
  }

  Future<void> ringing(bool on) async {
    if (on == _ringOn) return;
    _ringOn = on;
    try {
      if (on) {
        await _preview.stop();
        await _ring.play(AssetSource(ringtone.asset), volume: 1);
      } else {
        await _ring.stop();
      }
    } catch (_) {}
  }

  Future<void> alarm(bool on) async {
    if (on == _alarmOn) return;
    _alarmOn = on;
    try {
      on ? await _alarm.play(AssetSource('sounds/alarme_evacuation.wav'), volume: 1) : await _alarm.stop();
    } catch (_) {}
  }

  /// Écoute d'une sonnerie depuis le profil (4 secondes, ou jusqu'à `stopPreview`).
  Future<void> preview([String? id]) async {
    if (_ringOn || _alarmOn) return;
    final r = ringtones.firstWhere((e) => e.id == id, orElse: () => ringtone);
    try {
      await _preview.stop();
      await _preview.setReleaseMode(ReleaseMode.loop);
      await _preview.play(AssetSource(r.asset), volume: 1);
      final started = DateTime.now();
      _previewStarted = started;
      await Future<void>.delayed(const Duration(seconds: 4));
      if (_previewStarted == started) await _preview.stop();
    } catch (_) {}
  }

  DateTime? _previewStarted;

  Future<void> stopPreview() async {
    _previewStarted = null;
    try {
      await _preview.stop();
    } catch (_) {}
  }

  /// Ancien test du profil : écoute de la sonnerie choisie.
  Future<void> testRing() => preview();
}
