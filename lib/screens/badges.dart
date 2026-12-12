import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../ui/widgets.dart';

const badgeStatuses = ['available', 'on_site', 'away', 'not_returned', 'lost', 'disabled'];

class BadgesScreen extends StatefulWidget {
  const BadgesScreen({super.key});

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> with LiveReload {
  String? _status;
  String _q = '';
  List<Map<String, dynamic>>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onLiveTick() => _load();

  Future<void> _load() async {
    try {
      final r = await context.api.get('/badges', {'status': _status});
      final list = (r is Map ? r['items'] : r) as List? ?? [];
      if (mounted) {
        setState(() {
        _items = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _create() async {
    final n = await promptDialog(context, title: context.t('sec.badges.new'), label: context.t('col.number'), required: true);
    if (n == null || n.isEmpty || !mounted) return;
    try {
      await context.api.post('/badges', {'number': n});
      _load();
    } catch (e) {
      if (!mounted) return;
      Api.status(e) == 409 ? context.toast(context.t('x.badgeExists'), error: true) : context.toastError(e);
    }
  }

  Future<void> _open(String number) async {
    final changed = await showDetailPanel<bool>(context, (_) => _BadgeDetail(number: number));
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthController>().isAdmin;
    final items = (_items ?? [])
        .where((b) => _q.isEmpty || '${b['number']} ${b['holder_name'] ?? ''}'.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    return PageScroll(onRefresh: _load, children: [
      PageHeader(
        title: context.t('sec.badgesTitle'),
        actions: [
          if (isAdmin) FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded), label: Text(context.t('sec.badges.new'))),
        ],
      ),
      TextField(
        onChanged: (v) => setState(() => _q = v.trim()),
        decoration: InputDecoration(hintText: context.t('common.search'), prefixIcon: const Icon(Icons.search_rounded)),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ChoiceChip(
          label: Text(context.t('sec.allStatuses')),
          selected: _status == null,
          onSelected: (_) {
            setState(() => _status = null);
            _load();
          },
        ),
        for (final s in badgeStatuses)
          ChoiceChip(
            label: Text(context.t('bstatus.$s')),
            selected: _status == s,
            onSelected: (_) {
              setState(() => _status = s);
              _load();
            },
          ),
      ]),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : items.isEmpty
                    ? EmptyState(context.t('common.none'), icon: Icons.badge_outlined)
                    : Column(children: [
                        for (final b in items) ...[
                          ListTile(
                            onTap: () => _open('${b['number']}'),
                            leading: Container(
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: Ocf.mint, borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.badge_rounded, color: Ocf.deepGreen),
                            ),
                            title: Text('${b['number']}', style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                            subtitle: Text([
                              if ('${b['holder_name'] ?? ''}'.isNotEmpty) '${b['holder_name']}',
                              if ('${b['holder_company'] ?? ''}'.isNotEmpty) '${b['holder_company']}',
                              if (b['since'] != null) '${context.t('sec.since')} ${fmtDateTime(b['since'])}',
                            ].join(' · ')),
                            trailing: badgePill(context, b['status'] as String?),
                          ),
                          if (b != items.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
    ]);
  }
}

class _BadgeDetail extends StatefulWidget {
  const _BadgeDetail({required this.number});
  final String number;

  @override
  State<_BadgeDetail> createState() => _BadgeDetailState();
}

class _BadgeDetailState extends State<_BadgeDetail> {
  Map<String, dynamic>? _b;
  Object? _error;
  bool _busy = false, _changed = false;
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await context.api.get('/badges/${Uri.encodeComponent(widget.number)}') as Map);
      if (mounted) {
        setState(() {
        _b = d;
        _note.text = '${d['note'] ?? ''}';
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _patch(Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      await context.api.patch('/badges/${Uri.encodeComponent(widget.number)}', body);
      _changed = true;
      await _load();
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDialog(context,
        title: context.t('adm.delete'),
        message: context.t('sec.badges.deleteConfirm', {'number': widget.number}),
        confirm: context.t('adm.delete'),
        danger: true);
    if (!ok || !mounted) return;
    try {
      await context.api.delete('/badges/${Uri.encodeComponent(widget.number)}');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    final isAdmin = context.watch<AuthController>().isAdmin;
    final state = '${b?['state'] ?? ''}';
    final history = ((b?['history'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: Ocf.bg,
        appBar: AppBar(
          title: Text('${context.t('col.badge')} ${widget.number}'),
          leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop(_changed)),
        ),
        body: _error != null && b == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : b == null
                ? const Loading()
                : ListView(padding: const EdgeInsets.all(20), children: [
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${b['number']}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                          badgePill(context, b['status'] as String?),
                        ]),
                        const SizedBox(height: 10),
                        InfoRow(context.t('sec.holder'), [b['holder_name'], b['holder_company']].where((e) => e != null && '$e'.isNotEmpty).join(' · ')),
                        InfoRow(context.t('sec.since'), fmtDateTime(b['since'])),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (state != 'lost')
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _patch({'state': 'lost'}),
                          icon: const Icon(Icons.search_off_rounded, color: Ocf.danger),
                          label: Text(context.t('sec.declareLost')),
                        ),
                      if (state != 'disabled')
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _patch({'state': 'disabled'}),
                          icon: const Icon(Icons.block_rounded),
                          label: Text(context.t('sec.disable')),
                        ),
                      if (state != 'active')
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _patch({'state': 'active'}),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: Text(context.t('sec.reactivate')),
                        ),
                      if (isAdmin && state == 'disabled')
                        FilledButton.icon(
                          style: dangerStyle(),
                          onPressed: _busy ? null : _delete,
                          icon: const Icon(Icons.delete_rounded),
                          label: Text(context.t('adm.delete')),
                        ),
                    ]),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        TextField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: context.t('sec.badges.note'))),
                        const SizedBox(height: 10),
                        FilledButton(onPressed: _busy ? null : () => _patch({'note': _note.text.trim()}), child: Text(context.t('adm.save'))),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        CardTitle(context.t('sec.history'), count: history.length),
                        if (history.isEmpty) Text(context.t('common.none')),
                        for (final h in history)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.person_rounded, color: Ocf.muted),
                            title: Text(fullName(h['first_name'], h['last_name'])),
                            subtitle: Text([
                              if ('${h['company'] ?? ''}'.isNotEmpty) '${h['company']}',
                              '${fmtDateTime(h['last_arrival_at'])} → ${fmtDateTime(h['last_departure_at'] ?? h['closed_at'])}',
                            ].join(' · ')),
                            trailing: visitPill(context, _histStatus(h)),
                          ),
                      ]),
                    ),
                  ]),
      ),
    );
  }
}

/// Statut d'une visite de l'historique, comme sur le web.
String _histStatus(Map<String, dynamic> h) {
  if (h['closed_at'] != null) return h['badge_returned'] == true ? 'closed' : 'badge_not_returned';
  return h['on_site'] == true ? 'on_site' : 'away';
}
