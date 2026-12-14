import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import '../ui/widgets.dart';

/// Visiteurs annoncés (attendus) : liste, création, modification, suppression.
class AnnounceScreen extends StatefulWidget {
  const AnnounceScreen({super.key});

  @override
  State<AnnounceScreen> createState() => _AnnounceScreenState();
}

class _AnnounceScreenState extends State<AnnounceScreen> with LiveReload {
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
      final r = await context.api.get('/expected-visitors');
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

  Future<void> _edit([Map<String, dynamic>? item]) async {
    if (await showAnnounceForm(context, item: item) == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> it) async {
    final ok = await confirmDialog(context,
        title: context.t('adm.delete'),
        message: context.t('announce.deleteConfirm', {'name': fullName(it['first_name'], it['last_name'])}),
        confirm: context.t('adm.delete'),
        danger: true);
    if (!ok || !mounted) return;
    try {
      await context.api.delete('/expected-visitors/${it['id']}');
      _load();
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScroll(onRefresh: _load, children: [
      PageHeader(
        title: context.t('nav.announce'),
        subtitle: context.t('announce.sub'),
        actions: [BrandButton(label: context.t('announce.new'), icon: Icons.person_add_rounded, onPressed: () => _edit())],
      ),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : _items!.isEmpty
                    ? EmptyState(context.t('announce.none'), icon: Icons.event_available_rounded)
                    : Column(children: [
                        for (final it in _items!) ...[
                          ExpectedTile(item: it, onEdit: () => _edit(it), onDelete: () => _delete(it)),
                          if (it != _items!.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
    ]);
  }
}

class ExpectedTile extends StatelessWidget {
  const ExpectedTile({super.key, required this.item, this.onEdit, this.onDelete});
  final Map<String, dynamic> item;
  final VoidCallback? onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final it = item;
    final days = (it['days'] as num?)?.toInt() ?? 1;
    final me = context.read<AuthController>().userId;
    final host = it['host'] is Map ? Map<String, dynamic>.from(it['host'] as Map) : null;
    final sub = [
      if (host != null && host['id'] != me) '→ ${fullName(host['first_name'], host['last_name'])}',
      if ('${it['company'] ?? ''}'.isNotEmpty) '${it['company']}',
      fmtDateOnly(it['expected_date']),
      if (days > 1) '$days ${context.t('announce.days').toLowerCase()}',
      if (it['expected_end_time'] != null) '→ ${it['expected_end_time']}',
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: Avatar(first: '${it['first_name'] ?? ''}', last: '${it['last_name'] ?? ''}'),
      title: Text(fullName(it['first_name'], it['last_name']), style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(sub),
        if ('${it['note'] ?? ''}'.isNotEmpty)
          Text('“${it['note']}”', style: const TextStyle(fontStyle: FontStyle.italic, color: Ocf.muted)),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        StatusPill(context.t('vstatus.expected'), PillTone.mint),
        if (onEdit != null) IconButton(tooltip: context.t('adm.edit'), onPressed: onEdit, icon: const Icon(Icons.edit_rounded)),
        if (onDelete != null)
          IconButton(tooltip: context.t('adm.delete'), onPressed: onDelete, icon: const Icon(Icons.delete_outline_rounded, color: Ocf.danger)),
      ]),
    );
  }
}

/// Formulaire d'annonce. Retourne `true` si enregistré.
Future<bool?> showAnnounceForm(BuildContext context, {Map<String, dynamic>? item}) =>
    showDialog<bool>(context: context, builder: (_) => _AnnounceForm(item: item));

class _AnnounceForm extends StatefulWidget {
  const _AnnounceForm({this.item});
  final Map<String, dynamic>? item;

  @override
  State<_AnnounceForm> createState() => _AnnounceFormState();
}

class _AnnounceFormState extends State<_AnnounceForm> {
  late final _first = TextEditingController(text: widget.item?['first_name'] as String? ?? '');
  late final _last = TextEditingController(text: widget.item?['last_name'] as String? ?? '');
  late final _company = TextEditingController(text: widget.item?['company'] as String? ?? '');
  late final _note = TextEditingController(text: widget.item?['note'] as String? ?? '');
  late String _date = widget.item != null ? dateOnly(widget.item!['expected_date']) : isoDay(DateTime.now());
  late int _days = (widget.item?['days'] as num?)?.toInt() ?? 1;
  late String? _end = widget.item?['expected_end_time'] as String?;
  bool _busy = false;
  Map<String, dynamic>? _host; // null = moi
  String? _open, _close; // horaires du site "HH:mm"
  String? _refusal;

  @override
  void initState() {
    super.initState();
    _loadHours();
  }

  Future<void> _loadHours() async {
    try {
      final r = Map<String, dynamic>.from(await context.api.get('/expected-visitors/opening-hours') as Map);
      if (mounted) {
        setState(() {
          _open = r['opening_time'] as String?;
          _close = r['closing_time'] as String?;
        });
      }
    } catch (_) {/* le serveur refusera de toute façon */}
  }

  bool get _valid => _first.text.trim().isNotEmpty && _last.text.trim().isNotEmpty && _date.length == 10;

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() {
      _busy = true;
      _refusal = null;
    });
    final body = <String, dynamic>{
      'first_name': _first.text.trim(),
      'last_name': _last.text.trim(),
      'expected_date': _date,
      'days': _days,
      if (_company.text.trim().isNotEmpty) 'company': _company.text.trim(),
      if (_end != null && _end!.isNotEmpty) 'expected_end_time': _end,
      if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      if (widget.item == null && _host != null) 'host_id': _host!['id'],
    };
    try {
      if (widget.item == null) {
        await context.api.post('/expected-visitors', body);
      } else {
        await context.api.patch('/expected-visitors/${widget.item!['id']}', body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        // Refus métier (date passée, hors horaires, site fermé) : affiché dans le formulaire.
        if (Api.businessCode(e) != null) {
          setState(() => _refusal = Api.message(e, context.read<I18n>()));
        } else {
          context.toastError(e);
        }
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final init = DateTime.tryParse(_date) ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate: init.isBefore(DateTime(now.year, now.month, now.day)) ? now : init,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _date = isoDay(d));
  }

  Future<void> _pickTime() async {
    final p = (_end ?? _close ?? '18:00').split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 18, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t != null) {
      setState(() => _end = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.item != null;
    final canClearEnd = !editing || widget.item!['expected_end_time'] == null;
    return AlertDialog(
      title: Text(context.t(editing ? 'announce.edit' : 'announce.new')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _first,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: '${context.t('adm.firstName')} *'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _last,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: '${context.t('adm.lastName')} *'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            if (!editing && context.watch<AuthController>().isSecurity) ...[
              _field(
                context.t('col.host'),
                _host == null
                    ? '${fullName(context.read<AuthController>().firstName, context.read<AuthController>().lastName)} (${context.t('x.me')})'
                    : fullName(_host!['firstName'], _host!['lastName']),
                Icons.person_search_rounded,
                () async {
                  final h = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _HostPicker());
                  if (h != null) setState(() => _host = h['id'] == context.read<AuthController>().userId ? null : h);
                },
              ),
              const SizedBox(height: 12),
            ],
            TextField(controller: _company, decoration: InputDecoration(labelText: context.t('col.company'))),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: _field(context.t('announce.date'), fmtDateOnly(_date), Icons.event_rounded, _pickDate),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InputDecorator(
                  decoration: InputDecoration(labelText: context.t('announce.days')),
                  child: Row(children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _days > 1 ? () => setState(() => _days--) : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    Expanded(child: Text('$_days', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _days < 30 ? () => setState(() => _days++) : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _field(context.t('announce.endTime'), _end ?? '—', Icons.schedule_rounded, _pickTime)),
              if (_end != null && canClearEnd)
                IconButton(onPressed: () => setState(() => _end = null), icon: const Icon(Icons.close_rounded)),
            ]),
            if (_open != null && _close != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.info_outline_rounded, size: 18, color: Ocf.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.t('x.openingHint', {'open': _open, 'close': _close}),
                      style: const TextStyle(color: Ocf.muted)),
                ),
              ]),
            ],
            const SizedBox(height: 12),
            TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: context.t('announce.note'))),
            if (_refusal != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Ocf.danger.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.block_rounded, color: Ocf.danger),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_refusal!, style: const TextStyle(color: Ocf.dangerDark, fontWeight: FontWeight.w600))),
                ]),
              ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.t('adm.cancel'))),
        FilledButton(
          onPressed: _valid && !_busy ? _save : null,
          child: Text(_busy ? context.t('x.saving') : context.t('adm.save')),
        ),
      ],
    );
  }

  Widget _field(String label, String value, IconData icon, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: Icon(icon)),
          child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      );
}

