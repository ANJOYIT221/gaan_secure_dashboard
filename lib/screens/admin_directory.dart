import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';

List<Map<String, dynamic>> asItems(dynamic r) =>
    ((r is Map ? (r['items'] ?? r['data']) : r) as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key});

  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  List<Map<String, dynamic>>? _items;
  List<Map<String, dynamic>> _depts = [];
  Object? _error;
  String _q = '';
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([context.api.get('/admin/employees'), context.api.get('/admin/departments')]);
      if (mounted) {
        setState(() {
        _items = asItems(r[0]);
        _depts = asItems(r[1]);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([Map<String, dynamic>? e]) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _EmployeeForm(item: e, depts: _depts));
    if (ok == true) _load();
  }

  Future<void> _toggle(Map<String, dynamic> e) async {
    final active = e['isActive'] != false;
    try {
      await context.api.post('/admin/employees/${e['id']}/${active ? 'deactivate' : 'reactivate'}');
      _load();
    } catch (err) {
      if (mounted) context.toastError(err);
    }
  }

  Future<void> _import() async {
    final go = await confirmDialog(context, title: context.t('adm.employees.import'), message: context.t('x.importWarn'));
    if (!go || !mounted) return;
    final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null || !mounted) return;
    setState(() => _importing = true);
    try {
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.startsWith('﻿')) text = text.substring(1);
      final r = Map<String, dynamic>.from(await context.api.post('/admin/employees/import', {'csv': text}) as Map);
      if (!mounted) return;
      final errors = asItems(r['errors']);
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(c.t('adm.employees.importResult')),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(c.t('x.importDone', {'created': r['created'], 'updated': r['updated'], 'total': r['total']}),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (errors.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(c.t('x.errors'), style: const TextStyle(color: Ocf.danger, fontWeight: FontWeight.w700)),
                  for (final e in errors) Text('#${e['row']} ${e['email'] ?? ''} — ${e['reason']}'),
                ],
              ]),
            ),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.t('x.ok')))],
        ),
      );
      _load();
    } catch (e) {
      if (mounted) context.toastError(e);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = (_items ?? []).where((e) {
      if (_q.isEmpty) return true;
      return '${e['firstName']} ${e['lastName']} ${e['email']} ${e['jobTitle'] ?? ''}'.toLowerCase().contains(_q.toLowerCase());
    }).toList();
    return PageScroll(onRefresh: _load, children: [
      PageHeader(
        title: context.t('adm.employees.title'),
        subtitle: context.t('adm.employees.sub'),
        actions: [
          OutlinedButton.icon(
            onPressed: _importing ? null : _import,
            icon: const Icon(Icons.upload_file_rounded),
            label: Text(context.t('adm.employees.import')),
          ),
          FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.person_add_rounded), label: Text(context.t('adm.employees.new'))),
        ],
      ),
      TextField(
        onChanged: (v) => setState(() => _q = v.trim()),
        decoration: InputDecoration(hintText: context.t('adm.search'), prefixIcon: const Icon(Icons.search_rounded)),
      ),
      const SizedBox(height: 16),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : items.isEmpty
                    ? EmptyState(context.t('adm.employees.none'))
                    : Column(children: [
                        for (final e in items) ...[
                          ListTile(
                            onTap: () => _edit(e),
                            leading: Avatar(first: '${e['firstName'] ?? ''}', last: '${e['lastName'] ?? ''}'),
                            title: Text(fullName(e['firstName'], e['lastName']), style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text([
                              '${e['email'] ?? ''}',
                              if ('${e['jobTitle'] ?? ''}'.isNotEmpty) '${e['jobTitle']}',
                              if (e['department'] is Map) '${e['department']['name']}' else if (e['department'] is String) '${e['department']}',
                              if ('${e['phoneExt'] ?? ''}'.isNotEmpty) '☎ ${e['phoneExt']}',
                            ].join(' · ')),
                            trailing: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              StatusPill(context.t('role.${e['role'] ?? 'employee'}'), e['role'] == 'employee' ? PillTone.grey : PillTone.mint),
                              StatusPill(context.t(e['isActive'] == false ? 'adm.inactive' : 'adm.active'),
                                  e['isActive'] == false ? PillTone.red : PillTone.green),
                              PopupMenuButton<String>(
                                onSelected: (v) => v == 'edit' ? _edit(e) : _toggle(e),
                                itemBuilder: (_) => [
                                  PopupMenuItem(value: 'edit', child: Text(context.t('adm.edit'))),
                                  PopupMenuItem(
                                    value: 'toggle',
                                    child: Text(context.t(e['isActive'] == false ? 'adm.reactivate' : 'adm.deactivate')),
                                  ),
                                ],
                              ),
                            ]),
                          ),
                          if (e != items.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
    ]);
  }
}

