import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';

const visitStatuses = ['on_site', 'ending_soon', 'overdue', 'away', 'left', 'badge_not_returned', 'closed'];

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> with LiveReload {
  final _q = TextEditingController();
  Timer? _debounce;
  final Set<String> _status = {};
  String _sort = 'arrival';
  bool _asc = false;
  int _page = 1, _total = 0;
  static const _size = 50;
  List<Map<String, dynamic>>? _items;
  Object? _error;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void onLiveTick() => _load();

  Map<String, dynamic> get _filters => {
        'q': _q.text.trim(),
        'status': _status.toList(),
        'sort': '$_sort:${_asc ? 'asc' : 'desc'}',
      };

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(
          await context.api.get('/visits', {..._filters, 'page': _page, 'page_size': _size}) as Map);
      if (mounted) {
        setState(() {
        _items = (r['items'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _total = (r['total'] as num?)?.toInt() ?? 0;
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _reload() {
    _page = 1;
    _load();
  }

  void _setSort(String s) {
    setState(() {
      if (_sort == s) {
        _asc = !_asc;
      } else {
        _sort = s;
        _asc = s == 'name';
      }
    });
    _reload();
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final bytes = await context.api.bytes('/visits/export.csv', _filters);
      final name = 'journal_${isoDay(DateTime.now())}.csv';
      await shareBytes(bytes, name, 'text/csv');
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = context.isPhone;
    final pages = (_total / _size).ceil().clamp(1, 99999);
    return PageScroll(onRefresh: _load, children: [
      PageHeader(
        title: context.t('sec.journalTitle'),
        actions: [
          OutlinedButton.icon(
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_rounded),
            label: Text(context.t('sec.export')),
          ),
        ],
      ),
      TextField(
        controller: _q,
        onChanged: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 300), _reload);
          setState(() {});
        },
        decoration: InputDecoration(
          hintText: context.t('sec.search'),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _q.text.isEmpty
              ? null
              : IconButton(onPressed: () { _q.clear(); _reload(); setState(() {}); }, icon: const Icon(Icons.close_rounded)),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilterChip(
          label: Text(context.t('sec.allStatuses')),
          selected: _status.isEmpty,
          onSelected: (_) {
            setState(() => _status.clear());
            _reload();
          },
        ),
        for (final s in visitStatuses)
          FilterChip(
            label: Text(context.t('vstatus.$s')),
            selected: _status.contains(s),
            onSelected: (v) {
              setState(() => v ? _status.add(s) : _status.remove(s));
              _reload();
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
                : _items!.isEmpty
                    ? EmptyState(context.t('sec.noResults'))
                    : phone
                        ? _list()
                        : _table(),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Text(context.t('x.total', {'n': _total}), style: const TextStyle(color: Ocf.muted)),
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

  Widget _list() => Column(children: [
        for (final v in _items!) ...[
          ListTile(
            onTap: () => openVisitDetail(context, '${v['id']}', onChanged: _load),
            title: Text(fullName(v['first_name'], v['last_name']), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text([
              fmtDateTime(v['last_arrival_at']),
              if (v['host'] is Map) '→ ${fullName(v['host']['first_name'], v['host']['last_name'])}',
              if (v['badge_number'] != null) '#${v['badge_number']}',
            ].join(' · ')),
            trailing: visitPill(context, v['status'] as String?),
          ),
          if (v != _items!.last) const Divider(),
        ],
      ]);

  Widget _table() {
    int? sortIndex = switch (_sort) { 'arrival' => 0, 'departure' => 1, 'name' => 2, 'end' => 5, _ => null };
    DataColumn col(String key, [String? sort]) => DataColumn(
          label: Text(context.t(key), style: const TextStyle(fontWeight: FontWeight.w800)),
          onSort: sort == null ? null : (_, __) => _setSort(sort),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        showCheckboxColumn: false,
        sortColumnIndex: sortIndex,
        sortAscending: _asc,
        headingRowHeight: 48,
        dataRowMinHeight: 56,
        dataRowMaxHeight: 68,
        columns: [
          col('col.arrival', 'arrival'),
          col('col.departure', 'departure'),
          col('col.visitor', 'name'),
          col('col.host'),
          col('col.badge'),
          col('col.endAt', 'end'),
          col('col.status'),
        ],
        rows: [
          for (final v in _items!)
            DataRow(
              onSelectChanged: (_) => openVisitDetail(context, '${v['id']}', onChanged: _load),
              cells: [
                DataCell(Text(fmtDateTime(v['last_arrival_at']))),
                DataCell(Text(v['on_site'] == true ? '—' : fmtTime(v['last_departure_at']))),
                DataCell(_two(fullName(v['first_name'], v['last_name']), '${v['company'] ?? ''}')),
                DataCell(_two(
                  v['host'] is Map ? fullName(v['host']['first_name'], v['host']['last_name']) : '—',
                  v['department'] is Map ? '${v['department']['name'] ?? ''}' : '${v['department'] ?? ''}',
                )),
                DataCell(Text('${v['badge_number'] ?? '—'}')),
                DataCell(Text(fmtDateTime(v['expected_end_at']))),
                DataCell(visitPill(context, v['status'] as String?)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _two(String a, String b) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a, style: const TextStyle(fontWeight: FontWeight.w700)),
        if (b.isNotEmpty && b != 'null') Text(b, style: const TextStyle(color: Ocf.muted, fontSize: 12.5)),
      ]);
}

/// Écrit des octets dans un fichier temporaire et ouvre la feuille de partage.
Future<void> shareBytes(Uint8List bytes, String name, String mime) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: mime)], title: name));
}

Future<void> openVisitDetail(BuildContext context, String id, {VoidCallback? onChanged}) async {
  final changed = await showDetailPanel<bool>(context, (_) => VisitDetail(id: id));
  if (changed == true) onChanged?.call();
}

class VisitDetail extends StatefulWidget {
  const VisitDetail({super.key, required this.id});
  final String id;

  @override
  State<VisitDetail> createState() => _VisitDetailState();
}

class _VisitDetailState extends State<VisitDetail> {
  Map<String, dynamic>? _v;
  Object? _error;
  Uint8List? _signature;
  bool _loadingSig = false, _loadingPdf = false, _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await context.api.get('/visits/${widget.id}');
      if (mounted) {
        setState(() {
        _v = Map<String, dynamic>.from(d as Map);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadSignature() async {
    setState(() => _loadingSig = true);
    try {
      final b = await context.api.bytes('/visits/${widget.id}/signature.png');
      if (mounted) setState(() => _signature = b);
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _loadingSig = false);
    }
  }

  Future<void> _pdf() async {
    setState(() => _loadingPdf = true);
    try {
      final b = await context.api.bytes('/visits/${widget.id}/document.pdf');
      final v = _v!;
      await shareBytes(b, 'visite_${v['last_name'] ?? widget.id}.pdf', 'application/pdf');
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _loadingPdf = false);
    }
  }

  Future<void> _close() async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _CloseDialog());
    if (r == null || !mounted) return;
    try {
      final d = await context.api.post('/visits/${widget.id}/close', r);
      if (mounted) {
        setState(() {
        _v = Map<String, dynamic>.from(d as Map);
        _changed = true;
      });
      }
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: Ocf.bg,
        appBar: AppBar(
          title: Text(context.t('x.details')),
          leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop(_changed)),
        ),
        body: _error != null && v == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : v == null
                ? const Loading()
                : ListView(padding: const EdgeInsets.all(20), children: _content(v)),
      ),
    );
  }

  List<Widget> _content(Map<String, dynamic> v) {
    final closed = v['closed_at'] != null;
    final timeline = ((v['timeline'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final calls = ((v['calls'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return [
      Row(children: [
        Avatar(first: '${v['first_name'] ?? ''}', last: '${v['last_name'] ?? ''}', size: 56, dark: true),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fullName(v['first_name'], v['last_name']), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            if ('${v['company'] ?? ''}'.isNotEmpty) Text('${v['company']}', style: const TextStyle(color: Ocf.muted)),
          ]),
        ),
        visitPill(context, v['status'] as String?),
      ]),
      const SizedBox(height: 18),
      AppCard(
        child: Column(children: [
          InfoRow(context.t('col.host'), v['host'] is Map ? fullName(v['host']['first_name'], v['host']['last_name']) : ''),
          InfoRow(context.t('col.service'), v['department'] is Map ? '${v['department']['name'] ?? ''}' : '${v['department'] ?? ''}'),
          InfoRow(context.t('col.badge'), '${v['badge_number'] ?? ''}${v['badge_returned'] == true ? ' ✓ ${context.t('sec.badgeReturned')}' : ''}'),
          InfoRow(context.t('announce.date'), fmtDateOnly(v['start_date'])),
          InfoRow(context.t('announce.days'), '${v['days'] ?? 1}'),
          InfoRow(context.t('col.arrival'), fmtDateTime(v['last_arrival_at'])),
          InfoRow(context.t('col.departure'), fmtDateTime(v['last_departure_at'])),
          InfoRow(context.t('col.endAt'), fmtDateTime(v['expected_end_at'])),
          InfoRow(context.t('x.lang'), '${v['language'] ?? ''}'.toUpperCase()),
          InfoRow(context.t('x.idMethod'), '${v['id_method'] ?? ''}'),
          InfoRow(context.t('x.rulesSigned'), fmtDateTime(v['rules_signed_at'])),
          if (closed) InfoRow(context.t('x.closedAt'), fmtDateTime(v['closed_at'])),
        ]),
      ),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (v['has_signature'] == true)
          OutlinedButton.icon(
            // Chaque affichage est audité : on recharge à chaque fois, sans cache.
            onPressed: _loadingSig ? null : (_signature == null ? _loadSignature : () => setState(() => _signature = null)),
            icon: Icon(_signature == null ? Icons.draw_rounded : Icons.visibility_off_rounded),
            label: Text(context.t(_signature == null ? 'sec.signature' : 'x.hideSignature')),
          ),
        OutlinedButton.icon(
          onPressed: _loadingPdf ? null : _pdf,
          icon: _loadingPdf
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.picture_as_pdf_rounded),
          label: Text(context.t('sec.downloadDocument')),
        ),
        if (!closed)
          FilledButton.icon(onPressed: _close, icon: const Icon(Icons.task_alt_rounded), label: Text(context.t('sec.close'))),
      ]),
      if (_signature != null) ...[
        const SizedBox(height: 14),
        AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(context.t('x.signature')),
          Image.memory(_signature!, height: 160, fit: BoxFit.contain),
        ])),
      ],
      const SizedBox(height: 14),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(context.t('sec.timeline')),
          if (timeline.isEmpty) Text(context.t('common.none')),
          for (final e in timeline)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Icon(
                  '${e['type']}'.contains('depart') || '${e['type']}'.contains('exit') ? Icons.logout_rounded : Icons.login_rounded,
                  size: 18,
                  color: Ocf.deepGreen,
                ),
                const SizedBox(width: 10),
                SizedBox(width: 130, child: Text(fmtDateTime(e['at']), style: const TextStyle(fontWeight: FontWeight.w600))),
                Expanded(child: Text('${e['type'] ?? ''}${e['source'] != null ? ' · ${e['source']}' : ''}', style: const TextStyle(color: Ocf.muted))),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardTitle(context.t('sec.calls')),
          if (calls.isEmpty) Text(context.t('common.none')),
          for (final c in calls)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                const Icon(Icons.call_rounded, size: 18, color: Ocf.muted),
                const SizedBox(width: 10),
                SizedBox(width: 130, child: Text(fmtDateTime(c['started_at'] ?? c['created_at']), style: const TextStyle(fontWeight: FontWeight.w600))),
                Expanded(child: Text(_callLabel(c), style: const TextStyle(color: Ocf.muted))),
              ]),
            ),
        ]),
      ),
    ];
  }

  String _callLabel(Map<String, dynamic> c) {
    final s = '${c['status'] ?? ''}';
    final label = switch (s) {
      'ringing' => context.t('x.ringing'),
      'accepted' || 'answered' => c['eta_minutes'] != null ? context.t('x.coming', {'min': c['eta_minutes']}) : context.t('x.answered'),
      'come_up' => context.t('call.comeUp'),
      'declined' => context.t('x.declined'),
      'forwarded' => context.t('x.forwarded'),
      'missed' => context.t('x.missed'),
      _ => s,
    };
    if (c['come_up'] == true && s != 'come_up') return '$label · ${context.t('call.comeUp')}';
    final to = c['forward_to'] ?? c['forwarded_to'];
    return to != null ? '$label → $to' : label;
  }
}

class _CloseDialog extends StatefulWidget {
  const _CloseDialog();

  @override
  State<_CloseDialog> createState() => _CloseDialogState();
}

class _CloseDialogState extends State<_CloseDialog> {
  bool _returned = true;
  final _reason = TextEditingController();

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.t('sec.close')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _returned,
              onChanged: (v) => setState(() => _returned = v ?? false),
              title: Text(context.t('sec.badgeReturned')),
            ),
            const SizedBox(height: 8),
            TextField(controller: _reason, maxLines: 2, decoration: InputDecoration(labelText: context.t('sec.reason'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('sec.cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'badge_returned': _returned,
              if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
            }),
            child: Text(context.t('sec.confirm')),
          ),
        ],
      );
}
