import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'config.dart';

class LanguageInfo {
  LanguageInfo(this.code, this.name, this.nativeName, this.rtl, this.origin, this.ready);
  final String code, name, nativeName, origin;
  final bool rtl, ready;

  factory LanguageInfo.fromJson(Map<String, dynamic> j) => LanguageInfo(
        j['code'] as String,
        (j['name'] ?? j['code']) as String,
        (j['nativeName'] ?? j['name'] ?? j['code']) as String,
        j['rtl'] == true,
        (j['origin'] ?? 'ai') as String,
        j['ready'] != false,
      );
}

/// Traductions : mêmes clés que l'application web (`fr` = source).
///
/// fr/en/de/es/it sont embarquées (de/es/it complétées par l'anglais).
/// Les autres langues sont demandées à l'API (`GET /i18n/{lang}`), qui peut
/// répondre 202 pendant la génération : on affiche le partiel et on réessaie.
class I18n extends ChangeNotifier {
  I18n(this._dio);
  final Dio Function() _dio;

  static const builtins = ['fr', 'en', 'de', 'es', 'it'];
  static const rtlCodes = {'ar', 'he', 'fa', 'ur'};

  String lang = 'fr';
  bool translating = false;
  Map<String, String> _cur = {};
  Map<String, String> _en = {};
  Map<String, String> _fr = {};
  final Map<String, Map<String, String>> _cache = {};
  List<LanguageInfo> languages = [
    LanguageInfo('fr', 'French', 'Français', false, 'builtin', true),
    LanguageInfo('en', 'English', 'English', false, 'builtin', true),
    LanguageInfo('de', 'German', 'Deutsch', false, 'builtin', true),
    LanguageInfo('es', 'Spanish', 'Español', false, 'builtin', true),
    LanguageInfo('it', 'Italian', 'Italiano', false, 'builtin', true),
  ];
  int _gen = 0;

  bool get rtl => rtlCodes.contains(lang);
  TextDirection get direction => rtl ? TextDirection.rtl : TextDirection.ltr;
  Locale get locale => Locale(lang);

