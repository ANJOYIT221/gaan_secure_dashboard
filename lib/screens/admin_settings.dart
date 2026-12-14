import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';
import 'admin_directory.dart' show asItems;
import 'profile.dart' show RingtonePicker;

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Map<String, dynamic>? _s;
  List<Map<String, dynamic>> _employees = [];
  Object? _error;
  bool _busy = false;
  final _retention = TextEditingController();
  final _alertBefore = TextEditingController();
  final _ringTimeout = TextEditingController();
  String _defaultEnd = '18:00';
  String _opening = '08:00';
  String _notifyMode = 'call';
  String? _reception;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([context.api.get('/admin/settings'), context.api.get('/admin/employees')]);
      final s = Map<String, dynamic>.from(r[0] as Map);
      if (!mounted) return;
      setState(() {
        _s = s;
        _employees = asItems(r[1]).where((e) => e['isActive'] != false).toList();
        _retention.text = '${s['retentionDays'] ?? ''}';
        _alertBefore.text = '${s['alertBeforeEndMin'] ?? ''}';
        _ringTimeout.text = '${s['ringTimeoutS'] ?? ''}';
        _defaultEnd = '${s['defaultEndTime'] ?? '18:00'}';
        _opening = '${s['openingTime'] ?? '08:00'}';
        _notifyMode = '${s['notifyMode'] ?? 'call'}';
        _reception = s['receptionEmployeeId'] as String?;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final ring = int.tryParse(_ringTimeout.text);
    if (ring != null && (ring < 10 || ring > 600)) {
      context.toast('${context.t('adm.settings.ringTimeout')} : 10–600', error: true);
      return;
    }
    if (_opening.compareTo(_defaultEnd) >= 0) {
      context.toast(context.t('x.err.INVALID_OPENING_HOURS'), error: true);
      return;
    }
    setState(() => _busy = true);
    final body = <String, dynamic>{
      'openingTime': _opening,
      if (int.tryParse(_retention.text) != null) 'retentionDays': int.parse(_retention.text),
      'defaultEndTime': _defaultEnd,
      if (int.tryParse(_alertBefore.text) != null) 'alertBeforeEndMin': int.parse(_alertBefore.text),
      if (ring != null) 'ringTimeoutS': ring,
      'notifyMode': _notifyMode,
      if (_reception != null) 'receptionEmployeeId': _reception,
    };
    try {
      final r = await context.api.patch('/admin/settings', body);
      if (mounted) {
        setState(() => _s = Map<String, dynamic>.from(r as Map));
        context.toast(context.t('adm.settings.saved'));
      }
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickEnd() async {
    final t = await _pick(_defaultEnd);
    if (t != null) setState(() => _defaultEnd = t);
  }

  Future<void> _pickOpening() async {
    final t = await _pick(_opening);
    if (t != null) setState(() => _opening = t);
  }

  Future<String?> _pick(String current) async {
    final p = current.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 18, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _timeField(String label, String value, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.schedule_rounded)),
          child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_error != null && _s == null) return ErrorBox(error: _error!, onRetry: _load);
    if (_s == null) return const Loading();
    Widget num_(TextEditingController c, String label, String suffix) => TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, suffixText: suffix),
        );
    return PageScroll(children: [
      PageHeader(title: context.t('adm.settings.title'), subtitle: context.t('adm.settings.sub')),
      // Sonnerie des appels : réglage personnel, propre à cet appareil.
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardTitle(context.t('x.ringtone')),
            Text(context.t('x.ringtoneHint'), style: const TextStyle(color: Ocf.muted)),
            const SizedBox(height: 10),
            const RingtonePicker(),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: _timeField(context.t('x.openingTime'), _opening, _pickOpening)),
              const SizedBox(width: 12),
              Expanded(child: _timeField(context.t('x.closingTime'), _defaultEnd, _pickEnd)),
            ]),
            const SizedBox(height: 6),
            Text(context.t('x.closingHint'), style: const TextStyle(color: Ocf.muted)),
            const SizedBox(height: 14),
            num_(_retention, context.t('adm.settings.retention'), 'j'),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: num_(_alertBefore, context.t('adm.settings.alertBefore'), 'min')),
              const SizedBox(width: 12),
              Expanded(child: num_(_ringTimeout, context.t('adm.settings.ringTimeout'), 's')),
            ]),
            const SizedBox(height: 18),
            Text(context.t('adm.settings.notifyMode'), style: const TextStyle(color: Ocf.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'call', label: Text(context.t('adm.settings.modeCall'))),
                ButtonSegment(value: 'notification', label: Text(context.t('adm.settings.modeNotif'))),
                ButtonSegment(value: 'both', label: Text(context.t('adm.settings.modeBoth'))),
              ],
              selected: {_notifyMode},
              onSelectionChanged: (s) => setState(() => _notifyMode = s.first),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String?>(
              value: _employees.any((e) => e['id'] == _reception) ? _reception : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: context.t('call.forwardReception')),
              items: [
                DropdownMenuItem(value: null, child: Text(context.t('common.none'))),
                for (final e in _employees)
                  DropdownMenuItem(value: e['id'] as String?, child: Text(fullName(e['firstName'], e['lastName']))),
              ],
              onChanged: (v) => setState(() => _reception = v),
            ),
            const SizedBox(height: 14),
            InfoRow(context.t('adm.settings.timezone'), '${_s!['timezone'] ?? 'Europe/Paris'}'),
            const SizedBox(height: 18),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(context.t('adm.save')),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}