class _EmployeeForm extends StatefulWidget {
  const _EmployeeForm({this.item, required this.depts});
  final Map<String, dynamic>? item;
  final List<Map<String, dynamic>> depts;

  @override
  State<_EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends State<_EmployeeForm> {
  late final Map<String, TextEditingController> _c = {
    for (final k in ['firstName', 'lastName', 'email', 'jobTitle', 'phoneExt', 'mobilePhone'])
      k: TextEditingController(text: '${widget.item?[k] ?? ''}'),
  };
  final _password = TextEditingController();
  late String _role = (widget.item?['role'] ?? 'employee') as String;
  late String? _dept = widget.item?['departmentId'] as String?;
  late String _lang = (widget.item?['language'] ?? 'fr') as String;
  bool _busy = false;

  bool get _valid =>
      _c['firstName']!.text.trim().isNotEmpty &&
      _c['lastName']!.text.trim().isNotEmpty &&
      _c['email']!.text.contains('@') &&
      (_password.text.isEmpty || _password.text.length >= 8);

  Future<void> _save() async {
    setState(() => _busy = true);
    final body = <String, dynamic>{
      for (final e in _c.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      'role': _role,
      'language': _lang,
      if (_dept != null) 'departmentId': _dept,
      if (_password.text.isNotEmpty) 'password': _password.text,
    };
    try {
      if (widget.item == null) {
        await context.api.post('/admin/employees', body);
      } else {
        await context.api.patch('/admin/employees/${widget.item!['id']}', body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        context.toastError(e);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget f(String k, String label, {TextInputType? type}) => TextField(
          controller: _c[k],
          keyboardType: type,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        );
    return AlertDialog(
      title: Text(context.t(widget.item == null ? 'adm.employees.new' : 'adm.employees.edit')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: f('firstName', '${context.t('adm.firstName')} *')),
              const SizedBox(width: 12),
              Expanded(child: f('lastName', '${context.t('adm.lastName')} *')),
            ]),
            const SizedBox(height: 12),
            f('email', '${context.t('adm.email')} *', type: TextInputType.emailAddress),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _role,
                  decoration: InputDecoration(labelText: context.t('adm.role')),
                  items: [for (final r in ['employee', 'security', 'admin']) DropdownMenuItem(value: r, child: Text(context.t('role.$r')))],
                  onChanged: (v) => setState(() => _role = v ?? 'employee'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  value: widget.depts.any((d) => d['id'] == _dept) ? _dept : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: context.t('adm.department')),
                  items: [
                    DropdownMenuItem(value: null, child: Text(context.t('common.none'))),
                    for (final d in widget.depts)
                      DropdownMenuItem(value: d['id'] as String?, child: Text('${d['name']}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _dept = v),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            f('jobTitle', context.t('adm.jobTitle')),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: f('phoneExt', context.t('adm.phone'), type: TextInputType.phone)),
              const SizedBox(width: 12),
              Expanded(child: f('mobilePhone', context.t('profile.mobilePhone'), type: TextInputType.phone)),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: I18n.builtins.contains(_lang) ? _lang : 'fr',
                  decoration: InputDecoration(labelText: context.t('common.language')),
                  items: [for (final l in I18n.builtins) DropdownMenuItem(value: l, child: Text(l.toUpperCase()))],
                  onChanged: (v) => setState(() => _lang = v ?? 'fr'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _password,
                  obscureText: true,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: context.t('adm.employees.password'),
                    errorText: _password.text.isNotEmpty && _password.text.length < 8 ? '≥ 8' : null,
                  ),
                ),
              ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.t('adm.cancel'))),
        FilledButton(onPressed: _valid && !_busy ? _save : null, child: Text(context.t('adm.save'))),
      ],
    );
  }
}
