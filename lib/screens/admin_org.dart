import 'package:flutter/material.dart';

import '../api/api.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';
import 'admin_directory.dart' show asItems;

class OrganisationScreen extends StatefulWidget {
  const OrganisationScreen({super.key});

  @override
  State<OrganisationScreen> createState() => _OrganisationScreenState();
}

class _OrganisationScreenState extends State<OrganisationScreen> {
  List<Map<String, dynamic>>? _depts, _points, _rooms;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = context.api;
      final r = await Future.wait([api.get('/admin/departments'), api.get('/admin/assembly-points'), api.get('/admin/rooms')]);
      if (mounted) {
        setState(() {
        _depts = asItems(r[0]);
        _points = asItems(r[1]);
        _rooms = asItems(r[2]);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<dynamic> Function() f) async {
    try {
      await f();
      _load();
    } catch (e) {
      if (!mounted) return;
      Api.status(e) == 409 ? context.toast(Api.message(e, context.i18n), error: true) : context.toastError(e);
    }
  }

  Future<void> _editDept([Map<String, dynamic>? d]) async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _DeptForm(item: d));
    if (r == null || !mounted) return;
    final api = context.api;
    await _run(() => d == null ? api.post('/admin/departments', r) : api.patch('/admin/departments/${d['id']}', r));
  }

  Future<void> _deleteDept(Map<String, dynamic> d) async {
    final ok = await confirmDialog(context, title: context.t('adm.delete'), message: '${d['name']}', danger: true, confirm: context.t('adm.delete'));
    if (ok && mounted) {
      final api = context.api;
      await _run(() => api.delete('/admin/departments/${d['id']}'));
    }
  }

  Future<void> _addPoint() async {
    final name = await promptDialog(context, title: context.t('adm.add'), label: context.t('adm.name'), required: true);
    if (name == null || name.isEmpty || !mounted) return;
    final api = context.api;
    await _run(() => api.post('/admin/assembly-points', {'name': name}));
  }

