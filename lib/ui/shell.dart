import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../screens/admin_audit.dart';
import '../screens/admin_directory.dart';
import '../screens/admin_integrations.dart';
import '../screens/admin_kiosks.dart';
import '../screens/admin_org.dart';
import '../screens/admin_settings.dart';
import '../screens/admin_translations.dart';
import '../screens/alerts.dart';
import '../screens/announce.dart';
import '../screens/badges.dart';
import '../screens/dashboard.dart';
import '../screens/journal.dart';
import '../screens/my_day.dart';
import '../screens/my_visits.dart';
import '../screens/profile.dart';
import '../state/auth.dart';
import '../state/live.dart';
import 'login.dart';
import 'widgets.dart';

class NavItem {
  const NavItem(this.id, this.labelKey, this.icon, this.builder);
  final String id;
  final String labelKey;
  final IconData icon;
  final WidgetBuilder builder;
}

/// Coquille : barre latérale (tablette/bureau) ou barre du bas (téléphone),
/// barre du haut, pages selon le rôle.
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Permet aux écrans de changer de page (ex. raccourci « Annoncer »).
  static void go(BuildContext context, String id) => context.findAncestorStateOfType<_ShellState>()?._go(id);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String? _current;
  final _visited = <String>{};

  List<NavItem> _items(AuthController a) => [
        if (!a.isSecurity) ...[
          NavItem('myDay', 'nav.myDay', Icons.today_rounded, (_) => const MyDayScreen()),
          NavItem('announce', 'nav.announce', Icons.person_add_rounded, (_) => const AnnounceScreen()),
          NavItem('myVisits', 'nav.myVisits', Icons.history_rounded, (_) => const MyVisitsScreen()),
        ],
        if (a.isSecurity) ...[
          NavItem('dashboard', 'nav.dashboard', Icons.dashboard_rounded, (_) => const DashboardScreen()),
          NavItem('journal', 'nav.journal', Icons.list_alt_rounded, (_) => const JournalScreen()),
          NavItem('badges', 'nav.badges', Icons.badge_rounded, (_) => const BadgesScreen()),
          NavItem('alerts', 'nav.alerts', Icons.notifications_rounded, (_) => const AlertsScreen()),
          // L'API autorise tous les rôles à annoncer un visiteur (pour soi ou pour un collègue).
          NavItem('announce', 'nav.announce', Icons.person_add_rounded, (_) => const AnnounceScreen()),
        ],
        if (a.isAdmin) ...[
          NavItem('directory', 'nav.directory', Icons.groups_rounded, (_) => const DirectoryScreen()),
          NavItem('organisation', 'nav.organisation', Icons.apartment_rounded, (_) => const OrganisationScreen()),
          NavItem('kiosks', 'nav.kiosks', Icons.point_of_sale_rounded, (_) => const KiosksScreen()),
          NavItem('integrations', 'nav.integrations', Icons.hub_rounded, (_) => const IntegrationsScreen()),
          NavItem('translations', 'nav.translations', Icons.translate_rounded, (_) => const TranslationsScreen()),
          NavItem('audit', 'nav.audit', Icons.receipt_long_rounded, (_) => const AuditScreen()),
          NavItem('settings', 'nav.settings', Icons.settings_rounded, (_) => const SettingsScreen()),
        ],
      ];

  static final _profile = NavItem('profile', 'nav.profile', Icons.person_rounded, (_) => const ProfileScreen());

  void _go(String id) => setState(() => _current = id);

  // Barre latérale réduite (icônes seules), mémorisée sur l'appareil.
  bool _compact = AppConfig.sidebarCompact;

  void _toggleSidebar() {
    setState(() => _compact = !_compact);
    AppConfig.setSidebarCompact(_compact);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final items = _items(auth);
    final all = [...items, _profile];
    final current = all.firstWhere((e) => e.id == _current, orElse: () => items.first);
    _visited.add(current.id);

    final width = MediaQuery.sizeOf(context).width;
    final phone = width <= 600;

    // Garder l'état des pages déjà ouvertes.
    final body = IndexedStack(
      index: all.indexOf(current),
      children: [
        for (final it in all)
          _visited.contains(it.id) ? KeyedSubtree(key: ValueKey(it.id), child: it.builder(context)) : const SizedBox(),
      ],
    );

    final content = Column(children: [
      _TopBar(onProfile: () => _go('profile'), onAlerts: auth.isSecurity ? () => _go('alerts') : null, phone: phone),
      const _Banners(),
      Expanded(child: body),
    ]);

    if (phone) {
      final first = items.take(4).toList();
      final rest = items.skip(4).toList();
      final idx = first.indexWhere((e) => e.id == current.id);
      return Scaffold(
        body: SafeArea(bottom: false, child: content),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: Ocf.mint,
          selectedIndex: idx < 0 ? first.length : idx,
          onDestinationSelected: (i) {
            if (i < first.length) {
              _go(first[i].id);
            } else {
              _more(context, rest);
            }
          },
          destinations: [
            for (final it in first) NavigationDestination(icon: Icon(it.icon), label: context.t(it.labelKey)),
            NavigationDestination(icon: const Icon(Icons.more_horiz_rounded), label: context.t('nav.more')),
          ],
        ),
      );
    }

    return Scaffold(
      body: Row(children: [
        _SideBar(items: items, current: current.id, compact: _compact, onTap: _go, onToggle: _toggleSidebar),
        Expanded(child: SafeArea(left: false, child: content)),
      ]),
    );
  }

  void _more(BuildContext context, List<NavItem> rest) {
    final auth = context.read<AuthController>();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final it in [...rest, _profile])
            ListTile(
              leading: Icon(it.icon, color: Ocf.deepGreen),
              title: Text(c.t(it.labelKey)),
              onTap: () {
                Navigator.pop(c);
                _go(it.id);
              },
            ),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: Ocf.danger),
            title: Text(c.t('nav.logout')),
            onTap: () {
              Navigator.pop(c);
              auth.logout();
            },
          ),
        ]),
      ),
    );
  }
}

