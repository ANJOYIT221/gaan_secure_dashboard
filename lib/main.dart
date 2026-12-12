import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'api/api.dart';
import 'core/config.dart';
import 'core/i18n.dart';
import 'core/theme.dart';
import 'state/auth.dart';
import 'state/live.dart';
import 'state/sound.dart';
import 'ui/call_overlay.dart';
import 'ui/emergency_overlay.dart';
import 'ui/login.dart';
import 'ui/shell.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
  final api = Api();
  final i18n = I18n(() => api.dio);
  await i18n.init();
  i18n.loadLanguages();
  final auth = AuthController(api, i18n);
  final live = LiveController(api, auth, SoundService());
  auth.restore();

  runApp(MultiProvider(
    providers: [
      Provider.value(value: api),
      ChangeNotifierProvider.value(value: i18n),
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: live),
    ],
    child: I18nScope(i18n: i18n, child: const GaanApp()),
  ));
}

class GaanApp extends StatelessWidget {
  const GaanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final i18n = context.watch<I18n>();
    return MaterialApp(
      title: 'GAAN Secure',
      debugShowCheckedModeBanner: false,
      theme: buildOcfTheme(),
      locale: i18n.locale,
      supportedLocales: const [
        Locale('fr'), Locale('en'), Locale('de'), Locale('es'), Locale('it'), Locale('pt'), Locale('nl'),
        Locale('pl'), Locale('ro'), Locale('tr'), Locale('ar'), Locale('he'), Locale('fa'), Locale('ur'),
        Locale('ru'), Locale('uk'), Locale('zh'), Locale('ja'), Locale('ko'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Les overlays (appel, secours) sont posés au-dessus du Navigator :
      // ils couvrent aussi les dialogues ouverts.
      builder: (context, child) => Directionality(
        textDirection: i18n.direction,
        child: _Overlays(child: child ?? const SizedBox()),
      ),
      home: const _Root(),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return switch (auth.status) {
      AuthStatus.signedIn => const Shell(),
      AuthStatus.signedOut => const LoginScreen(),
      AuthStatus.starting || AuthStatus.offline => _Splash(offline: auth.status == AuthStatus.offline),
    };
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.offline});
  final bool offline;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: Ocf.darkGradient),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/ocf_logo_white.png', height: 48),
              const SizedBox(height: 32),
              const CircularProgressIndicator(color: Ocf.lime),
              if (offline) ...[
                const SizedBox(height: 20),
                Text(context.t('x.networkError'), style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.read<AuthController>().restore(),
                  child: Text(context.t('x.retry')),
                ),
              ],
            ]),
          ),
        ),
      );
}

class _Overlays extends StatelessWidget {
  const _Overlays({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveController>();
    final emergency = live.emergency != null;
    final call = !emergency && live.calls.isNotEmpty ? live.calls.first : null;
    return Stack(children: [
      child,
      if (call != null)
        Positioned.fill(
          child: _OverlayHost(
            key: const ValueKey('call'),
            child: CallOverlay(key: ValueKey(call['call_id']), call: call, queued: live.calls.length),
          ),
        ),
      if (emergency) const Positioned.fill(child: _OverlayHost(key: ValueKey('emg'), child: EmergencyOverlay())),
    ]);
  }
}

/// Donne à un overlay son propre Navigator et ScaffoldMessenger (dialogues, toasts).
class _OverlayHost extends StatefulWidget {
  const _OverlayHost({super.key, required this.child});
  final Widget child;

  @override
  State<_OverlayHost> createState() => _OverlayHostState();
}

class _OverlayHostState extends State<_OverlayHost> {
  late final ValueNotifier<Widget> _child = ValueNotifier(widget.child);

  @override
  void didUpdateWidget(_OverlayHost old) {
    super.didUpdateWidget(old);
    // La route est créée une seule fois : on lui transmet le nouveau contenu.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _child.value = widget.child;
    });
  }

  @override
  void dispose() {
    _child.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
        child: Navigator(
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, __, ___) => Scaffold(
              backgroundColor: Colors.transparent,
              body: ValueListenableBuilder<Widget>(valueListenable: _child, builder: (_, w, __) => w),
            ),
            transitionDuration: Duration.zero,
          ),
        ),
      );
}
