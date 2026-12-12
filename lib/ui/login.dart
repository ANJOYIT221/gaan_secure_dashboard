import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../state/auth.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  Future<void> _submit() async {
    if (_busy || _email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthController>().login(_email.text, _password.text);
    } catch (e) {
      final code = Api.status(e);
      if (mounted) {
        setState(() => _error = (code == 401 || code == 400) ? context.t('login.error') : Api.message(e, context.i18n));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editServer() async {
    final v = await promptDialog(context,
        title: context.t('x.server'), label: context.t('x.serverHint'), initial: AppConfig.origin, required: true);
    if (v == null || !mounted) return;
    await AppConfig.setOrigin(v);
    if (!mounted) return;
    await context.read<Api>().rebuild();
    if (mounted) {
      context.i18n.loadLanguages();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final form = _form(context);
    return Scaffold(
      body: wide
          ? Row(children: [
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(gradient: Ocf.darkGradient),
                  padding: const EdgeInsets.all(48),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Image.asset('assets/images/ocf_logo_white.png', height: 48),
                    const Spacer(),
                    Text(context.t('app.name'),
                        style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800, letterSpacing: -1.5)),
                    const SizedBox(height: 10),
                    Text(context.t('app.tagline'), style: const TextStyle(color: Ocf.lime, fontSize: 20, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Image.asset('assets/images/gaan_light.png', height: 28),
                  ]),
                ),
              ),
              Expanded(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(40), child: form))),
            ])
          : SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    Image.asset('assets/images/ocf_logo.png', height: 40),
                    const SizedBox(height: 28),
                    form,
                    const SizedBox(height: 28),
                    Image.asset('assets/images/gaan_dark.png', height: 22),
                  ]),
                ),
              ),
            ),
    );
  }

  Widget _form(BuildContext context) {
    final i18n = context.i18n;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(context.t('login.title'),
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            ),
            LanguageMenu(onSelected: (c) => context.read<AuthController>().setLanguage(c)),
          ]),
          const SizedBox(height: 4),
          Text(context.t('login.subtitle'), style: const TextStyle(color: Ocf.muted, fontSize: 16)),
          const SizedBox(height: 28),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email, AutofillHints.username],
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.t('login.email'), prefixIcon: const Icon(Icons.mail_outline_rounded)),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _password,
            obscureText: _hide,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: context.t('login.password'),
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _hide = !_hide),
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFBE0E1), borderRadius: BorderRadius.circular(12)),
              child: Text(_error!, style: const TextStyle(color: Ocf.dangerDark, fontWeight: FontWeight.w600)),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(context.t('login.submit')),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.window_rounded),
              label: Text('${context.t('login.sso')} · ${context.t('login.ssoSoon')}'),
            ),
          ),
          const SizedBox(height: 18),
          TextButton.icon(
            onPressed: _editServer,
            icon: const Icon(Icons.dns_outlined, size: 18),
            label: Text(i18n.t('x.serverAt', {'host': Uri.tryParse(AppConfig.origin)?.host ?? AppConfig.origin}),
                style: const TextStyle(color: Ocf.muted, fontWeight: FontWeight.w500)),
          ),
        ]),
      ),
    );
  }
}

/// Sélecteur de langue (langues livrées + langues IA de l'API).
class LanguageMenu extends StatelessWidget {
  const LanguageMenu({super.key, required this.onSelected, this.dark = false});
  final void Function(String code) onSelected;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final i18n = context.i18n;
    return PopupMenuButton<String>(
      tooltip: context.t('common.language'),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final l in i18n.languages)
          PopupMenuItem(
            value: l.code,
            child: Row(children: [
              SizedBox(width: 34, child: Text(l.code.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, color: Ocf.muted))),
              Expanded(child: Text(l.nativeName)),
              if (l.code == i18n.lang) const Icon(Icons.check_rounded, color: Ocf.deepGreen, size: 18),
              if (l.origin != 'builtin') const Icon(Icons.auto_awesome_rounded, color: Ocf.muted, size: 16),
            ]),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: dark ? Ocf.ink2 : Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: dark ? Colors.transparent : Ocf.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.translate_rounded, size: 18, color: dark ? Colors.white : Ocf.ink),
          const SizedBox(width: 6),
          Text(i18n.lang.toUpperCase(), style: TextStyle(fontWeight: FontWeight.w800, color: dark ? Colors.white : Ocf.ink)),
          if (i18n.translating) ...[
            const SizedBox(width: 6),
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ]),
      ),
    );
  }
}
