import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../ui/widgets.dart';
import 'announce.dart';

class MyDayScreen extends StatefulWidget {
  const MyDayScreen({super.key});

  @override
  State<MyDayScreen> createState() => _MyDayScreenState();
}

class _MyDayScreenState extends State<MyDayScreen> with LiveReload {
  List<Map<String, dynamic>>? _visits, _expected;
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
      final api = context.api;
      final res = await Future.wait([
        api.get('/me/visits', {'scope': 'today'}),
        api.get('/expected-visitors', {'date': isoDay(DateTime.now())}),
      ]);
      List<Map<String, dynamic>> items(dynamic r) =>
          ((r is Map ? r['items'] : r) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted) {
        setState(() {
        _visits = items(res[0]);
        _expected = items(res[1]);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final availability = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(context.t('profile.availability')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in ['available', 'meeting', 'away'])
            ChoiceChip(
              avatar: Icon(Icons.circle, size: 12, color: availabilityColor(v)),
              label: Text(context.t('availability.$v')),
              selected: auth.availability == v,
              showCheckmark: false,
              onSelected: (_) async {
                try {
                  await auth.updateMe({'availability': v});
                } catch (e) {
                  if (context.mounted) context.toastError(e);
                }
              },
            ),
        ]),
        const SizedBox(height: 16),
        InfoRow(
          context.t('profile.deputy'),
          auth.profile?['deputy'] is Map
              ? fullName(auth.profile!['deputy']['firstName'], auth.profile!['deputy']['lastName'])
              : context.t('profile.deputyNone'),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: BrandButton(
            label: context.t('nav.announce'),
            icon: Icons.person_add_rounded,
            onPressed: () async {
              if (await showAnnounceForm(context) == true) _load();
            },
          ),
        ),
      ]),
    );

    Widget list(String title, List<Map<String, dynamic>>? items, String empty, Widget Function(Map<String, dynamic>) tile) =>
        AppCard(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardTitle(title, count: items?.length),
            if (_error != null && items == null)
              ErrorBox(error: _error!, onRetry: _load)
            else if (items == null)
              const Loading()
            else if (items.isEmpty)
              EmptyState(empty)
            else
              for (final it in items) ...[tile(it), if (it != items.last) const Divider(indent: 60)],
          ]),
        );

    final onSite = list(context.t('myday.onSiteTitle'), _visits, context.t('myday.noneOnSite'), (v) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Avatar(first: '${v['first_name'] ?? ''}', last: '${v['last_name'] ?? ''}'),
          title: Text(fullName(v['first_name'], v['last_name']), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            if ('${v['company'] ?? ''}'.isNotEmpty) '${v['company']}',
            '${context.t('col.arrival')} ${fmtTime(v['last_arrival_at'])}',
            if (v['badge_number'] != null) '${context.t('col.badge')} ${v['badge_number']}',
            if ((v['days'] as num? ?? 1) > 1) '${v['days']} j',
          ].join(' · ')),
          trailing: visitPill(context, v['status'] as String?),
        ));

    final expected = list(context.t('myday.expectedTitle'), _expected, context.t('myday.noneExpected'),
        (it) => ExpectedTile(item: it));

    return PageScroll(onRefresh: _load, children: [
      PageHeader(title: context.t('home.employeeTitle'), subtitle: context.t('home.employeeSubtitle')),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: Column(children: [onSite, const SizedBox(height: 20), expected])),
          const SizedBox(width: 20),
          Expanded(flex: 2, child: availability),
        ])
      else ...[
        availability,
        const SizedBox(height: 16),
        onSite,
        const SizedBox(height: 16),
        expected,
      ],
      const SizedBox(height: 24),
      Center(child: Image.asset('assets/images/gaan_dark.png', height: 20, color: Ocf.muted.withValues(alpha: 0.6), colorBlendMode: BlendMode.srcIn)),
    ]);
  }
}
