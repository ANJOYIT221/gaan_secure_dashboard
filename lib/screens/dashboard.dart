import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/live.dart';
import '../ui/widgets.dart';
import 'alerts.dart';
import 'journal.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with LiveReload {
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>>? _onSite;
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
      final r = await Future.wait([
        api.get('/stats/today'),
        api.get('/visits', {
          'status': ['on_site', 'ending_soon', 'overdue'],
          'page_size': 100,
          'sort': 'arrival:desc',
        }),
      ]);
      if (mounted) {
        setState(() {
        _stats = Map<String, dynamic>.from(r[0] as Map);
        _onSite = ((r[1] as Map)['items'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _trigger() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _TriggerDialog());
    if (ok != true || !mounted) return;
    try {
      await context.read<LiveController>().trigger();
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveController>();
    final w = MediaQuery.sizeOf(context).width;
    final s = _stats ?? {};

    final counters = [
      _Counter(context.t('sec.onSite'), s['on_site'], Ocf.deepGreen, Icons.groups_rounded, highlight: true),
      _Counter(context.t('sec.arrivals'), s['arrivals_today'], Ocf.ink, Icons.login_rounded),
      _Counter(context.t('sec.endingSoon'), s['ending_soon'], const Color(0xFF9A5A00), Icons.schedule_rounded),
      _Counter(context.t('sec.overdue'), s['overdue'], Ocf.danger, Icons.report_rounded),
    ];
    final cols = w > 1200 ? 4 : 2;

    final onSiteCard = AppCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('sec.liveTitle'), count: _onSite?.length),
        if (_error != null && _onSite == null)
          ErrorBox(error: _error!, onRetry: _load)
        else if (_onSite == null)
          const Loading()
        else if (_onSite!.isEmpty)
          EmptyState(context.t('sec.noVisitors'))
        else
          for (final v in _onSite!) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => openVisitDetail(context, '${v['id']}', onChanged: _load),
              leading: Avatar(first: '${v['first_name'] ?? ''}', last: '${v['last_name'] ?? ''}'),
              title: Text(fullName(v['first_name'], v['last_name']), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                if ('${v['company'] ?? ''}'.isNotEmpty) '${v['company']}',
                if (v['host'] is Map) '→ ${fullName(v['host']['first_name'], v['host']['last_name'])}',
                '${context.t('col.arrival')} ${fmtTime(v['last_arrival_at'])}',
                if (v['badge_number'] != null) '#${v['badge_number']}',
              ].join(' · ')),
              trailing: visitPill(context, v['status'] as String?),
            ),
            if (v != _onSite!.last) const Divider(indent: 56),
          ],
      ]),
    );

    final alerts = live.openAlerts;
    final alertsCard = AppCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('sec.openAlertsTitle'), count: alerts.length),
        if (alerts.isEmpty)
          EmptyState(context.t('sec.noAlerts'), icon: Icons.notifications_off_rounded)
        else
          for (final a in alerts.take(8)) AlertTile(alert: a, dense: true),
      ]),
    );

    final emergencyCard = Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Ocf.danger.withValues(alpha: 0.35), width: 1.5),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.emergency_rounded, color: Ocf.danger),
          const SizedBox(width: 8),
          Text(context.t('sec.emergency'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: 56,
          child: FilledButton.icon(
            style: dangerStyle(),
            onPressed: _trigger,
            icon: const Icon(Icons.campaign_rounded),
            label: Text(context.t('emg.trigger')),
          ),
        ),
      ]),
    );

    return PageScroll(onRefresh: () async {
      await Future.wait([_load(), live.loadAlerts()]);
    }, children: [
      PageHeader(title: context.t('home.securityTitle'), subtitle: context.t('home.securitySubtitle')),
      GridView.count(
        crossAxisCount: cols,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: w > 1200 ? 2.1 : (w > 600 ? 2.6 : 1.5),
        children: counters,
      ),
      const SizedBox(height: 20),
      if (w >= 1100)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: onSiteCard),
          const SizedBox(width: 20),
          Expanded(flex: 2, child: Column(children: [emergencyCard, const SizedBox(height: 20), alertsCard])),
        ])
      else ...[
        emergencyCard,
        const SizedBox(height: 16),
        alertsCard,
        const SizedBox(height: 16),
        onSiteCard,
      ],
    ]);
  }
}

class _Counter extends StatelessWidget {
  const _Counter(this.label, this.value, this.color, this.icon, {this.highlight = false});
  final String label;
  final Object? value;
  final Color color;
  final IconData icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: highlight ? Ocf.ink : Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: highlight ? null : Ocf.softShadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Expanded(
              child: Text(label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: highlight ? Colors.white70 : Ocf.muted, fontWeight: FontWeight.w600)),
            ),
            Icon(icon, color: highlight ? Ocf.lime : color),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text('${value ?? '–'}',
                style: TextStyle(
                    fontSize: 44, fontWeight: FontWeight.w800, height: 1, color: highlight ? Colors.white : color)),
          ),
        ]),
      );
}

/// Confirmation : saisir EVACUATION.
class _TriggerDialog extends StatefulWidget {
  const _TriggerDialog();

  @override
  State<_TriggerDialog> createState() => _TriggerDialogState();
}

class _TriggerDialogState extends State<_TriggerDialog> {
  final _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final ok = _ctrl.text.trim().toUpperCase() == 'EVACUATION';
    return AlertDialog(
      icon: const Icon(Icons.warning_rounded, color: Ocf.danger, size: 40),
      title: Text(context.t('emg.trigger')),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.t('emg.confirmPrompt')),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'EVACUATION'),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('emg.cancel'))),
        FilledButton(
          style: dangerStyle(),
          onPressed: ok ? () => Navigator.pop(context, true) : null,
          child: Text(context.t('emg.activate')),
        ),
      ],
    );
  }
}