/// Barre latérale sombre.
/// Mode normal : icône avec le nom de la page dessous (plus large).
/// Mode réduit : icônes seules (nom en infobulle). Le choix est mémorisé.
class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.items,
    required this.current,
    required this.compact,
    required this.onTap,
    required this.onToggle,
  });
  final List<NavItem> items;
  final String current;
  final bool compact;
  final void Function(String) onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final faded = Colors.white.withValues(alpha: 0.7);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: compact ? 84 : 124,
      color: Ocf.ink,
      child: SafeArea(
        right: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 12),
            child: Image.asset('assets/images/ocf_mark_white.png', height: 34),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final it in items) ...[
                  if (_groupStart(it.id))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                      child: compact
                          ? Divider(color: Colors.white.withValues(alpha: 0.14))
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                context.t(it.id == 'dashboard' ? 'role.security' : 'role.admin').toUpperCase(),
                                maxLines: 1,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.4),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                    ),
                  _navTile(context, it),
                ],
              ],
            ),
          ),
          _footerButton(
            icon: compact ? Icons.keyboard_double_arrow_right_rounded : Icons.keyboard_double_arrow_left_rounded,
            label: compact ? '' : context.t('x.collapse'),
            tooltip: context.t(compact ? 'x.expand' : 'x.collapse'),
            color: faded,
            onTap: onToggle,
          ),
          _footerButton(
            icon: Icons.logout_rounded,
            label: compact ? '' : context.t('nav.logout'),
            tooltip: context.t('nav.logout'),
            color: faded,
            onTap: () => auth.logout(),
          ),
          const SizedBox(height: 10),
        ]),
      ),
    );
  }

  bool _groupStart(String id) => (id == 'dashboard' && items.first.id != 'dashboard') || id == 'directory';

  Widget _footerButton({
    required IconData icon,
    required String label,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Icon(icon, color: color),
                if (label.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600, height: 1.15)),
                ],
              ]),
            ),
          ),
        ),
      );

  Widget _navTile(BuildContext context, NavItem it) {
    final sel = it.id == current;
    final live = context.watch<LiveController>();
    final badge = it.id == 'alerts' ? live.openAlerts.length : 0;
    final label = context.t(it.labelKey);
    final icon = Badge(
      isLabelVisible: badge > 0,
      label: Text('$badge'),
      backgroundColor: Ocf.danger,
      child: Icon(it.icon, size: 26, color: sel ? Ocf.lime : Colors.white.withValues(alpha: 0.75)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: compact ? label : '',
        child: Material(
          color: sel ? Ocf.ink2 : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onTap(it.id),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: compact ? 12 : 10),
              alignment: Alignment.center,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                icon,
                if (!compact) ...[
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: sel ? Colors.white : Colors.white.withValues(alpha: 0.75),
                      fontSize: 11.5,
                      height: 1.15,
                      fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onProfile, required this.onAlerts, required this.phone});
  final VoidCallback onProfile;
  final VoidCallback? onAlerts;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final live = context.watch<LiveController>();
    return Container(
      padding: EdgeInsets.fromLTRB(phone ? 16 : 28, 12, phone ? 12 : 24, 8),
      child: Row(children: [
        if (phone) ...[Image.asset('assets/images/ocf_mark.png', height: 28), const SizedBox(width: 10)],
        Expanded(
          child: Text(
            context.t('common.greeting', {'name': auth.firstName}),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: phone ? 17 : 20, fontWeight: FontWeight.w700),
          ),
        ),
        if (!live.connected)
          Tooltip(
            message: context.t('x.offline'),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.cloud_off_rounded, color: Ocf.warning),
            ),
          ),
        AvailabilityMenu(compact: phone),
        if (onAlerts != null)
          IconButton(
            tooltip: context.t('nav.alerts'),
            onPressed: onAlerts,
            icon: Badge(
              isLabelVisible: live.openAlerts.isNotEmpty,
              label: Text('${live.openAlerts.length}'),
              backgroundColor: Ocf.danger,
              child: const Icon(Icons.notifications_rounded),
            ),
          ),
        if (!phone) ...[
          const SizedBox(width: 4),
          LanguageMenu(onSelected: (c) => auth.setLanguage(c)),
        ],
        const SizedBox(width: 6),
        InkWell(
          customBorder: const CircleBorder(),
          onTap: onProfile,
          child: Tooltip(
            message: context.t('nav.profile'),
            child: Avatar(first: auth.firstName, last: auth.lastName, size: 42, dark: true),
          ),
        ),
      ]),
    );
  }
}

