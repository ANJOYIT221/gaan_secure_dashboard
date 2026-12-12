import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../ui/widgets.dart';
import 'admin_directory.dart' show asItems;

/// Affiche un secret (clé de borne, secret d'intégration) une seule fois, avec « Copier ».
Future<void> showSecretOnce(BuildContext context, {required String title, required String secret, required String warning}) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.key_rounded, color: Ocf.deepGreen, size: 36),
        title: Text(title),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFDEFD3), borderRadius: BorderRadius.circular(12)),
              child: Text(warning, style: const TextStyle(color: Color(0xFF9A5A00), fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Ocf.ink, borderRadius: BorderRadius.circular(12)),
              child: SelectableText(secret, style: const TextStyle(color: Ocf.lime, fontFamily: 'monospace', fontSize: 15)),
            ),
          ]),
        ),
        actions: [
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: secret));
              if (c.mounted) c.toast(c.t('x.copied'));
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text(c.t('adm.copy')),
          ),
          FilledButton(onPressed: () => Navigator.pop(c), child: Text(c.t('x.close'))),
        ],
      ),
    );

class KiosksScreen extends StatefulWidget {
  const KiosksScreen({super.key});

  @override
  State<KiosksScreen> createState() => _KiosksScreenState();
}

class _KiosksScreenState extends State<KiosksScreen> {
  List<Map<String, dynamic>>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.api.get('/admin/kiosks');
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

  Future<void> _showKey(dynamic r) async {
    final key = r is Map ? '${r['apiKey'] ?? r['key'] ?? ''}' : '';
    if (key.isNotEmpty && mounted) {
      await showSecretOnce(context, title: context.t('adm.kiosks.key'), secret: key, warning: context.t('adm.keyOnce'));
    }
    _load();
  }

  Future<void> _create() async {
    final name = await promptDialog(context, title: context.t('adm.kiosks.new'), label: context.t('adm.name'), required: true);
    if (name == null || name.isEmpty || !mounted) return;
    try {
      await _showKey(await context.api.post('/admin/kiosks', {'name': name}));
    } catch (e) {
      if (mounted) context.toastError(e);
    }
  }

  Future<void> _action(Map<String, dynamic> k, String a) async {
    final api = context.api;
    try {
      switch (a) {
        case 'rename':
          final name = await promptDialog(context, title: context.t('adm.edit'), label: context.t('adm.name'), initial: '${k['name']}', required: true);
          if (name == null || name.isEmpty) return;
          await api.patch('/admin/kiosks/${k['id']}', {'name': name});
          _load();
        case 'rotate':
          if (!await confirmDialog(context, title: context.t('adm.rotate'), message: '${k['name']}')) return;
          await _showKey(await api.post('/admin/kiosks/${k['id']}/rotate-key'));
        case 'revoke':
          if (!await confirmDialog(context, title: context.t('adm.revoke'), message: '${k['name']}', danger: true)) return;
          await api.delete('/admin/kiosks/${k['id']}');
          _load();
        case 'purge':
          if (!mounted) return;
          if (!await confirmDialog(context,
              title: context.t('adm.delete'),
              message: '${context.t('adm.kiosks.deleteConfirm', {'name': k['name']})}\n${context.t('x.forever')}',
              danger: true)) {
            return;
          }
          await api.delete('/admin/kiosks/${k['id']}/purge');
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
        title: context.t('adm.kiosks.title'),
        subtitle: context.t('adm.kiosks.sub'),
        actions: [FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded), label: Text(context.t('adm.kiosks.new')))],
      ),
      AppCard(
        padding: const EdgeInsets.all(8),
        child: _error != null && _items == null
            ? ErrorBox(error: _error!, onRetry: _load)
            : _items == null
                ? const Loading()
                : _items!.isEmpty
                    ? EmptyState(context.t('adm.kiosks.none'), icon: Icons.point_of_sale_rounded)
                    : Column(children: [
                        for (final k in _items!) ...[
                          _row(k),
                          if (k != _items!.last) const Divider(indent: 72),
                        ],
                      ]),
      ),
    ]);
  }

  Widget _row(Map<String, dynamic> k) {
    final revoked = k['revokedAt'] != null || k['isActive'] == false || k['revoked'] == true;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: revoked ? const Color(0xFFEDF0EC) : Ocf.mint,
        child: Icon(Icons.point_of_sale_rounded, color: revoked ? Ocf.muted : Ocf.deepGreen),
      ),
      title: Text('${k['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text([
        if (k['keyHint'] != null) '${context.t('adm.kiosks.key')} …${k['keyHint']}',
        if (k['lastSeenAt'] != null) '${context.t('adm.kiosks.lastSeen')} ${fmtDateTime(k['lastSeenAt'])}',
        if (k['appVersion'] != null || k['version'] != null) '${context.t('adm.kiosks.version')} ${k['appVersion'] ?? k['version']}',
        if (k['createdAt'] != null) '${context.t('adm.created')} ${fmtDateTime(k['createdAt'])}',
      ].join(' · ')),
      trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        StatusPill(context.t(revoked ? 'adm.revoked' : 'adm.active'), revoked ? PillTone.grey : PillTone.green),
        PopupMenuButton<String>(
          onSelected: (a) => _action(k, a),
          itemBuilder: (_) => [
            PopupMenuItem(value: 'rename', child: Text(context.t('adm.edit'))),
            if (!revoked) PopupMenuItem(value: 'rotate', child: Text(context.t('adm.rotate'))),
            if (!revoked) PopupMenuItem(value: 'revoke', child: Text(context.t('adm.revoke'))),
            if (revoked) PopupMenuItem(value: 'purge', child: Text(context.t('adm.delete'))),
          ],
        ),
      ]),
    );
  }
}
