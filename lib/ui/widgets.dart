import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/live.dart';

/// Rend `I18n` disponible et reconstruit les widgets au changement de langue.
class I18nScope extends InheritedNotifier<I18n> {
  const I18nScope({super.key, required I18n i18n, required super.child}) : super(notifier: i18n);
}

extension Tr on BuildContext {
  I18n get i18n => dependOnInheritedWidgetOfExactType<I18nScope>()!.notifier!;
  String t(String key, [Map<String, Object?> p = const {}]) => i18n.t(key, p);
  Api get api => read<Api>();

  void toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: error ? Ocf.dangerDark : Ocf.ink,
      ));
  }

  void toastError(Object e) => toast(Api.message(e, i18n), error: true);

  bool get isPhone => MediaQuery.sizeOf(this).width <= 600;
}

// Mise en page -----------------------------------------------------------------

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: Ocf.softShadow,
        ),
        padding: padding,
        child: child,
      );
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.trailing, this.count});
  final String text;
  final Widget? trailing;
  final int? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: text),
              if (count != null)
                TextSpan(text: '  $count', style: const TextStyle(color: Ocf.muted, fontWeight: FontWeight.w600)),
            ]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final phone = context.isPhone;
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: TextStyle(
              fontSize: phone ? 26 : 34, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.1)),
      if (subtitle != null) ...[
        const SizedBox(height: 6),
        Text(subtitle!, style: const TextStyle(color: Ocf.muted, fontSize: 15)),
      ],
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: phone || actions.isEmpty
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: head),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ]),
    );
  }
}

/// Page défilante avec marges standard et pull-to-refresh.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final pad = context.isPhone ? 16.0 : 28.0;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 24),
      children: children,
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, color: Ocf.deepGreen, child: list);
  }
}

class Overtitle extends StatelessWidget {
  const Overtitle(this.text, {super.key, this.color = Ocf.muted});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: color));
}

// Boutons ------------------------------------------------------------------------

/// Action principale en dégradé de marque (une seule par écran).
class BrandButton extends StatelessWidget {
  const BrandButton({super.key, required this.label, this.icon, this.onPressed, this.big = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: Ocf.brandGradient, borderRadius: BorderRadius.circular(16)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: big ? 64 : 48),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: big ? 28 : 20, vertical: 12),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (icon != null) ...[Icon(icon, color: Ocf.ink, size: big ? 26 : 20), const SizedBox(width: 10)],
                  Flexible(
                    child: Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Ocf.ink, fontWeight: FontWeight.w800, fontSize: big ? 20 : 15)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

ButtonStyle dangerStyle() => FilledButton.styleFrom(backgroundColor: Ocf.danger, foregroundColor: Colors.white);

// Pastilles ----------------------------------------------------------------------

enum PillTone { green, orange, red, grey, mint }

class StatusPill extends StatelessWidget {
  const StatusPill(this.label, this.tone, {super.key});
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PillTone.green => (const Color(0xFFDDF3D6), const Color(0xFF1E7A36)),
      PillTone.orange => (const Color(0xFFFDEFD3), const Color(0xFF9A5A00)),
      PillTone.red => (const Color(0xFFFBE0E1), Ocf.dangerDark),
      PillTone.grey => (const Color(0xFFEDF0EC), Ocf.muted),
      PillTone.mint => (Ocf.mint, Ocf.deepGreen),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12.5)),
      ]),
    );
  }
}

PillTone visitTone(String? s) => switch (s) {
      'on_site' => PillTone.green,
      'ending_soon' => PillTone.orange,
      'overdue' || 'badge_not_returned' => PillTone.red,
      'expected' => PillTone.mint,
      _ => PillTone.grey,
    };

PillTone badgeTone(String? s) => switch (s) {
      'available' => PillTone.mint,
      'on_site' => PillTone.green,
      'away' => PillTone.orange,
      'not_returned' || 'lost' => PillTone.red,
      _ => PillTone.grey,
    };

Widget visitPill(BuildContext c, String? s) => StatusPill(c.t('vstatus.${s ?? 'closed'}'), visitTone(s));
Widget badgePill(BuildContext c, String? s) => StatusPill(c.t('bstatus.${s ?? 'disabled'}'), badgeTone(s));

Color availabilityColor(String a) => switch (a) {
      'available' => Ocf.green,
      'meeting' => Ocf.warning,
      _ => Ocf.danger,
    };

// Divers -------------------------------------------------------------------------

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.first, this.last, this.size = 40, this.dark = false});
  final String? first, last;
  final double size;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: dark ? Ocf.ink2 : Ocf.mint, shape: BoxShape.circle),
        child: Text(initials(first, last),
            style: TextStyle(
                color: dark ? Ocf.lime : Ocf.deepGreen, fontWeight: FontWeight.w800, fontSize: size * 0.38)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_rounded});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Column(children: [
          Icon(icon, size: 36, color: Ocf.line),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Ocf.muted)),
        ]),
      );
}