/// Sélecteur de disponibilité coloré (PATCH /me).
class AvailabilityMenu extends StatelessWidget {
  const AvailabilityMenu({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final a = auth.availability;
    return PopupMenuButton<String>(
      tooltip: context.t('profile.availability'),
      onSelected: (v) async {
        try {
          await auth.updateMe({'availability': v});
        } catch (e) {
          if (context.mounted) context.toastError(e);
        }
      },
      itemBuilder: (_) => [
        for (final v in ['available', 'meeting', 'away'])
          PopupMenuItem(
            value: v,
            child: Row(children: [
              Icon(Icons.circle, size: 12, color: availabilityColor(v)),
              const SizedBox(width: 10),
              Text(context.t('availability.$v')),
            ]),
          ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Ocf.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 12, color: availabilityColor(a)),
          if (!compact) ...[
            const SizedBox(width: 8),
            Text(context.t('availability.$a'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          const Icon(Icons.expand_more_rounded, size: 18),
        ]),
      ),
    );
  }
}

class _Banners extends StatelessWidget {
  const _Banners();

  @override
  Widget build(BuildContext context) {
    final live = context.watch<LiveController>();
    if (!live.justEnded) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(color: Ocf.deepGreen, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        const Icon(Icons.check_circle_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(context.t('x.endedBanner'),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