/// Recherche d'un employé dans l'annuaire (personne visitée).
class _HostPicker extends StatefulWidget {
  const _HostPicker();

  @override
  State<_HostPicker> createState() => _HostPickerState();
}

class _HostPickerState extends State<_HostPicker> {
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (q.trim().length < 2) {
        setState(() => _results = []);
        return;
      }
      setState(() => _loading = true);
      try {
        final r = await context.api.get('/directory/employees', {'q': q.trim()});
        final list = ((r is Map ? r['items'] : r) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (mounted) setState(() => _results = list);
      } catch (e) {
        if (mounted) context.toastError(e);
      } finally {
        if (mounted) setState(() => _loading = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.t('col.host')),
        content: SizedBox(
          width: 460,
          height: 420,
          child: Column(children: [
            TextField(
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: context.t('profile.deputySearch'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _loading
                    ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(children: [
                for (final e in _results)
                  ListTile(
                    leading: Avatar(first: '${e['firstName'] ?? ''}', last: '${e['lastName'] ?? ''}', size: 36),
                    title: Text(fullName(e['firstName'], e['lastName']), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text([
                      if ('${e['jobTitle'] ?? ''}'.isNotEmpty) '${e['jobTitle']}',
                      if (e['department'] is Map) '${e['department']['name']}' else if (e['department'] is String) '${e['department']}',
                    ].join(' · ')),
                    onTap: () => Navigator.pop(context, e),
                  ),
              ]),
            ),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('sec.cancel')))],
      );
}