  Future<void> _renamePoint(Map<String, dynamic> p) async {
    final name = await promptDialog(context, title: context.t('adm.edit'), label: context.t('adm.name'), initial: '${p['name']}', required: true);
    if (name == null || name.isEmpty || !mounted) return;
    final api = context.api;
    await _run(() => api.patch('/admin/assembly-points/${p['id']}', {'name': name}));
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _depts == null) return ErrorBox(error: _error!, onRetry: _load);
    if (_depts == null) return const Loading();
    final api = context.api;
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final depts = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('adm.org.deptTitle'),
            count: _depts!.length,
            trailing: FilledButton.icon(onPressed: () => _editDept(), icon: const Icon(Icons.add_rounded), label: Text(context.t('adm.add')))),
        Text(context.t('adm.org.deptSub'), style: const TextStyle(color: Ocf.muted)),
        const SizedBox(height: 8),
        for (final d in _depts!)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(backgroundColor: Ocf.mint, child: Icon(deptIcon(d['icon'] as String?), color: Ocf.deepGreen)),
            title: Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${d['code'] ?? ''}'),
            trailing: Wrap(children: [
              IconButton(tooltip: context.t('adm.edit'), onPressed: () => _editDept(d), icon: const Icon(Icons.edit_rounded)),
              IconButton(tooltip: context.t('adm.delete'), onPressed: () => _deleteDept(d), icon: const Icon(Icons.delete_outline_rounded, color: Ocf.danger)),
            ]),
          ),
      ]),
    );

    final defaultId = _points!.firstWhere((p) => p['is_default'] == true || p['isDefault'] == true, orElse: () => {})['id'];
    final points = AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('adm.org.assemblyTitle'),
            count: _points!.length,
            trailing: FilledButton.icon(onPressed: _addPoint, icon: const Icon(Icons.add_rounded), label: Text(context.t('adm.add')))),
        Text(context.t('adm.org.assemblySub'), style: const TextStyle(color: Ocf.muted)),
        const SizedBox(height: 8),
        for (final p in _points!)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Radio<Object?>(
              value: p['id'],
              groupValue: defaultId,
              activeColor: Ocf.deepGreen,
              onChanged: (_) => _run(() => api.patch('/admin/assembly-points/${p['id']}', {'isDefault': true})),
            ),
            title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: p['id'] == defaultId ? Text(context.t('adm.org.default')) : null,
            trailing: Wrap(children: [
              IconButton(onPressed: () => _renamePoint(p), icon: const Icon(Icons.edit_rounded)),
              IconButton(
                onPressed: () async {
                  final ok = await confirmDialog(context, title: context.t('adm.delete'), message: '${p['name']}', danger: true);
                  if (ok) await _run(() => api.delete('/admin/assembly-points/${p['id']}'));
                },
                icon: const Icon(Icons.delete_outline_rounded, color: Ocf.danger),
              ),
            ]),
          ),
      ]),
    );

    final rooms = AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardTitle(context.t('adm.org.roomsTitle'), count: _rooms!.length),
        Text(context.t('adm.org.roomsSub'), style: const TextStyle(color: Ocf.muted)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              DataColumn(label: Text(context.t('adm.org.code'))),
              DataColumn(label: Text(context.t('adm.org.type'))),
              DataColumn(label: Text(context.t('adm.org.floor'))),
              DataColumn(label: Text(context.t('adm.org.ppe'))),
              const DataColumn(label: Text('x1, y1 → x2, y2')),
            ],
            rows: [
              for (final r in _rooms!)
                DataRow(cells: [
                  DataCell(Text('${r['code'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text('${r['type'] ?? ''}')),
                  DataCell(Text('${r['floor'] ?? '—'}')),
                  DataCell(Text(r['ppe'] == true ? '✓' : (r['ppe'] is String ? '${r['ppe']}' : '—'))),
                  DataCell(Text('${r['x1']}, ${r['y1']} → ${r['x2']}, ${r['y2']}', style: const TextStyle(color: Ocf.muted))),
                ]),
            ],
          ),
        ),
      ]),
    );

    return PageScroll(onRefresh: _load, children: [
      PageHeader(title: context.t('nav.organisation')),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: depts),
          const SizedBox(width: 20),
          Expanded(child: points),
        ])
      else ...[depts, const SizedBox(height: 16), points],
      const SizedBox(height: 20),
      rooms,
    ]);
  }
}

class _DeptForm extends StatefulWidget {
  const _DeptForm({this.item});
  final Map<String, dynamic>? item;

  @override
  State<_DeptForm> createState() => _DeptFormState();
}

class _DeptFormState extends State<_DeptForm> {
  late final _code = TextEditingController(text: '${widget.item?['code'] ?? ''}');
  late final _name = TextEditingController(text: '${widget.item?['name'] ?? ''}');
  late String? _icon = widget.item?['icon'] as String?;

  @override
  Widget build(BuildContext context) {
    final valid = _code.text.trim().isNotEmpty && _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(context.t(widget.item == null ? 'adm.add' : 'adm.edit')),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(labelText: context.t('adm.org.code')),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(controller: _name, decoration: InputDecoration(labelText: context.t('adm.name')), onChanged: (_) => setState(() {})),
              ),
            ]),
            const SizedBox(height: 16),
            Text(context.t('adm.org.icon'), style: const TextStyle(color: Ocf.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in deptIcons.entries.where((e) => !const {'truck', 'shopping', 'health', 'inventory'}.contains(e.key)))
                Tooltip(
                  message: e.key,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _icon = e.key),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _icon == e.key ? Ocf.mint : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _icon == e.key ? Ocf.deepGreen : Ocf.line, width: _icon == e.key ? 2 : 1),
                      ),
                      child: Icon(e.value, color: _icon == e.key ? Ocf.deepGreen : Ocf.ink),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('adm.cancel'))),
        FilledButton(
          onPressed: valid
              ? () => Navigator.pop(context, {
                    'code': _code.text.trim(),
                    'name': _name.text.trim(),
                    if (_icon != null) 'icon': _icon,
                  })
              : null,
          child: Text(context.t('adm.save')),
        ),
      ],
    );
  }
}