class ErrorBox extends StatelessWidget {
  const ErrorBox({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, size: 36, color: Ocf.muted),
          const SizedBox(height: 8),
          Text(Api.message(error, context.i18n), textAlign: TextAlign.center),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: Text(context.t('x.retry'))),
          ],
        ]),
      );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(color: Ocf.deepGreen)),
      );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 150, child: Text(label, style: const TextStyle(color: Ocf.muted, fontSize: 14))),
          Expanded(child: Text(value.isEmpty ? '—' : value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

/// Recharge automatiquement quand `LiveController.dataTick` change.
mixin LiveReload<T extends StatefulWidget> on State<T> {
  LiveController? _live;

  void onLiveTick();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = context.read<LiveController>();
    if (!identical(l, _live)) {
      _live?.dataTick.removeListener(onLiveTick);
      _live = l..dataTick.addListener(onLiveTick);
    }
  }

  @override
  void dispose() {
    _live?.dataTick.removeListener(onLiveTick);
    super.dispose();
  }
}

// Dialogues ----------------------------------------------------------------------

Future<bool> confirmDialog(BuildContext context,
    {required String title, String? message, String? confirm, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.t('sec.cancel'))),
        FilledButton(
          style: danger ? dangerStyle() : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm ?? c.t('sec.confirm')),
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> promptDialog(BuildContext context,
    {required String title, required String label, String initial = '', bool required = false, int maxLines = 1}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final ok = !required || ctrl.text.trim().isNotEmpty;
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: maxLines,
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => set(() {}),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(c.t('sec.cancel'))),
          FilledButton(onPressed: ok ? () => Navigator.pop(c, ctrl.text.trim()) : null, child: Text(c.t('sec.confirm'))),
        ],
      );
    }),
  );
}

/// Panneau de détail : feuille latérale sur tablette, plein écran sur téléphone.
Future<T?> showDetailPanel<T>(BuildContext context, WidgetBuilder builder) {
  if (context.isPhone) {
    return Navigator.of(context).push<T>(MaterialPageRoute(builder: builder, fullscreenDialog: true));
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'close',
    barrierColor: Ocf.ink.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (c, a, b) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Material(
        color: Ocf.bg,
        elevation: 12,
        child: SizedBox(width: 560, height: double.infinity, child: builder(c)),
      ),
    ),
    transitionBuilder: (c, a, b, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

/// Icônes des services : l'API stocke un nom Material Symbols.
const Map<String, IconData> deptIcons = {
  'apartment': Icons.apartment_rounded,
  'business': Icons.business_rounded,
  'factory': Icons.factory_rounded,
  'precision_manufacturing': Icons.precision_manufacturing_rounded,
  'engineering': Icons.engineering_rounded,
  'science': Icons.science_rounded,
  'biotech': Icons.biotech_rounded,
  'build': Icons.build_rounded,
  'construction': Icons.construction_rounded,
  'handyman': Icons.handyman_rounded,
  'inventory': Icons.inventory_2_rounded,
  'inventory_2': Icons.inventory_2_rounded,
  'warehouse': Icons.warehouse_rounded,
  'local_shipping': Icons.local_shipping_rounded,
  'truck': Icons.local_shipping_rounded,
  'shopping': Icons.shopping_cart_rounded,
  'shopping_cart': Icons.shopping_cart_rounded,
  'storefront': Icons.storefront_rounded,
  'payments': Icons.payments_rounded,
  'account_balance': Icons.account_balance_rounded,
  'euro': Icons.euro_rounded,
  'groups': Icons.groups_rounded,
  'badge': Icons.badge_rounded,
  'health': Icons.health_and_safety_rounded,
  'health_and_safety': Icons.health_and_safety_rounded,
  'medical_services': Icons.medical_services_rounded,
  'security': Icons.security_rounded,
  'shield': Icons.shield_rounded,
  'computer': Icons.computer_rounded,
  'dns': Icons.dns_rounded,
  'support_agent': Icons.support_agent_rounded,
  'campaign': Icons.campaign_rounded,
  'verified': Icons.verified_rounded,
  'eco': Icons.eco_rounded,
  'bolt': Icons.bolt_rounded,
  'school': Icons.school_rounded,
  'gavel': Icons.gavel_rounded,
  'restaurant': Icons.restaurant_rounded,
  'cleaning_services': Icons.cleaning_services_rounded,
  'person': Icons.person_rounded,
};

IconData deptIcon(String? name) => deptIcons[name] ?? Icons.apartment_rounded;
