import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../api/api.dart';
import '../core/background.dart';
import '../core/config.dart';
import '../core/format.dart';
import 'auth.dart';
import 'sound.dart';

/// État temps réel : socket `/realtime`, appels entrants, mode secours, alertes.
///
/// Le socket ne fait que pousser ; toutes les actions passent par REST.
/// À chaque connexion et au retour au premier plan : `GET /me/live`.
class LiveController extends ChangeNotifier with WidgetsBindingObserver {
  LiveController(this.api, this.auth, this.sound) {
    WidgetsBinding.instance.addObserver(this);
    auth.onSessionChanged = (on) => on ? start() : stop();
  }

  final Api api;
  final AuthController auth;
  final SoundService sound;

  io.Socket? _socket;
  bool _active = false;
  bool connected = false;
  Timer? _reconnect;
  int _reconnectN = 0;
  Timer? _poll;
  final _rnd = Random();

  /// Appels en cours, le plus ancien d'abord.
  final List<Map<String, dynamic>> calls = [];

  /// Urgence active : {emergency_id, started_at, message, assembly_point, my_visitors}
  Map<String, dynamic>? emergency;
  String? ackedAt;
  bool justEnded = false;
  Timer? _endedTimer;

  /// L'app est-elle à l'écran ? Sinon on notifie (Android).
  bool _foreground = true;
  String? _notifiedCall, _notifiedEmergency;

  /// Alertes ouvertes (sécurité).
  List<Map<String, dynamic>> openAlerts = [];

  /// Incrémenté quand les écrans doivent se recharger
  /// (appel mis à jour, alerte, visite modifiée, ou toutes les 45 s).
  final ValueNotifier<int> dataTick = ValueNotifier(0);

  /// Incrémenté quand le roll-call doit être rechargé.
  final ValueNotifier<int> rollCallTick = ValueNotifier(0);

