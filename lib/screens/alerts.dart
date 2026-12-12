import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/live.dart';
import '../ui/widgets.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveController>();
    final alerts = [...live.openAlerts]..sort((a, b) {
        final s = (b['severity'] == 'critical' ? 1 : 0).compareTo(a['severity'] == 'critical' ? 1 : 0);
        return s != 0 ? s : '${b['raised_at']}'.compareTo('${a['raised_at']}');
      });
    return PageScroll(onRefresh: live.loadAlerts, children: [
      PageHeader(
        title: context.t('sec.alertsTitle'),
        actions: [
          OutlinedButton.icon(onPressed: live.loadAlerts, icon: const Icon(Icons.refresh_rounded), label: Text(context.t('x.refresh'))),
        ],
      ),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: alerts.isEmpty
            ? EmptyState(context.t('sec.noAlerts'), icon: Icons.notifications_off_rounded)
            : Column(children: [
                for (final a in alerts) ...[
                  AlertTile(alert: a),
                  if (a != alerts.last) const Divider(indent: 64),
                ],
              ]),
      ),
    ]);
  }
}

/// Une alerte avec « Prendre en charge » (si ouverte) et « Résoudre ».
class AlertTile extends StatefulWidget {
  const AlertTile({super.key, required this.alert, this.dense = false});
  final Map<String, dynamic> alert;
  final bool dense;

  @override
  State<AlertTile> createState() => _AlertTileState();
}

class _AlertTileState extends State<AlertTile> {
  bool _busy = false;

  Future<void> _do(String action, [Map<String, dynamic>? body]) async {
    setState(() => _busy = true);
    try {
      await context.api.post('/alerts/${widget.alert['id']}/$action', body ?? {});
      if (mounted) await context.read<LiveController>().loadAlerts();
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve() async {
    final note = await promptDialog(context, title: context.t('sec.resolve'), label: context.t('x.resolveNote'), maxLines: 3);
    if (note == null) return;
    await _do('resolve', note.isEmpty ? {} : {'note': note});
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.alert;
    final critical = a['severity'] == 'critical';
    final status = '${a['status'] ?? 'open'}';
    final type = '${a['type'] ?? ''}';
    final typeLabel = context.t('atype.$type');
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: widget.dense ? 0 : 12, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: (critical ? Ocf.danger : Ocf.warning).withValues(alpha: 0.14),
          shape: BoxShape.circle,
        ),
        child: Icon(
          type == 'call_missed' ? Icons.phone_missed_rounded : critical ? Icons.error_rounded : Icons.warning_amber_rounded,
          color: critical ? Ocf.danger : const Color(0xFF9A5A00),
        ),
      ),
      title: Text('${a['title'] ?? typeLabel}', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text([
        typeLabel,
        fmtDateTime(a['raised_at']),
        if (status == 'acknowledged') '${context.t('x.acknowledged')} ${fmtTime(a['acknowledged_at'])}',
      ].join(' · ')),
      trailing: _busy
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
          : Wrap(spacing: 6, children: [
              if (status == 'open')
                OutlinedButton(onPressed: () => _do('acknowledge'), child: Text(context.t('sec.take'))),
              FilledButton(onPressed: _resolve, child: Text(context.t('sec.resolve'))),
            ]),
    );
  }
}
