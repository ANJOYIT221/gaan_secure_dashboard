import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final _action = TextEditingController();
  String? _actorKind;
  int _page = 1, _total = 0;
  static const _size = 50;
  List<Map<String, dynamic>>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await context.api.get('/admin/audit-log', {
        'action': _action.text.trim(),
        'actor_kind': _actorKind,
        'page': _page,
        'page_size': _size,
      }) as Map);
      if (mounted) {
        setState(() {
        _items = ((r['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _total = (r['total'] as num?)?.toInt() ?? 0;
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _filter() {
    _page = 1;
    _load();
  }

  String _actor(Map<String, dynamic> e) {
    final a = e['actor'];
    if (a is Map) return fullName(a['firstName'] ?? a['first_name'] ?? a['name'], a['lastName'] ?? a['last_name']);
    if (a is String) return a;
    return '${e['actorKind'] ?? ''} ${e['actorId'] ?? ''}'.trim();
  }

  @override
  Widget build(BuildContext context) {
    final pages = (_total / _size).ceil().clamp(1, 99999);
    return PageScroll(onRefresh: _load, children: [
      PageHeader(title: context.t('adm.audit.title'), subtitle: context.t('adm.audit.sub')),
      Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: 280,
          child: TextField(
            controller: _action,
            onSubmitted: (_) => _filter(),
            decoration: InputDecoration(labelText: context.t('adm.audit.action'), prefixIcon: const Icon(Icons.filter_alt_rounded)),
          ),
        ),
        SizedBox(
          width: 220,
          child: DropdownButtonFormField<String?>(
            value: _actorKind,
            decoration: InputDecoration(labelText: context.t('adm.audit.actor')),
            items: [
              DropdownMenuItem(value: null, child: Text(context.t('adm.audit.allActors'))),
              for (final k in ['employee', 'kiosk', 'integration', 'system']) DropdownMenuItem(value: k, child: Text(k)),
            ],
            onChanged: (v) {
              setState(() => _actorKind = v);
              _filter();
            },
          ),
        ),
        FilledButton(onPressed: _filter, child: Text(context.t('adm.audit.filter'))),
      ]),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : _items!.isEmpty
                    ? EmptyState(context.t('adm.audit.none'), icon: Icons.receipt_long_rounded)
                    : Column(children: [
                        for (final e in _items!) ...[
                          ExpansionTile(
                            shape: const Border(),
                            leading: const Icon(Icons.receipt_long_rounded, color: Ocf.deepGreen),
                            title: Text('${e['action']}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace', fontSize: 14)),
                            subtitle: Text([
                              fmtDateTime(e['at']),
                              _actor(e),
                              if (e['targetType'] != null) '${e['targetType']} ${e['targetId'] ?? ''}',
                              if (e['ip'] != null) '${e['ip']}',
                            ].where((s) => s.trim().isNotEmpty).join(' · ')),
                            children: [
                              if (e['data'] != null)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(color: Ocf.bg, borderRadius: BorderRadius.circular(12)),
                                  child: SelectableText(const JsonEncoder.withIndent('  ').convert(e['data']),
                                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
                                ),
                            ],
                          ),
                          if (e != _items!.last) const Divider(),
                        ],
                      ]),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Text('$_total ${context.t('adm.audit.entries')}', style: const TextStyle(color: Ocf.muted)),
          const Spacer(),
          Text(context.t('x.page', {'p': _page, 'n': pages}), style: const TextStyle(color: Ocf.muted)),
          const SizedBox(width: 12),
          OutlinedButton(onPressed: _page > 1 ? () { setState(() => _page--); _load(); } : null, child: Text(context.t('sec.prev'))),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _page < pages ? () { setState(() => _page++); _load(); } : null, child: Text(context.t('sec.next'))),
        ]),
      ),
    ]);
  }
}