  void start() {
    _active = true;
    final t = auth.i18n.t;
    Background.start(t('bg.serviceTitle'), t('bg.serviceText'));
    _reconnectN = 0;
    connect();
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 45), (_) {
      dataTick.value++;
      if (auth.isSecurity) loadAlerts();
    });
    if (auth.isSecurity) loadAlerts();
  }

  void stop() {
    _active = false;
    Background.stop();
    _reconnect?.cancel();
    _poll?.cancel();
    final old = _socket;
    _socket = null;
    old?.dispose();
    connected = false;
    calls.clear();
    emergency = null;
    ackedAt = null;
    openAlerts = [];
    _syncEffects();
    notifyListeners();
  }

  void connect() {
    if (!_active) return;
    _reconnect?.cancel();
    final old = _socket;
    _socket = null;
    old?.dispose();
    final s = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': api.accessToken})
          .enableForceNew()
          .disableReconnection()
          .disableAutoConnect()
          .build(),
    );
    _socket = s;
    s
      ..onConnect((_) {
        _reconnectN = 0;
        connected = true;
        notifyListeners();
        pullLive();
        dataTick.value++;
        if (auth.isSecurity) loadAlerts();
      })
      // Ignorer les événements d'un ancien socket qu'on vient de remplacer.
      ..onDisconnect((_) {
        if (identical(_socket, s)) _lost();
      })
      ..onConnectError((_) {
        if (identical(_socket, s)) _lost();
      })
      ..on('call.ringing', (d) => _onRinging(_map(d)))
      ..on('call.updated', (d) => _onCallUpdated(_map(d)))
      ..on('emergency.started', (d) => _onEmergencyStarted(_map(d)))
      ..on('emergency.updated', (_) => rollCallTick.value++)
      ..on('emergency.ended', (d) => _onEmergencyEnded(_map(d)))
      ..on('alert.raised', (d) => _onAlert(_map(d), raised: true))
      ..on('alert.updated', (d) => _onAlert(_map(d), raised: false))
      ..on('visit.changed', (_) => dataTick.value++)
      ..connect();
  }

  static Map<String, dynamic> _map(dynamic d) {
    if (d is Map) return Map<String, dynamic>.from(d);
    if (d is List && d.isNotEmpty && d.first is Map) return Map<String, dynamic>.from(d.first as Map);
    return {};
  }

  void _lost() {
    if (connected) {
      connected = false;
      notifyListeners();
    }
    if (!_active) return;
    _reconnect?.cancel();
    final n = _reconnectN++;
    final delay = min(30000, 500 * pow(2, n).toInt()) + _rnd.nextInt(800);
    _reconnect = Timer(Duration(milliseconds: delay), () async {
      if (!_active) return;
      // Le serveur déconnecte sur jeton expiré : on rafraîchit avant de reconnecter.
      try {
        await api.refresh();
      } catch (e) {
        if (Api.status(e) == 401) return; // session perdue → AuthController gère
      }
      connect();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg != _foreground) {
      _foreground = fg;
      _syncNotifications();
    }
    if (state == AppLifecycleState.resumed && _active) {
      if (!connected) {
        _reconnectN = 0;
        _lost();
      } else {
        pullLive();
      }
      dataTick.value++;
    }
  }

  /// Remplace l'état local par celui du serveur.
  Future<void> pullLive() async {
    try {
      final d = Map<String, dynamic>.from(await api.get('/me/live') as Map);
      calls
        ..clear()
        ..addAll(((d['calls'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
      _sortCalls();
      final em = d['emergency'];
      if (em is Map) {
        final prevId = emergency?['emergency_id'];
        emergency = Map<String, dynamic>.from(em);
        if (prevId != emergency!['emergency_id']) ackedAt = null;
      } else {
        emergency = null;
        ackedAt = null;
      }
      _syncEffects();
      notifyListeners();
    } catch (_) {}
  }

  // Appels ------------------------------------------------------------------

  void _sortCalls() => calls.sort((a, b) => '${a['started_at']}'.compareTo('${b['started_at']}'));

  void _onRinging(Map<String, dynamic> c) {
    if (c['call_id'] == null) return;
    calls.removeWhere((e) => e['call_id'] == c['call_id']);
    calls.add(c);
    _sortCalls();
    _syncEffects();
    notifyListeners();
  }

  void _onCallUpdated(Map<String, dynamic> d) {
    if (d['status'] != 'ringing') {
      final before = calls.length;
      calls.removeWhere((e) => e['call_id'] == d['call_id']);
      if (calls.length != before) {
        _syncEffects();
        notifyListeners();
      }
    }
    dataTick.value++;
  }

  /// Retire l'appel tout de suite (optimiste) ; en cas d'échec on relit /me/live.
  Future<String?> answer(String callId, Map<String, dynamic> body) async {
    calls.removeWhere((e) => e['call_id'] == callId);
    _syncEffects();
    notifyListeners();
    try {
      await api.post('/calls/$callId/answer', body);
      return null;
    } catch (e) {
      await pullLive();
      return Api.status(e) == 409 ? null : 'error';
    }
  }

  /// Appel expiré localement : on le retire, le serveur s'occupe du reste.
  void expire(String callId) {
    calls.removeWhere((e) => e['call_id'] == callId);
    _syncEffects();
    notifyListeners();
  }

  // Urgence ------------------------------------------------------------------

  void _onEmergencyStarted(Map<String, dynamic> d) {
    // L'alarme ne dépend d'aucune requête : on affiche directement le payload.
    final sameId = emergency?['emergency_id'] == d['emergency_id'];
    emergency = {
      ...?emergency,
      ...d,
      'my_visitors': sameId ? (emergency?['my_visitors'] ?? []) : [],
    };
    if (!sameId) ackedAt = null;
    justEnded = false;
    _syncEffects();
    notifyListeners();
    _fillVisitors(d['emergency_id']);
  }

  Future<void> _fillVisitors(Object? id, [int attempt = 0]) async {
    try {
      final d = Map<String, dynamic>.from(await api.get('/me/live') as Map);
      final em = d['emergency'];
      if (em is Map && emergency != null && emergency!['emergency_id'] == em['emergency_id']) {
        emergency = {...emergency!, ...Map<String, dynamic>.from(em)};
        notifyListeners();
      }
    } catch (_) {
      if (attempt < 8 && emergency?['emergency_id'] == id) {
        final ms = min(20000, 1000 * pow(2, attempt).toInt()) + _rnd.nextInt(1500);
        Timer(Duration(milliseconds: ms), () => _fillVisitors(id, attempt + 1));
      }
    }
  }

  void _onEmergencyEnded(Map<String, dynamic> d) {
    if (emergency == null) return;
    emergency = null;
    ackedAt = null;
    justEnded = true;
    _endedTimer?.cancel();
    _endedTimer = Timer(const Duration(seconds: 12), () {
      justEnded = false;
      notifyListeners();
    });
    _syncEffects();
    notifyListeners();
    dataTick.value++;
  }

  Future<bool> ackSafe() async {
    final id = emergency?['emergency_id'];
    if (id == null) return false;
    try {
      final r = await api.post('/emergencies/$id/ack');
      ackedAt = (r is Map ? r['at'] : null) as String? ?? DateTime.now().toUtc().toIso8601String();
      _syncEffects();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Déclenchement (sécurité). Si une urgence est déjà active, l'API la renvoie.
  Future<void> trigger() async {
    await api.post('/emergencies', {});
    await pullLive();
  }

  // Alertes ------------------------------------------------------------------

  Future<void> loadAlerts() async {
    try {
      final r = await api.get('/alerts', {'status': 'open'});
      final list = (r is Map ? r['items'] : r) as List? ?? [];
      openAlerts = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
    } catch (_) {}
  }

  void _onAlert(Map<String, dynamic> a, {required bool raised}) {
    if (a['id'] == null) return;
    if (raised) a['status'] ??= 'open';
    openAlerts.removeWhere((e) => e['id'] == a['id']);
    if (a['status'] != 'resolved') openAlerts.insert(0, a);
    if (raised && !_foreground && auth.isSecurity) {
      final t = auth.i18n.t;
      final type = '${a['type'] ?? ''}';
      Background.notify(1000 + '${a['id']}'.hashCode % 1000, 'alert',
          '${a['title'] ?? t('bg.alertTitle')}', type.isEmpty ? '' : t('atype.$type'));
    }
    notifyListeners();
    dataTick.value++;
  }

  // Effets : son et écran allumé ---------------------------------------------

  void _syncEffects() {
    final em = emergency != null;
    sound.alarm(em && ackedAt == null);
    sound.ringing(!em && calls.isNotEmpty);
    // Sans activité attachée (app fermée), le wakelock n'est pas disponible.
    (em ? WakelockPlus.enable() : WakelockPlus.disable()).catchError((_) {});
    _syncNotifications();
  }

  static const _idEmergency = 10, _idCall = 11;

  /// En arrière-plan : notification + retour au premier plan pour un appel
  /// ou une urgence. Au premier plan, l'overlay suffit.
  void _syncNotifications() {
    final t = auth.i18n.t;
    final em = emergency;
    if (em != null && ackedAt == null && !_foreground) {
      final id = '${em['emergency_id']}';
      if (_notifiedEmergency != id) {
        _notifiedEmergency = id;
        final point = '${em['assembly_point'] ?? ''}'.trim();
        final msg = '${em['message'] ?? ''}'.trim();
        Background.notify(_idEmergency, 'emergency', t('bg.emergencyTitle'),
            [if (msg.isNotEmpty) msg, if (point.isNotEmpty) t('bg.assembly', {'point': point})].join('\n'));
        Background.bringToFront();
      }
    } else {
      _notifiedEmergency = null;
      Background.cancel(_idEmergency);
    }

    final call = em == null && calls.isNotEmpty ? calls.first : null;
    if (call != null && !_foreground) {
      final id = '${call['call_id']}';
      if (_notifiedCall != id) {
        _notifiedCall = id;
        final v = call['visitor'] is Map ? Map<String, dynamic>.from(call['visitor'] as Map) : <String, dynamic>{};
        final name = fullName(v['first_name'] ?? v['firstName'], v['last_name'] ?? v['lastName']);
        final company = '${v['company'] ?? ''}'.trim();
        Background.notify(_idCall, 'call', t('bg.callTitle'),
            [if (name.isNotEmpty) name, if (company.isNotEmpty) company].join(' · '));
        Background.bringToFront();
      }
    } else {
      _notifiedCall = null;
      Background.cancel(_idCall);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    super.dispose();
  }
}
