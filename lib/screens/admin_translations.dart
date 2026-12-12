import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';

class TranslationsScreen extends StatefulWidget {
  const TranslationsScreen({super.key});

  @override
  State<TranslationsScreen> createState() => _TranslationsScreenState();
}

class _TranslationsScreenState extends State<TranslationsScreen> {
  String? _lang;
  Map<String, String> _fr = {};
  Map<String, String>? _keys;
  String? _status, _origin;
  String _q = '';
  bool _loading = false;
  Object? _error;
  final Map<String, TextEditingController> _ctrls = {};
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    rootBundle.loadString('assets/i18n/fr.json').then((s) {
      if (mounted) setState(() => _fr = (jsonDecode(s) as Map).map((k, v) => MapEntry('$k', '$v')));
    });
  }

  Future<void> _load(String lang) async {
    setState(() {
      _lang = lang;
      _loading = true;
      _keys = null;
      _error = null;
    });
    try {
      final r = await context.api.dio.get('/i18n/$lang', options: Options(validateStatus: (s) => s != null && s < 400));
      final d = Map<String, dynamic>.from(r.data as Map);
      if (!mounted || _lang != lang) return;
      setState(() {
        _keys = (d['keys'] as Map? ?? {}).map((k, v) => MapEntry('$k', '$v'));
        _status = r.statusCode == 202 ? 'generating' : '${d['status'] ?? ''}';
        _origin = '${d['origin'] ?? ''}';
        _ctrls.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(String key) async {
    final v = _ctrls[key]!.text;
    setState(() => _saving.add(key));
    try {
      await context.api.put('/i18n/$_lang/${Uri.encodeComponent(key)}', {'value': v});
      _keys![key] = v;
      if (mounted) context.toast(context.t('profile.saved'));
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<void> _regenerate() async {
    if (!await confirmDialog(context, title: context.t('adm.i18n.regenerate'), message: _lang!.toUpperCase())) return;
    if (!mounted) return;
    try {
      await context.api.post('/i18n/$_lang/regenerate');
      if (mounted) _load(_lang!);
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.i18n;
    final langs = i18n.languages.where((l) => l.code != 'fr').toList();
    final builtin = _lang != null && I18n.builtins.contains(_lang);
    final keys = _fr.keys
        .where((k) => _q.isEmpty || k.contains(_q) || (_fr[k] ?? '').toLowerCase().contains(_q.toLowerCase()) || (_keys?[k] ?? '').toLowerCase().contains(_q.toLowerCase()))
        .toList();

    return PageScroll(children: [
      PageHeader(
        title: context.t('adm.i18n.title'),
        subtitle: context.t('adm.i18n.sub'),
        actions: [
          if (_lang != null && !builtin)
            OutlinedButton.icon(onPressed: _regenerate, icon: const Icon(Icons.auto_awesome_rounded), label: Text(context.t('adm.i18n.regenerate'))),
        ],
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final l in langs)
          ChoiceChip(
            label: Text('${l.nativeName} (${l.code})'),
            avatar: l.origin == 'builtin' ? null : const Icon(Icons.auto_awesome_rounded, size: 16),
            selected: _lang == l.code,
            onSelected: (_) => _load(l.code),
          ),
      ]),
      const SizedBox(height: 16),
      if (_lang == null)
        const SizedBox()
      else if (_loading)
        const Loading()
      else if (_error != null)
        ErrorBox(error: _error!, onRetry: () => _load(_lang!))
      else ...[
        if (builtin) _note(context.t('adm.i18n.builtin'), Icons.info_outline_rounded),
        if (_status == 'generating') _note(context.t('adm.i18n.generating'), Icons.hourglass_top_rounded),
        if (_origin == 'fallback' || _status == 'fallback') _note(context.t('adm.i18n.fallback'), Icons.warning_amber_rounded),
        TextField(
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: InputDecoration(hintText: context.t('common.search'), prefixIcon: const Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            for (final k in keys.take(400)) ...[
              _row(k, builtin),
              const Divider(),
            ],
          ]),
        ),
      ],
    ]);
  }

  Widget _note(String text, IconData icon) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Ocf.mint, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [Icon(icon, color: Ocf.deepGreen), const SizedBox(width: 10), Expanded(child: Text(text))]),
      );

  Widget _row(String k, bool builtin) {
    final ctrl = _ctrls.putIfAbsent(k, () => TextEditingController(text: _keys?[k] ?? ''));
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final key = Text(k, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: Ocf.muted));
    final src = Text(_fr[k] ?? '', style: const TextStyle(fontWeight: FontWeight.w600));
    final field = builtin
        ? Text(_keys?[k] ?? '—')
        : Row(children: [
            Expanded(child: TextField(controller: ctrl, maxLines: null, decoration: const InputDecoration(isDense: true))),
            IconButton(
              onPressed: _saving.contains(k) ? null : () => _save(k),
              icon: const Icon(Icons.save_rounded, color: Ocf.deepGreen),
            ),
          ]);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 200, child: key),
              const SizedBox(width: 12),
              Expanded(child: src),
              const SizedBox(width: 12),
              Expanded(child: field),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [key, const SizedBox(height: 4), src, const SizedBox(height: 6), field]),
    );
  }
}
