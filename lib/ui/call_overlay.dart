import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../state/live.dart';
import 'widgets.dart';

/// Appel visiteur entrant : plein écran, modal, au-dessus de tout (sauf le mode secours).
class CallOverlay extends StatefulWidget {
  const CallOverlay({super.key, required this.call, required this.queued});
  final Map<String, dynamic> call;
  final int queued;

  @override
  State<CallOverlay> createState() => _CallOverlayState();
}

class _CallOverlayState extends State<CallOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _rings =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  Timer? _tick;
  bool _declining = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(CallOverlay old) {
    super.didUpdateWidget(old);
    if (old.call['call_id'] != widget.call['call_id']) {
      _declining = false;
      _busy = false;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _rings.dispose();
    super.dispose();
  }

  int get _remaining {
    final start = parseTs(widget.call['started_at']) ?? DateTime.now();
    final timeout = (widget.call['timeout_s'] as num?)?.toInt() ?? 60;
    return start.add(Duration(seconds: timeout)).difference(DateTime.now()).inSeconds;
  }

  Future<void> _answer(Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    final err = await context.read<LiveController>().answer('${widget.call['call_id']}', body);
    if (!mounted) return;
    if (err != null) context.toast(context.t('x.genericError'), error: true);
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.call;
    final v = Map<String, dynamic>.from(c['visitor'] as Map? ?? {});
    final visit = c['visit'] is Map ? Map<String, dynamic>.from(c['visit'] as Map) : null;
    final days = (visit?['days'] as num?)?.toInt() ?? 1;
    final remaining = _remaining;
    final missed = remaining <= 0;
    final phone = context.isPhone;

    final facts = <String>[
      if ('${v['company'] ?? ''}'.isNotEmpty) '${v['company']}',
      if (c['badge'] != null) '${context.t('call.badge')} ${c['badge']}',
      context.t('call.arrivedAt', {'time': fmtTime(c['started_at'])}),
      if (days > 1) context.t('call.day', {'d': visit?['day_index'] ?? 1, 'n': days}),
    ];

    return PopScope(
      canPop: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(gradient: Ocf.darkGradient),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(phone ? 20 : 40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (widget.queued > 1)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(color: Ocf.ink2, borderRadius: BorderRadius.circular(99)),
                        child: Text('1 / ${widget.queued}',
                            style: const TextStyle(color: Ocf.lime, fontWeight: FontWeight.w800)),
                      ),
                    _rings_(v, phone),
                    SizedBox(height: phone ? 20 : 28),
                    Overtitle(context.t('call.overtitle'), color: Ocf.lime),
                    const SizedBox(height: 10),
                    Text(
                      '${c['message'] ?? fullName(v['first_name'], v['last_name'])}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: phone ? 30 : 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          height: 1.1),
                    ),
                    const SizedBox(height: 12),
                    Text(facts.join('  ·  '),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: phone ? 15 : 18)),
                    const SizedBox(height: 18),
                    _countdown(remaining),
                    SizedBox(height: phone ? 24 : 34),
                    if (missed) _missed() else if (_declining) _declineChoices() else _acceptChoices(phone),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rings_(Map<String, dynamic> v, bool phone) {
    final size = phone ? 96.0 : 128.0;
    return SizedBox(
      width: size * 2,
      height: size * 2,
      child: AnimatedBuilder(
        animation: _rings,
        builder: (_, __) => Stack(alignment: Alignment.center, children: [
          for (var i = 0; i < 3; i++)
            Builder(builder: (_) {
              final p = (_rings.value + i / 3) % 1.0;
              return Container(
                width: size + size * p,
                height: size + size * p,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Ocf.lime.withValues(alpha: (1 - p) * 0.55), width: 2),
                ),
              );
            }),
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: const BoxDecoration(gradient: Ocf.brandGradient, shape: BoxShape.circle),
            child: Text(initials('${v['first_name'] ?? ''}', '${v['last_name'] ?? ''}'),
                style: TextStyle(color: Ocf.ink, fontSize: size * 0.36, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    );
  }

  Widget _countdown(int remaining) {
    final r = max(0, remaining);
    final warn = r <= 10;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: warn ? Ocf.warning.withValues(alpha: 0.18) : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer_outlined, size: 18, color: warn ? Ocf.warning : Colors.white70),
        const SizedBox(width: 8),
        Text('$r s',
            style: TextStyle(
                color: warn ? Ocf.warning : Colors.white, fontWeight: FontWeight.w800, fontSize: 16,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }

  Widget _acceptChoices(bool phone) {
    final eta = [2, 5, 10];
    return Column(children: [
      Text(context.t('call.arrive'),
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Row(children: [
        for (final m in eta) ...[
          if (m != eta.first) const SizedBox(width: 12),
          Expanded(
            child: m == 5
                ? BrandButton(
                    big: true,
                    label: context.t('call.etaMin', {'min': m}),
                    onPressed: _busy ? null : () => _answer({'action': 'accept', 'eta_minutes': m}),
                  )
                : _darkButton(context.t('call.etaMin', {'min': m}),
                    _busy ? null : () => _answer({'action': 'accept', 'eta_minutes': m})),
          ),
        ],
      ]),
      const SizedBox(height: 12),
      // « Faire monter » : la borne indique le chemin au visiteur.
      SizedBox(
        width: double.infinity,
        child: _darkButton(context.t('call.comeUp'), _busy ? null : () => _answer({'action': 'come_up'}),
            icon: Icons.directions_walk_rounded),
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.white70, minimumSize: const Size(44, 52)),
        onPressed: _busy ? null : () => setState(() => _declining = true),
        icon: const Icon(Icons.call_end_rounded),
        label: Text(context.t('call.notAvailable'), style: const TextStyle(fontSize: 16)),
      ),
    ]);
  }

  Widget _declineChoices() => Column(children: [
        Text(context.t('call.notAvailable'),
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _darkButton(context.t('call.forwardDeputy'),
                _busy ? null : () => _answer({'action': 'decline', 'forward_to': 'deputy'}),
                icon: Icons.person_rounded),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _darkButton(context.t('call.forwardReception'),
                _busy ? null : () => _answer({'action': 'decline', 'forward_to': 'reception'}),
                icon: Icons.support_agent_rounded),
          ),
        ]),
        const SizedBox(height: 12),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white70),
          onPressed: () => setState(() => _declining = false),
          child: Text(context.t('sec.cancel')),
        ),
      ]);

  Widget _missed() => Column(children: [
        Text(context.t('call.missed'),
            style: const TextStyle(color: Ocf.warning, fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(context.t('call.missedHint'),
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16)),
        const SizedBox(height: 18),
        _darkButton(context.t('x.close'),
            () => context.read<LiveController>().expire('${widget.call['call_id']}')),
      ]);

  Widget _darkButton(String label, VoidCallback? onTap, {IconData? icon}) => SizedBox(
        height: 64,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          onPressed: onTap,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon), const SizedBox(width: 8)],
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ]),
        ),
      );
}
