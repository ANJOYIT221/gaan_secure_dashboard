import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';

class MyVisitsScreen extends StatefulWidget {
  const MyVisitsScreen({super.key});

  @override
  State<MyVisitsScreen> createState() => _MyVisitsScreenState();
}

class _MyVisitsScreenState extends State<MyVisitsScreen> with LiveReload {
  int _tab = 0;
  List<Map<String, dynamic>>? _items;
  int _page = 1, _total = 0;
  static const _size = 50;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onLiveTick() {
    if (_tab == 0) _load();
  }

  Future<void> _load() async {
    final tab = _tab;
    try {
      final r = await context.api.get('/me/visits', {
        'scope': tab == 0 ? 'today' : 'history',
        if (tab == 1) ...{'page': _page, 'page_size': _size},
      });
      final list = ((r is Map ? r['items'] : r) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted && tab == _tab) {
        setState(() {
        _items = list;
        _total = r is Map ? ((r['total'] as num?)?.toInt() ?? list.length) : list.length;
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _switch(int t) {
    setState(() {
      _tab = t;
      _page = 1;
      _items = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final pages = (_total / _size).ceil().clamp(1, 9999);
    return PageScroll(onRefresh: _load, children: [
      PageHeader(title: context.t('nav.myVisits')),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 0, label: Text(context.t('myvisits.today')), icon: const Icon(Icons.today_rounded)),
            ButtonSegment(value: 1, label: Text(context.t('myvisits.history')), icon: const Icon(Icons.history_rounded)),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => _switch(s.first),
        ),
      ),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : _items!.isEmpty
                    ? EmptyState(context.t('myvisits.none'))
                    : Column(children: [
                        for (final v in _items!) ...[
                          ListTile(
                            leading: Avatar(first: '${v['first_name'] ?? ''}', last: '${v['last_name'] ?? ''}'),
                            title: Text(fullName(v['first_name'], v['last_name']),
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text([
                              if ('${v['company'] ?? ''}'.isNotEmpty) '${v['company']}',
                              '${context.t('col.arrival')} ${fmtDateTime(v['last_arrival_at'])}',
                              if (v['last_departure_at'] != null) '${context.t('col.departure')} ${fmtTime(v['last_departure_at'])}',
                              if (v['badge_number'] != null) '${context.t('col.badge')} ${v['badge_number']}',
                            ].join(' · ')),
                            trailing: visitPill(context, v['status'] as String?),
                          ),
                          if (v != _items!.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
      if (_tab == 1 && _total > _size)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(context.t('x.page', {'p': _page, 'n': pages}), style: const TextStyle(color: Ocf.muted)),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: _page > 1 ? () { setState(() => _page--); _load(); } : null,
              child: Text(context.t('sec.prev')),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _page < pages ? () { setState(() => _page++); _load(); } : null,
              child: Text(context.t('sec.next')),
            ),
          ]),
        ),
    ]);
  }
}
