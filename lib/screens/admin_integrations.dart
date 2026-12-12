import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';
import 'admin_directory.dart' show asItems;
import 'admin_kiosks.dart' show showSecretOnce;

const integrationScopes = ['visitor-arrived', 'emergency'];

class IntegrationsScreen extends StatefulWidget {
  const IntegrationsScreen({super.key});

  @override
  State<IntegrationsScreen> createState() => _IntegrationsScreenState();
}

class _IntegrationsScreenState extends State<IntegrationsScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.api.get('/admin/integrations');
      if (mounted) {
        setState(() {
        _items = asItems(r);
        _error = null;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _showSecret(dynamic r) async {
    final s = r is Map ? '${r['secret'] ?? ''}' : '';
    if (s.isNotEmpty && mounted) {
      await showSecretOnce(context, title: context.t('adm.integrations.title'), secret: s, warning: context.t('adm.secretOnce'));
    }
    _load();
  }

  Future<void> _edit([Map<String, dynamic>? it]) async {
    final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _IntegrationForm(item: it));
    if (r == null || !mounted) return;
    try {
      if (it == null) {
        await _showSecret(await context.api.post('/admin/integrations', r));
      } else {
        await context.api.patch('/admin/integrations/${it['id']}', r);
        _load();
      }
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  Future<void> _action(Map<String, dynamic> it, String a) async {
    final api = context.api;
    try {
      if (a == 'edit') return _edit(it);
      if (a == 'rotate') {
        if (!await confirmDialog(context, title: context.t('adm.rotateSecret'), message: '${it['name']}')) return;
        await _showSecret(await api.post('/admin/integrations/${it['id']}/rotate-secret'));
      }
      if (a == 'revoke') {
        if (!mounted || !await confirmDialog(context, title: context.t('adm.revoke'), message: '${it['name']}', danger: true)) return;
        await api.delete('/admin/integrations/${it['id']}');
        _load();
      }
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScroll(onRefresh: _load, children: [
      PageHeader(
        title: context.t('adm.integrations.title'),
        subtitle: context.t('adm.integrations.sub'),
        actions: [FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add_rounded), label: Text(context.t('adm.integrations.new')))],
      ),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : _items!.isEmpty
                    ? EmptyState(context.t('adm.integrations.none'), icon: Icons.hub_rounded)
                    : Column(children: [
                        for (final it in _items!) ...[
                          Builder(builder: (_) {
                            final revoked = it['revokedAt'] != null || it['isActive'] == false;
                            final scopes = ((it['scopes'] as List?) ?? []).map((e) => '$e').toList();
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: revoked ? const Color(0xFFEDF0EC) : Ocf.mint,
                                child: Icon(Icons.hub_rounded, color: revoked ? Ocf.muted : Ocf.deepGreen),
                              ),
                              title: Text('${it['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text([
                                '${context.t('adm.integrations.scopes')}: ${scopes.join(', ')}',
                                if (it['createdAt'] != null) '${context.t('adm.created')} ${fmtDateTime(it['createdAt'])}',
                              ].join(' · ')),
                              trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                                StatusPill(context.t(revoked ? 'adm.revoked' : 'adm.active'), revoked ? PillTone.grey : PillTone.green),
                                if (!revoked)
                                  PopupMenuButton<String>(
                                    onSelected: (a) => _action(it, a),
                                    itemBuilder: (_) => [
                                      PopupMenuItem(value: 'edit', child: Text(context.t('adm.edit'))),
                                      PopupMenuItem(value: 'rotate', child: Text(context.t('adm.rotateSecret'))),
                                      PopupMenuItem(value: 'revoke', child: Text(context.t('adm.revoke'))),
                                    ],
                                  ),
                              ]),
                            );
                          }),
                          if (it != _items!.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
    ]);
  }
}

class _IntegrationForm extends StatefulWidget {
  const _IntegrationForm({this.item});
  final Map<String, dynamic>? item;

  @override
  State<_IntegrationForm> createState() => _IntegrationFormState();
}

class _IntegrationFormState extends State<_IntegrationForm> {
  late final _name = TextEditingController(text: '${widget.item?['name'] ?? ''}');
  late final Set<String> _scopes = {...((widget.item?['scopes'] as List?) ?? integrationScopes).map((e) => '$e')};

  @override
  Widget build(BuildContext context) {
    final valid = _name.text.trim().isNotEmpty && _scopes.isNotEmpty;
    return AlertDialog(
      title: Text(context.t(widget.item == null ? 'adm.integrations.new' : 'adm.edit')),
      content: SizedBox(
        width: 440,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _name, autofocus: true, decoration: InputDecoration(labelText: context.t('adm.name')), onChanged: (_) => setState(() {})),
          const SizedBox(height: 16),
          Text(context.t('adm.integrations.scopes'), style: const TextStyle(color: Ocf.muted, fontWeight: FontWeight.w600)),
          for (final s in integrationScopes)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _scopes.contains(s),
              title: Text(s, style: const TextStyle(fontFamily: 'monospace')),
              onChanged: (v) => setState(() => v == true ? _scopes.add(s) : _scopes.remove(s)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('adm.cancel'))),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, {'name': _name.text.trim(), 'scopes': _scopes.toList()}) : null,
          child: Text(context.t('adm.save')),
        ),
      ],
    );
  }
}
