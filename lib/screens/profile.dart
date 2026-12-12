import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/background.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../state/live.dart';
import '../state/sound.dart';
import '../ui/login.dart';
import '../ui/widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _mobile = TextEditingController();
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = context.read<AuthController>().profile;
    _mobile.text = (p?['mobilePhone'] ?? '') as String;
    context.read<AuthController>().loadProfile().then((_) {
      if (mounted) _mobile.text = (context.read<AuthController>().profile?['mobilePhone'] ?? '') as String;
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _patch(Map<String, dynamic> body, {bool toast = true}) async {
    setState(() => _saving = true);
    try {
      await context.read<AuthController>().updateMe(body);
      if (toast && mounted) context.toast(context.t('profile.saved'));
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (q.trim().length < 2) {
        setState(() => _results = []);
        return;
      }
      final api = context.api;
      final me = context.read<AuthController>().userId;
      try {
        final r = await api.get('/directory/employees', {'q': q.trim()});
        final list = ((r is Map ? r['items'] : r) as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((e) => e['id'] != me)
            .toList();
        if (mounted) setState(() => _results = list);
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final p = auth.profile ?? {};
    final dept = p['department'] is Map ? p['department']['name'] : null;
    final deputy = p['deputy'] is Map ? Map<String, dynamic>.from(p['deputy'] as Map) : null;
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final identity = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(first: auth.firstName, last: auth.lastName, size: 64, dark: true),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fullName(auth.firstName, auth.lastName), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              StatusPill(context.t('role.${auth.role}'), PillTone.mint),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        CardTitle(context.t('profile.identity')),
        InfoRow(context.t('profile.email'), '${p['email'] ?? ''}'),
        InfoRow(context.t('profile.jobTitle'), '${p['jobTitle'] ?? ''}'),
        InfoRow(context.t('profile.department'), '${dept ?? ''}'),
        InfoRow(context.t('profile.phoneExt'), '${p['phoneExt'] ?? ''}'),
        const SizedBox(height: 8),
        Text(context.t('x.serverAt', {'host': Uri.tryParse(AppConfig.origin)?.host ?? AppConfig.origin}),
            style: const TextStyle(color: Ocf.muted, fontSize: 12)),
      ]),
    );

    final settings = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(context.t('profile.availability')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in ['available', 'meeting', 'away'])
            ChoiceChip(
              avatar: Icon(Icons.circle, size: 12, color: availabilityColor(v)),
              label: Text(context.t('availability.$v')),
              selected: auth.availability == v,
              showCheckmark: false,
              onSelected: _saving ? null : (_) => _patch({'availability': v}, toast: false),
            ),
        ]),
        const SizedBox(height: 24),
        CardTitle(context.t('profile.mobilePhone')),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _mobile,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: context.t('profile.mobilePhone'), prefixIcon: const Icon(Icons.phone_iphone_rounded)),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _saving
                ? null
                : () => _patch({'mobilePhone': _mobile.text.trim().isEmpty ? null : _mobile.text.trim()}),
            child: Text(context.t('profile.save')),
          ),
        ]),
        const SizedBox(height: 24),
        CardTitle(context.t('profile.deputy')),
        if (deputy != null)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Ocf.mint, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Avatar(first: '${deputy['firstName'] ?? ''}', last: '${deputy['lastName'] ?? ''}', size: 36),
              const SizedBox(width: 10),
              Expanded(child: Text(fullName(deputy['firstName'], deputy['lastName']), style: const TextStyle(fontWeight: FontWeight.w700))),
              IconButton(
                tooltip: context.t('profile.deputyNone'),
                onPressed: _saving ? null : () => _patch({'deputyId': null}),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
          )
        else
          Text(context.t('profile.deputyNone'), style: const TextStyle(color: Ocf.muted)),
        const SizedBox(height: 10),
        TextField(
          controller: _search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            labelText: context.t('profile.deputySearch'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _search.clear();
                      setState(() => _results = []);
                    },
                    icon: const Icon(Icons.close_rounded)),
          ),
        ),
        for (final e in _results)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Avatar(first: '${e['firstName'] ?? ''}', last: '${e['lastName'] ?? ''}', size: 36),
            title: Text(fullName(e['firstName'], e['lastName'])),
            subtitle: Text([
              if ('${e['jobTitle'] ?? ''}'.isNotEmpty) '${e['jobTitle']}',
              if (e['department'] is Map) '${e['department']['name']}' else if (e['department'] is String) '${e['department']}',
            ].join(' · ')),
            onTap: () {
              _search.clear();
              setState(() => _results = []);
              _patch({'deputyId': e['id']});
            },
          ),
        const SizedBox(height: 24),
        CardTitle(context.t('profile.language')),
        Row(children: [
          LanguageMenu(onSelected: (c) => auth.setLanguage(c)),
        ]),
      ]),
    );

    final ringtoneCard = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('x.ringtone')),
        Text(context.t('x.ringtoneHint'), style: const TextStyle(color: Ocf.muted)),
        const SizedBox(height: 10),
        const RingtonePicker(),
      ]),
    );

    return PageScroll(children: [
      PageHeader(title: context.t('profile.title')),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: identity),
          const SizedBox(width: 20),
          Expanded(child: Column(children: [settings, const SizedBox(height: 20), ringtoneCard, if (Background.supported) ...[const SizedBox(height: 20), const BackgroundCard()]])),
        ])
      else ...[
        identity,
        const SizedBox(height: 16),
        settings,
        const SizedBox(height: 16),
        ringtoneCard,
        if (Background.supported) ...[const SizedBox(height: 20), const BackgroundCard()],
      ],
      const SizedBox(height: 20),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: () => auth.logout(),
          icon: const Icon(Icons.logout_rounded, color: Ocf.danger),
          label: Text(context.t('nav.logout')),
        ),
      ),
    ]);
  }
}

