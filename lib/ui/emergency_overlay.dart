import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../state/live.dart';
import 'widgets.dart';

/// Mode secours : plein écran rouge, non fermable, au-dessus de tout.
class EmergencyOverlay extends StatefulWidget {
  const EmergencyOverlay({super.key});

  @override
  State<EmergencyOverlay> createState() => _EmergencyOverlayState();
}

class _EmergencyOverlayState extends State<EmergencyOverlay> {
  bool _acking = false;
  bool _ackFailed = false;

  Future<void> _ack() async {
    setState(() {
      _acking = true;
      _ackFailed = false;
    });
    final ok = await context.read<LiveController>().ackSafe();
    if (!mounted) return;
    setState(() {
      _acking = false;
      _ackFailed = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveController>();
    final auth = context.watch<AuthController>();
    final em = live.emergency!;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final showRollCall = auth.isSecurity;

    final info = _info(context, live, em);

    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(gradient: Ocf.emergencyGradient),
          child: SafeArea(
            child: showRollCall && wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(flex: 5, child: SingleChildScrollView(padding: const EdgeInsets.all(36), child: info)),
                    Expanded(
                      flex: 6,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 24, 24, 24),
                        child: RollCallPanel(emergencyId: '${em['emergency_id']}'),
                      ),
                    ),
                  ])
                : SingleChildScrollView(
                    padding: EdgeInsets.all(context.isPhone ? 20 : 36),
                    child: Column(children: [
                      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: info)),
                      if (showRollCall) ...[
                        const SizedBox(height: 24),
                        SizedBox(height: 640, child: RollCallPanel(emergencyId: '${em['emergency_id']}')),
                      ],
                    ]),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _info(BuildContext context, LiveController live, Map<String, dynamic> em) {
    final phone = context.isPhone;
    final visitors = ((em['my_visitors'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final msg = '${em['message'] ?? ''}'.trim();
    final point = '${em['assembly_point'] ?? ''}'.trim();
    const white = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.85);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Image.asset('assets/images/ocf_logo_white.png', height: phone ? 36 : 44),
      SizedBox(height: phone ? 24 : 36),
      Row(children: [
        const Icon(Icons.warning_rounded, color: white, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Text(context.t('emg.title'),
              style: TextStyle(
                  color: white, fontSize: phone ? 34 : 48, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1.05)),
        ),
      ]),
      if (msg.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(msg, style: const TextStyle(color: white, fontSize: 20, fontWeight: FontWeight.w700)),
      ],
      const SizedBox(height: 14),
      Text(context.t('emg.instruction'), style: TextStyle(color: soft, fontSize: 19, height: 1.35)),
      if (point.isNotEmpty) ...[
        const SizedBox(height: 20),
        _box(Row(children: [
          const Icon(Icons.place_rounded, color: white, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Overtitle(context.t('emg.assembly'), color: soft),
              const SizedBox(height: 2),
              Text(point, style: const TextStyle(color: white, fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
        ])),
      ],
      if (visitors.isNotEmpty) ...[
        const SizedBox(height: 14),
        _box(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.t('emg.yourVisitors'), style: const TextStyle(color: white, fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          for (final v in visitors)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                '• ${fullName(v['first_name'], v['last_name'])}${'${v['company'] ?? ''}'.isEmpty ? '' : ' — ${v['company']}'}',
                style: const TextStyle(color: white, fontSize: 17),
              ),
            ),
        ])),
      ],
      const SizedBox(height: 26),
      if (live.ackedAt != null)
        _box(Row(children: [
          const Icon(Icons.check_circle_rounded, color: white, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(context.t('emg.safedAt', {'time': fmtTime(live.ackedAt)}),
                style: const TextStyle(color: white, fontSize: 20, fontWeight: FontWeight.w700)),
          ),
        ]))
      else ...[
        SizedBox(
          width: double.infinity,
          height: phone ? 72 : 84,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Ocf.dangerDark,
              textStyle: TextStyle(fontSize: phone ? 22 : 26, fontWeight: FontWeight.w800),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: _acking ? null : _ack,
            icon: _acking
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: Ocf.dangerDark))
                : const Icon(Icons.verified_user_rounded, size: 32),
            label: Text(context.t('emg.safe')),
          ),
        ),
        if (_ackFailed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(context.t('x.ackFailed'),
                style: const TextStyle(color: white, fontWeight: FontWeight.w700, fontSize: 16)),
          ),
      ],
      const SizedBox(height: 26),
      Text(context.t('emg.legal'), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
    ]);
  }

  Widget _box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: child,
      );
}

/// Appel nominal (sécurité) : visiteurs et employés, statut en sécurité / sans réponse.
class RollCallPanel extends StatefulWidget {
  const RollCallPanel({super.key, required this.emergencyId});
  final String emergencyId;

  @override
  State<RollCallPanel> createState() => _RollCallPanelState();
}