  Future<Map<String, String>> _asset(String code) async {
    final raw = await rootBundle.loadString('assets/i18n/$code.json');
    return (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
  }

  Future<void> init() async {
    _fr = await _asset('fr');
    _en = await _asset('en');
    await use(AppConfig.savedLang ?? 'fr', save: false);
  }

  Future<void> loadLanguages() async {
    try {
      final r = await _dio().get('/i18n/languages');
      final list = (r.data as List).map((e) => LanguageInfo.fromJson(e as Map<String, dynamic>)).toList();
      if (list.isNotEmpty) {
        languages = list;
        notifyListeners();
      }
    } catch (_) {/* liste embarquée */}
  }

  Future<void> use(String code, {bool save = true}) async {
    final gen = ++_gen;
    lang = code;
    if (save) unawaited(AppConfig.saveLang(code));
    if (code == 'fr') {
      _cur = _fr;
    } else if (code == 'en') {
      _cur = _en;
    } else if (builtins.contains(code)) {
      _cur = await _asset(code);
    } else if (_cache[code] != null) {
      _cur = _cache[code]!;
    } else {
      _cur = {};
      notifyListeners();
      unawaited(_fetchRemote(code, gen));
      return;
    }
    translating = false;
    notifyListeners();
  }

  Future<void> _fetchRemote(String code, int gen) async {
    translating = true;
    notifyListeners();
    for (var i = 0; i < 30 && gen == _gen; i++) {
      try {
        final r = await _dio().get('/i18n/$code',
            options: Options(validateStatus: (s) => s != null && s < 500));
        if (gen != _gen) return;
        if (r.statusCode == 200 || r.statusCode == 202) {
          final keys = ((r.data as Map)['keys'] as Map? ?? {}).map((k, v) => MapEntry('$k', '$v'));
          _cur = keys;
          if (r.statusCode == 200) {
            _cache[code] = keys;
            translating = false;
            notifyListeners();
            return;
          }
          notifyListeners();
        } else {
          break;
        }
      } catch (_) {}
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (gen == _gen) {
      translating = false;
      notifyListeners();
    }
  }

  /// Traduit `key`. Les variables sont entre accolades simples : `{name}`.
  String t(String key, [Map<String, Object?> params = const {}]) {
    var s = _cur[key] ?? _extra[lang]?[key] ?? _en[key] ?? _extra['en']?[key] ?? _fr[key] ?? _extra['fr']?[key] ?? key;
    params.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
    return s;
  }

  /// Chaînes propres à l'app Flutter (non traduites par l'API).
  static const Map<String, Map<String, String>> _extra = {
    'fr': {
      'x.server': 'Serveur',
      'x.serverHint': 'Adresse du serveur GAAN Secure',
      'x.retry': 'Réessayer',
      'x.offline': 'Connexion au serveur perdue — reconnexion…',
      'x.networkError': 'Serveur injoignable. Vérifiez la connexion.',
      'x.rateLimited': 'Trop de requêtes, réessayez dans un instant.',
      'x.forbidden': 'Accès refusé.',
      'x.conflict': 'Déjà traité.',
      'x.genericError': 'Une erreur est survenue.',
      'x.saving': 'Enregistrement…',
      'x.copied': 'Copié',
      'x.close': 'Fermer',
      'x.refresh': 'Actualiser',
      'x.ok': 'OK',
      'x.yes': 'Oui',
      'x.no': 'Non',
      'x.ackFailed': "Échec de l'envoi. Réessayez.",
      'x.translating': 'Traduction en cours…',
      'x.callTimeout': 'Sans réponse dans {s} s',
      'x.page': 'Page {p} / {n}',
      'x.total': '{n} résultats',
      'x.details': 'Fiche visite',
      'x.extend': 'Prolonger',
      'x.extendDays': 'Nombre de jours',
      'x.reopen': 'Rouvrir',
      'x.today': "Aujourd'hui",
      'x.dayOf': 'Jour {d}/{n}',
      'x.importWarn':
          "L'import met à jour les comptes existants par e-mail. Sans colonne role ou department_code, les personnes existantes repassent en « employé » sans service.",
      'x.importDone': '{created} créés, {updated} mis à jour sur {total}.',
      'x.errors': 'Erreurs',
      'x.rooms': 'Salles',
      'x.coming': 'Arrive dans {min} min',
      'x.forwarded': 'Renvoyé',
      'x.declined': 'Refusé',
      'x.ringing': 'Sonne',
      'x.answered': 'Répondu',
      'x.missed': 'Manqué',
      'x.unknown': 'Sans réponse',
      'x.emergencyActive': 'Mode secours actif',
      'x.open': 'Ouverte',
      'x.acknowledged': 'Prise en charge',
      'x.resolved': 'Résolue',
      'x.resolveNote': 'Note de résolution',
      'x.signature': 'Signature',
      'x.badgeExists': 'Ce badge existe déjà.',
      'x.idMethod': "Méthode d'identification",
      'x.rulesSigned': 'Consignes signées',
      'x.lang': 'Langue',
      'x.closedAt': 'Clôturée',
      'x.forever': 'Cette action est définitive.',
      'x.serverAt': 'Connecté à {host}',
      'x.keyHint': 'Indice',
      'x.from': 'Du',
      'x.to': 'Au',
      'x.endedBanner': "Fin d'alerte — vous pouvez reprendre vos activités.",
      'x.collapse': 'Réduire',
      'x.expand': 'Afficher les noms',
      'x.ringtone': 'Sonnerie des appels visiteurs',
      'x.ringtoneHint': "Choisissez le son qui retentit quand un visiteur vous appelle à l'accueil.",
      'x.rt.classic': 'Classique (GAAN)',
      'x.rt.chime': 'Carillon',
      'x.rt.soft': 'Douce',
      'x.rt.phone': 'Téléphone',
      'x.rt.beeps': 'Bips',
      'x.listen': 'Écouter',
      'x.stop': 'Arrêter',
      'x.me': 'moi',
      'x.err.DATE_PAST': 'La date est déjà passée.',
      'x.err.OUTSIDE_OPENING_HOURS': "L'heure de fin doit être entre {open} et {close}, heures d'ouverture du site.",
      'x.err.SITE_CLOSED': "Le site est fermé pour aujourd'hui : choisissez une autre date.",
      'x.err.INVALID_OPENING_HOURS': "L'heure d'ouverture doit être avant l'heure de fermeture.",
      'x.openingHint': "Site ouvert de {open} à {close}. Sans heure de fin, la visite se termine à {close}.",
      'x.openingTime': "Heure d'ouverture",
      'x.closingTime': 'Heure de fermeture',
      'x.closingHint': "L'heure de fermeture est aussi l'heure de fin par défaut des visites.",
      'x.hideSignature': 'Masquer la signature',
      'bg.serviceTitle': 'GAAN Secure est actif',
      'bg.serviceText': 'Appels visiteurs et alertes reçus même app fermée',
      'bg.callTitle': "Visiteur à l'accueil",
      'bg.emergencyTitle': 'ALERTE ÉVACUATION',
      'bg.assembly': 'Point de rassemblement : {point}',
      'bg.alertTitle': 'Alerte sécurité',
      'bg.card': 'Arrière-plan et notifications',
      'bg.cardHint': "Pour recevoir les appels et les alertes même quand l'app est fermée ou l'écran éteint.",
      'bg.notifications': 'Notifications',
      'bg.battery': 'Ne pas mettre en veille (batterie)',
      'bg.overlay': "Ouvrir l'app automatiquement (superposition)",
      'bg.fullScreen': 'Afficher sur écran verrouillé',
      'bg.granted': 'Autorisé',
      'bg.grant': 'Autoriser',
    },
    'en': {
      'x.server': 'Server',
      'x.serverHint': 'GAAN Secure server address',
      'x.retry': 'Retry',
      'x.offline': 'Lost connection to the server — reconnecting…',
      'x.networkError': 'Server unreachable. Check the connection.',
      'x.rateLimited': 'Too many requests, try again in a moment.',
      'x.forbidden': 'Access denied.',
      'x.conflict': 'Already handled.',
      'x.genericError': 'Something went wrong.',
      'x.saving': 'Saving…',
      'x.copied': 'Copied',
      'x.close': 'Close',
      'x.refresh': 'Refresh',
      'x.ok': 'OK',
      'x.yes': 'Yes',
      'x.no': 'No',
      'x.ackFailed': 'Sending failed. Try again.',
      'x.translating': 'Translating…',
      'x.callTimeout': 'No answer in {s} s',
      'x.page': 'Page {p} / {n}',
      'x.total': '{n} results',
      'x.details': 'Visit details',
      'x.extend': 'Extend',
      'x.extendDays': 'Number of days',
      'x.reopen': 'Reopen',
      'x.today': 'Today',
      'x.dayOf': 'Day {d}/{n}',
      'x.importWarn':
          'Import updates existing accounts by email. Without a role or department_code column, existing people are reset to "employee" with no department.',
      'x.importDone': '{created} created, {updated} updated out of {total}.',
      'x.errors': 'Errors',
      'x.rooms': 'Rooms',
      'x.coming': 'Coming in {min} min',
      'x.forwarded': 'Forwarded',
      'x.declined': 'Declined',
      'x.ringing': 'Ringing',
      'x.answered': 'Answered',
      'x.missed': 'Missed',
      'x.unknown': 'Not responded',
      'x.emergencyActive': 'Emergency active',
      'x.open': 'Open',
      'x.acknowledged': 'Taken',
      'x.resolved': 'Resolved',
      'x.resolveNote': 'Resolution note',
      'x.signature': 'Signature',
      'x.badgeExists': 'This badge already exists.',
      'x.idMethod': 'Identification method',
      'x.rulesSigned': 'Rules signed',
      'x.lang': 'Language',
      'x.closedAt': 'Closed',
      'x.forever': 'This cannot be undone.',
      'x.serverAt': 'Connected to {host}',
      'x.keyHint': 'Hint',
      'x.from': 'From',
      'x.to': 'To',
      'x.endedBanner': 'All clear — you can resume your activities.',
      'x.collapse': 'Collapse',
      'x.expand': 'Show labels',
      'x.ringtone': 'Visitor call ringtone',
      'x.ringtoneHint': 'Choose the sound played when a visitor calls you from reception.',
      'x.rt.classic': 'Classic (GAAN)',
      'x.rt.chime': 'Chime',
      'x.rt.soft': 'Soft',
      'x.rt.phone': 'Telephone',
      'x.rt.beeps': 'Beeps',
      'x.listen': 'Listen',
      'x.stop': 'Stop',
      'x.me': 'me',
      'x.err.DATE_PAST': 'This date has already passed.',
      'x.err.OUTSIDE_OPENING_HOURS': 'The end time must be between {open} and {close}, the site opening hours.',
      'x.err.SITE_CLOSED': 'The site is closed for today: pick another date.',
      'x.err.INVALID_OPENING_HOURS': 'The opening time must be before the closing time.',
      'x.openingHint': 'Site open from {open} to {close}. Without an end time, the visit ends at {close}.',
      'x.openingTime': 'Opening time',
      'x.closingTime': 'Closing time',
      'x.closingHint': 'The closing time is also the default end time of visits.',
      'x.hideSignature': 'Hide signature',
      'bg.serviceTitle': 'GAAN Secure is active',
      'bg.serviceText': 'Visitor calls and alerts received even when closed',
      'bg.callTitle': 'Visitor at reception',
      'bg.emergencyTitle': 'EVACUATION ALERT',
      'bg.assembly': 'Assembly point: {point}',
      'bg.alertTitle': 'Security alert',
      'bg.card': 'Background and notifications',
      'bg.cardHint': 'To receive calls and alerts even when the app is closed or the screen is off.',
      'bg.notifications': 'Notifications',
      'bg.battery': 'Never sleep (battery)',
      'bg.overlay': 'Open the app automatically (overlay)',
      'bg.fullScreen': 'Show on lock screen',
      'bg.granted': 'Allowed',
      'bg.grant': 'Allow',
    },
  };
}