/// Liste des sonneries : on choisit d'un tap, on écoute avec le bouton ▶.
class RingtonePicker extends StatefulWidget {
  const RingtonePicker({super.key});

  @override
  State<RingtonePicker> createState() => _RingtonePickerState();
}

class _RingtonePickerState extends State<RingtonePicker> {
  String? _playing;

  SoundService get _sound => context.read<LiveController>().sound;

  Future<void> _listen(String id) async {
    if (_playing == id) {
      await _sound.stopPreview();
      setState(() => _playing = null);
      return;
    }
    setState(() => _playing = id);
    await _sound.preview(id);
    if (mounted && _playing == id) setState(() => _playing = null);
  }

  Future<void> _choose(String id) async {
    await _sound.setRingtone(id);
    if (!mounted) return;
    setState(() {});
    _listen(id);
  }

  @override
  void dispose() {
    _sound.stopPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _sound.ringtone.id;
    return Column(children: [
      for (final r in SoundService.ringtones)
        Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: r.id == current ? Ocf.mint : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: r.id == current ? Ocf.deepGreen : Ocf.line, width: r.id == current ? 1.5 : 1),
          ),
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onTap: () => _choose(r.id),
            leading: Icon(
              r.id == current ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: r.id == current ? Ocf.deepGreen : Ocf.muted,
            ),
            title: Text(context.t(r.labelKey),
                style: TextStyle(fontWeight: r.id == current ? FontWeight.w700 : FontWeight.w500)),
            trailing: IconButton.filledTonal(
              tooltip: context.t(_playing == r.id ? 'x.stop' : 'x.listen'),
              onPressed: () => _listen(r.id),
              icon: Icon(_playing == r.id ? Icons.stop_rounded : Icons.play_arrow_rounded),
            ),
          ),
        ),
    ]);
  }
}

/// Autorisations Android nécessaires pour recevoir appels et alertes app fermée.
class BackgroundCard extends StatefulWidget {
  const BackgroundCard({super.key});

  @override
  State<BackgroundCard> createState() => _BackgroundCardState();
}

class _BackgroundCardState extends State<BackgroundCard> with WidgetsBindingObserver {
  Map<String, bool> _s = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Retour des réglages Android : on relit l'état.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await Background.status();
    if (mounted) setState(() => _s = s);
  }

  Widget _row(String key, String label, Future<void> Function() grant) {
    final ok = _s[key] ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? Ocf.deepGreen : Ocf.danger),
        const SizedBox(width: 12),
        Expanded(child: Text(context.t(label))),
        if (ok)
          Text(context.t('bg.granted'), style: const TextStyle(color: Ocf.muted))
        else
          OutlinedButton(
            onPressed: () async {
              await grant();
              Future<void>.delayed(const Duration(seconds: 1), _refresh);
            },
            child: Text(context.t('bg.grant')),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(context.t('bg.card')),
          Text(context.t('bg.cardHint'), style: const TextStyle(color: Ocf.muted)),
          const SizedBox(height: 10),
          _row('notifications', 'bg.notifications', Background.requestNotifications),
          _row('battery', 'bg.battery', Background.openBattery),
          _row('overlay', 'bg.overlay', Background.openOverlay),
          _row('fullScreen', 'bg.fullScreen', Background.openFullScreen),
        ]),
      );
}