class _RollCallPanelState extends State<RollCallPanel> {
  Map<String, dynamic>? _data;
  Object? _error;
  late final LiveController _live;
  final Set<String> _pending = {};

  @override
  void initState() {
    super.initState();
    _live = context.read<LiveController>()..rollCallTick.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _live.rollCallTick.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await context.read<Api>().get('/emergencies/${widget.emergencyId}/roll-call');
      if (mounted) {
        setState(() {
        _data = Map<String, dynamic>.from(d as Map);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _set(String entryId, String status) async {
    setState(() => _pending.add(entryId));
    try {
      final d = await context
          .read<Api>()
          .patch('/emergencies/${widget.emergencyId}/roll-call/$entryId', {'status': status});
      if (mounted) setState(() => _data = Map<String, dynamic>.from(d as Map));
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _pending.remove(entryId));
    }
  }

  Future<void> _end() async {
    final reason = await promptDialog(context,
        title: context.t('emg.end'), label: context.t('emg.endReason'), required: true, maxLines: 3);
    if (reason == null || reason.isEmpty || !mounted) return;
    try {
      await context.read<Api>().post('/emergencies/${widget.emergencyId}/end', {'reason': reason});
    } catch (e) {
      if (Api.status(e) != 409 && mounted) context.toastError(e);
    }
    if (mounted) await context.read<LiveController>().pullLive();
  }

  @override
  Widget build(BuildContext context) {
    final entries = ((_data?['entries'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final counts = Map<String, dynamic>.from(_data?['counts'] as Map? ?? {});
    final visitors = entries.where((e) => e['kind'] == 'visitor').toList();
    final employees = entries.where((e) => e['kind'] == 'employee').toList();
    final twoCols = MediaQuery.sizeOf(context).width >= 1300;

    Widget col(String title, List<Map<String, dynamic>> list, Object? safe, Object? total) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
              child: Text('$title  ${safe ?? 0} / ${total ?? list.length}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Expanded(
              child: list.isEmpty
                  ? EmptyState(context.t('common.none'))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, i) => _entry(list[i]),
                    ),
            ),
          ],
        );

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.fact_check_rounded, color: Ocf.danger),
          const SizedBox(width: 8),
          Expanded(child: Text(context.t('emg.rollCall'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded), tooltip: context.t('x.refresh')),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: _error != null && _data == null
              ? ErrorBox(error: _error!, onRetry: _load)
              : _data == null
                  ? const Loading()
                  : twoCols
                      ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: col(context.t('emg.visitors'), visitors, counts['visitors_safe'], counts['visitors_total'])),
                          const VerticalDivider(width: 24),
                          Expanded(child: col(context.t('emg.employees'), employees, counts['employees_safe'], counts['employees_total'])),
                        ])
                      : DefaultTabController(
                          length: 2,
                          child: Column(children: [
                            TabBar(tabs: [
                              Tab(text: '${context.t('emg.visitors')} ${counts['visitors_safe'] ?? 0}/${counts['visitors_total'] ?? visitors.length}'),
                              Tab(text: '${context.t('emg.employees')} ${counts['employees_safe'] ?? 0}/${counts['employees_total'] ?? employees.length}'),
                            ]),
                            Expanded(
                              child: TabBarView(children: [
                                col(context.t('emg.visitors'), visitors, counts['visitors_safe'], counts['visitors_total']),
                                col(context.t('emg.employees'), employees, counts['employees_safe'], counts['employees_total']),
                              ]),
                            ),
                          ]),
                        ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: dangerStyle(),
          onPressed: _end,
          icon: const Icon(Icons.stop_circle_rounded),
          label: Text(context.t('emg.end')),
        ),
      ]),
    );
  }

  Widget _entry(Map<String, dynamic> e) {
    final id = '${e['id']}';
    final s = '${e['status']}';
    final busy = _pending.contains(id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['display_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
            if ('${e['detail'] ?? ''}'.isNotEmpty)
              Text('${e['detail']}', style: const TextStyle(color: Ocf.muted, fontSize: 13)),
          ]),
        ),
        if (busy) const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
        SegmentedButton<String>(
          showSelectedIcon: false,
          emptySelectionAllowed: true,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: s == 'safe' ? const Color(0xFFDDF3D6) : const Color(0xFFFBE0E1),
            visualDensity: VisualDensity.compact,
          ),
          segments: [
            ButtonSegment(value: 'safe', label: Text(context.t('emg.safeLabel')), icon: const Icon(Icons.check_rounded)),
            ButtonSegment(value: 'missing', label: Text(context.t('emg.missingLabel')), icon: const Icon(Icons.help_outline_rounded)),
          ],
          selected: {if (s == 'safe' || s == 'missing') s},
          onSelectionChanged: busy ? null : (v) {
            if (v.isNotEmpty) _set(id, v.first);
          },
        ),
      ]),
    );
  }
}
