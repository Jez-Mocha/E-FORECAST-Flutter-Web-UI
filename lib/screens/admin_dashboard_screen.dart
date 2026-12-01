import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart' show Iconsax;

import '../widgets/smart_text_form_field.dart';
import '../widgets/eforecast_mark.dart';

import '../landing/landing_widgets.dart' show ThemeToggleButton;
import '../models/auth_session.dart';
import '../models/billing_data.dart';
import '../models/electricity_provider.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';
import '../widgets/rate_source.dart';
import '../widgets/admin_rate_form.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/app_message.dart';
import 'home_screen.dart';

class _AdminBrand extends StatelessWidget {
  const _AdminBrand();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const EForecastMark(size: 38, radius: 10),
      const SizedBox(width: 10),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'E-FORECAST',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: .65),
          ),
        ),
      ),
    ],
  );
}

class _AdminMesh extends CustomPainter {
  const _AdminMesh(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(
      area,
      Paint()..color = dark ? const Color(0xFF0B1527) : const Color(0xFFEAF2FF),
    );
    final lights = [
      (
        const Alignment(-.78, -.65),
        dark ? const Color(0xFF203F6E) : const Color(0xFFB8D6FC),
      ),
      (
        const Alignment(.89, -.57),
        dark ? const Color(0xFF173C52) : const Color(0xFFB6E7F3),
      ),
      (
        const Alignment(.54, .91),
        dark ? const Color(0xFF23274D) : const Color(0xFFDADBFA),
      ),
    ];
    for (final (origin, color) in lights) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = RadialGradient(
            center: origin,
            radius: .8,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(area),
      );
    }
  }

  @override
  bool shouldRepaint(_AdminMesh oldDelegate) => oldDelegate.dark != dark;
}

class _FrostedChrome extends StatelessWidget {
  const _FrostedChrome({required this.child, required this.radius});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final corners = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF122742).withValues(alpha: dark ? .31 : .13),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: corners,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.surface.withValues(alpha: .93),
                  colors.surface.withValues(alpha: .72),
                ],
              ),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: .60),
              ),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

Color _metricAccent(BuildContext context, int page) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  const day = [
    Color(0xFF235FC2),
    Color(0xFF047483),
    Color(0xFF2C55AD),
    Color(0xFF5145AD),
  ];
  const night = [
    Color(0xFF8BBEFF),
    Color(0xFF70DEEA),
    Color(0xFF9BAFFF),
    Color(0xFFBFB0FF),
  ];
  return (dark ? night : day)[page - 1];
}

class _ClayAction extends StatefulWidget {
  const _ClayAction({
    required this.accent,
    required this.onTap,
    required this.child,
    this.selected = false,
    this.raised = true,
    this.radius = 20,
  });
  final Color accent;
  final VoidCallback onTap;
  final Widget child;
  final bool selected, raised;
  final double radius;

  @override
  State<_ClayAction> createState() => _ClayActionState();
}

class _ClayActionState extends State<_ClayAction> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = widget.accent;
    final radius = BorderRadius.circular(widget.radius);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final active = _hovered || _focused;
    return Semantics(
      button: true,
      selected: widget.selected ? true : null,
      child: AnimatedScale(
        duration: duration,
        scale: duration == Duration.zero
            ? 1
            : _pressed
            ? .985
            : 1,
        child: AnimatedContainer(
          duration: duration,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: widget.raised
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.alphaBlend(
                        Colors.white.withValues(alpha: dark ? .075 : .7),
                        colors.surface,
                      ),
                      Color.alphaBlend(
                        accent.withValues(alpha: widget.selected ? .20 : .12),
                        colors.surface,
                      ),
                    ],
                  )
                : null,
            color: !widget.raised && active
                ? accent.withValues(alpha: .12)
                : null,
            border: Border.all(
              color: _focused
                  ? accent
                  : widget.raised
                  ? accent.withValues(alpha: active ? .48 : .19)
                  : Colors.transparent,
              width: 2,
              strokeAlign: BorderSide.strokeAlignInside,
            ),
            boxShadow: widget.raised
                ? [
                    BoxShadow(
                      color: const Color(0xFF132751)
                          .withValues(alpha: dark ? .45 : .17),
                      blurRadius: _pressed
                          ? 7
                          : active
                          ? 24
                          : 17,
                      offset: Offset(
                        3,
                        _pressed
                            ? 3
                            : active
                            ? 10
                            : 7,
                      ),
                    ),
                    BoxShadow(
                      color: Colors.white.withValues(alpha: dark ? .07 : .87),
                      blurRadius: 10,
                      offset: const Offset(-3, -3),
                    ),
                  ]
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              mouseCursor: SystemMouseCursors.click,
              onTap: widget.onTap,
              onHover: (value) => setState(() => _hovered = value),
              onHighlightChanged: (value) => setState(() => _pressed = value),
              onFocusChange: (value) => setState(() => _focused = value),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _SculptedIcon extends StatelessWidget {
  const _SculptedIcon({required this.icon, required this.accent});
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = theme.colorScheme.surface;
    return Container(
      width: 43,
      height: 43,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: .11), base),
            Color.alphaBlend(accent.withValues(alpha: .34), base),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? .12 : .8),
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: dark ? .19 : .22),
            blurRadius: 9,
            offset: const Offset(2, 4),
          ),
        ],
      ),
      child: Icon(icon, size: 21, color: accent),
    );
  }
}

class _AdminReveal extends StatelessWidget {
  const _AdminReveal({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 230),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, value, child) => Transform.translate(
        offset: Offset(0, (1 - value) * 8),
        child: Opacity(opacity: .52 + .48 * value, child: child),
      ),
    );
  }
}

class _CoverageBand extends StatelessWidget {
  const _CoverageBand({
    required this.total,
    required this.current,
    required this.older,
  });
  final int total, current, older;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final segments = [
      (
        'Current billing period',
        current,
        dark ? const Color(0xFF71B4FF) : const Color(0xFF276BCE),
      ),
      (
        'Older verified rate',
        older,
        dark ? const Color(0xFF6DD5DC) : const Color(0xFF108894),
      ),
      (
        'Unavailable',
        (total - current - older).clamp(0, total),
        colors.outlineVariant,
      ),
    ];
    final track = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (_, count, color) in segments)
          if (count > 0)
            Expanded(
              flex: count,
              child: ColoredBox(color: color),
            ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Provider rate coverage',
          value: '$current current, $older older, $total providers',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 16,
              child: ColoredBox(
                color: colors.surfaceContainerHighest,
                child: MediaQuery.disableAnimationsOf(context)
                    ? track
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 340),
                        curve: Curves.easeOutCubic,
                        child: track,
                        builder: (_, value, child) => Transform.scale(
                          scaleX: value,
                          scaleY: 1,
                          alignment: AlignmentDirectional.centerStart.resolve(
                            Directionality.of(context),
                          ),
                          child: child,
                        ),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final (label, count, color) in segments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const SizedBox.square(dimension: 10),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(label)),
                Text(
                  '$count / $total',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.first,
    required this.last,
    required this.label,
    required this.kind,
    required this.date,
    required this.icon,
    required this.accent,
    required this.onTap,
  });
  final bool first, last;
  final String label, kind, date;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        PositionedDirectional(
          start: 16,
          top: first ? 21 : 0,
          bottom: last ? null : 0,
          height: last ? (first ? 0 : 21) : null,
          child: ColoredBox(
            color: colors.outlineVariant,
            child: const SizedBox(width: 1),
          ),
        ),
        ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 2),
          minLeadingWidth: 33,
          leading: DecoratedBox(
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                accent.withValues(alpha: .13),
                colors.surface,
              ),
              border: Border.all(color: accent.withValues(alpha: .25)),
              borderRadius: BorderRadius.circular(11),
            ),
            child: SizedBox.square(
              dimension: 33,
              child: Icon(icon, color: accent, size: 16),
            ),
          ),
          title: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text('$kind · $date'),
          trailing: Icon(
            AppIcons.chevronRight,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
          onTap: onTap,
        ),
      ],
    );
  }
}

typedef _Row = Map<String, dynamic>;
typedef _Collection<T> = ({List<T>? items, String? error});

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late Future<_Collection<_Row>> _users;
  late Future<_Collection<_Row>> _households;
  late Future<_Collection<_Row>> _consumption;
  late Future<_Collection<_Row>> _forecasts;
  late Future<_Collection<ProviderRate>> _rates;
  late Future<_Collection<ProviderRate>> _coverage;
  bool _accessDenied = false;
  static const _ratePageSize = 30;
  int _rateOffset = 0;

  bool get _canAccess =>
      !_accessDenied && ApiService.session?.role == AccountRole.admin;

  @override
  void initState() {
    super.initState();
    if (_canAccess) {
      _users = _load(ApiService.getAdminUsers);
      _households = _load(ApiService.getAdminHouseholds);
      _consumption = _load(ApiService.getAdminConsumption);
      _forecasts = _load(ApiService.getAdminForecasts);
      _rates = _load(_getRatePage);
      _coverage = _loadCoverage();
    }
  }

  Future<_Collection<ProviderRate>> _loadCoverage() => _load(
    () async => (await ApiService.getResidentialRates()).values.toList(),
  );

  Future<_Collection<T>> _load<T>(Future<List<T>> Function() request) async {
    try {
      return (items: await request(), error: null);
    } on ApiException catch (error) {
      _handleAccessError(error);
      return (items: null, error: error.message);
    } catch (_) {
      return (items: null, error: 'Could not load records. Please try again.');
    }
  }

  void _handleAccessError(ApiException error) {
    if (mounted && (error.statusCode == 401 || error.statusCode == 403)) {
      setState(() => _accessDenied = true);
    }
  }

  Future<void> _editBillingCycle(_Row row) async {
    if (!_canAccess || row['household_id'] is! int) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Theme(
        data: _dashboardTheme(context),
        child: _BillingCycleDialog(
          id: row['household_id'] as int,
          name: _text(row['household_name']),
          day: row['billing_cycle_day'] as int?,
          onAccessError: _handleAccessError,
        ),
      ),
    );
    if (!mounted || saved != true || !_canAccess) return;
    setState(() {
      _households = _load(ApiService.getAdminHouseholds);
    });
    showTemporaryMessage(context, 'Billing cycle saved.');
  }

  bool _addingRate = false;

  Future<void> _confirmDeleteUser(_Row data) async {
    if (!_canAccess ||
        data['role'] != 'HOUSEHOLD_USER' ||
        data['user_id'] is! int) {
      return;
    }
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Theme(
        data: _dashboardTheme(context),
        child: _DeleteUserDialog(
          userId: data['user_id'] as int,
          username: _text(data['username']),
          onAccessError: _handleAccessError,
        ),
      ),
    );
    if (!mounted || !_canAccess || deleted != true) return;
    setState(() {
      _users = _load(ApiService.getAdminUsers);
      _households = _load(ApiService.getAdminHouseholds);
      _consumption = _load(ApiService.getAdminConsumption);
      _forecasts = _load(ApiService.getAdminForecasts);
    });
    showTemporaryMessage(context, 'Household user deleted.');
  }

  Future<List<ProviderRate>> _getRatePage() =>
      ApiService.getAdminRates(limit: _ratePageSize, offset: _rateOffset);

  void _reloadRates() {
    setState(() {
      _rates = _load(_getRatePage);
    });
  }

  void _changeRatePage(int offset) {
    setState(() {
      _rateOffset = offset;
      _rates = _load(_getRatePage);
    });
  }

  void _signOut() {
    ApiService.logout();
    ThemeController.resetToLight();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
      (_) => false,
    );
  }

  static const _names = [
    'Overview',
    'User Management',
    'Household Monitoring',
    'Consumption Records',
    'Forecast Records',
    'Electricity Rates',
  ];
  static const _icons = [
    AppIcons.grid,
    AppIcons.users,
    AppIcons.households,
    AppIcons.meter,
    AppIcons.insights,
    AppIcons.electricity,
  ];
  static const _navy = Color(0xFF10243D);
  final _shell = GlobalKey<ScaffoldState>();
  final _scroll = ScrollController();
  int _page = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _openPage(int index) {
    _shell.currentState?.closeDrawer();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _page = index);
  }

  Widget _navigation() => Builder(
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return _FrostedChrome(
        radius: 24,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 20),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 6, 4, 28),
                child: _AdminBrand(),
              ),
              for (final (index, label) in _names.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _ClayAction(
                    selected: _page == index,
                    raised: _page == index,
                    radius: 13,
                    accent: colors.primary,
                    onTap: () => _openPage(index),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _icons[index],
                            size: 20,
                            color: _page == index
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _page == index
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  ThemeData _dashboardTheme(BuildContext context) {
    final theme = Theme.of(context);
    final dark = ThemeController.isDark;
    final colors = theme.colorScheme.copyWith(
      surface: dark ? const Color(0xFF17283C) : Colors.white,
      primary: dark ? const Color(0xFF9FCBFF) : const Color(0xFF174FA7),
      outlineVariant: dark ? const Color(0xFF354B65) : const Color(0xFFBFCFE4),
      surfaceContainerLow: dark
          ? const Color(0xFF172B42)
          : const Color(0xFFF0F6FF),
      surfaceContainerHighest: dark
          ? const Color(0xFF243D59)
          : const Color(0xFFE5EFFB),
      primaryContainer: dark
          ? const Color(0xFF234768)
          : const Color(0xFFDAEAFF),
      onPrimary: dark ? _navy : Colors.white,
    );
    return theme.copyWith(
      colorScheme: colors,
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = _dashboardTheme(context);
    final dark = theme.brightness == Brightness.dark;
    return Theme(
      data: theme,
      child: LayoutBuilder(
        builder: (context, size) {
          final desktop = size.maxWidth >= 1050;
          return Scaffold(
            key: _shell,
            backgroundColor: dark
                ? const Color(0xFF0C1929)
                : const Color(0xFFF3F6FA),
            drawer: _canAccess && !desktop
                ? Drawer(
                    backgroundColor: Colors.transparent,
                    child: _navigation(),
                  )
                : null,
            body: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(child: CustomPaint(painter: _AdminMesh(dark))),
                SafeArea(
                  child: Row(
                    children: [
                      if (_canAccess && desktop)
                        SizedBox(
                          width: 246,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
                            child: _navigation(),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                desktop ? 20 : 8,
                                desktop ? 16 : 8,
                                desktop ? 22 : 8,
                                0,
                              ),
                              child: _FrostedChrome(
                                radius: 18,
                                child: Column(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        children: [
                                          if (_canAccess && !desktop)
                                            IconButton(
                                              tooltip: 'Open navigation',
                                              icon: const Icon(AppIcons.menu),
                                              onPressed: () => _shell
                                                  .currentState
                                                  ?.openDrawer(),
                                            ),
                                          Expanded(
                                            child: desktop && _canAccess
                                                ? Text(
                                                    _page == 0
                                                        ? 'Administration'
                                                        : 'Administration / ${_names[_page]}',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  )
                                                : const Align(
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: _AdminBrand(),
                                                    ),
                                                  ),
                                          ),
                                          if (_canAccess &&
                                              size.maxWidth >= 600)
                                            _adminIdentity(),
                                          const ThemeToggleButton(),
                                          IconButton(
                                            tooltip: 'Sign out',
                                            icon: const Icon(AppIcons.signOut),
                                            onPressed: _signOut,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: Scrollbar(
                                controller: _scroll,
                                child: SingleChildScrollView(
                                  controller: _scroll,
                                  padding: EdgeInsets.all(desktop ? 30 : 16),
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 1440,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            _canAccess
                                                ? _names[_page]
                                                : 'Admin Dashboard',
                                            style: theme
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          if (!_canAccess)
                                            _status(
                                              'Sign in with an administrator account to continue.',
                                              error: true,
                                            )
                                          else ...[
                                            if (size.maxWidth < 600)
                                              Align(
                                                alignment: Alignment.centerLeft,
                                                child: _adminIdentity(),
                                              ),
                                            const SizedBox(height: 20),
                                            _AdminReveal(
                                              key: ValueKey(_page),
                                              child: _page == 0
                                                  ? _buildOverview()
                                                  : _buildModule(),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _adminIdentity() => FutureBuilder<_Collection<_Row>>(
    future: _users,
    builder: (context, snapshot) {
      final user = snapshot.data?.items
          ?.where((item) => item['user_id'] == ApiService.currentUserId)
          .firstOrNull;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(AppIcons.admin, size: 18),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                user == null ? 'Administrator' : _text(user['username']),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _panel(
    Widget child, {
    EdgeInsets padding = const EdgeInsets.all(20),
  }) => _AdminPanel(padding: padding, child: child);

  Widget _buildOverview() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 760
              ? 4
              : box.maxWidth >= 330
              ? 2
              : 1;
          final width = (box.maxWidth - 16 * (columns - 1)) / columns - .01;
          return Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (final (index, entry) in [
                ('Users', _users),
                ('Households', _households),
                ('Meter readings', _consumption),
                ('Forecasts', _forecasts),
              ].indexed)
                SizedBox(
                  width: width,
                  child: _count(entry.$1, index + 1, entry.$2),
                ),
            ],
          );
        },
      ),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, box) {
          final coverage = _providerCoverage();
          final recent = _recentRecords();
          return box.maxWidth >= 680
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: coverage),
                    const SizedBox(width: 16),
                    Expanded(child: recent),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [coverage, const SizedBox(height: 16), recent],
                );
        },
      ),
    ],
  );

  Widget _count(String label, int page, Future<_Collection<_Row>> future) =>
      FutureBuilder<_Collection<_Row>>(
        future: future,
        builder: (context, snapshot) {
          final count = snapshot.data?.items?.length;
          final value = snapshot.connectionState == ConnectionState.waiting
              ? 'Loading…'
              : count?.toString() ?? 'Unavailable';
          final accent = _metricAccent(context, page);
          return _ClayAction(
            accent: accent,
            radius: 23,
            onTap: () => _openPage(page),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _SculptedIcon(icon: _icons[page], accent: accent),
                      const Spacer(),
                      Icon(AppIcons.chevronRight, size: 15, color: accent),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    value,
                    style:
                        (count == null
                                ? Theme.of(context).textTheme.bodyLarge
                                : Theme.of(context).textTheme.headlineMedium)
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );

  Widget _providerCoverage() => FutureBuilder<_Collection<ProviderRate>>(
    future: _coverage,
    builder: (context, snapshot) {
      final rates = snapshot.data?.items;
      // DANECO is the former name of NORDECO.
      final total = mindanaoElectricityProviders
          .where((provider) => provider.code != 'DANECO')
          .length;
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle('Provider rate coverage'),
            const SizedBox(height: 6),
            _status('Verified residential rates by provider'),
            const SizedBox(height: 16),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(
                semanticsLabel: 'Loading provider rates',
              )
            else if (rates == null) ...[
              _status(
                snapshot.data?.error ?? 'Coverage unavailable.',
                error: true,
              ),
              TextButton(
                onPressed: () => setState(() => _coverage = _loadCoverage()),
                child: const Text('Retry'),
              ),
            ] else ...[
              _CoverageBand(
                total: total,
                current: rates
                    .where((rate) => rate.status == 'current_period')
                    .length,
                older: rates
                    .where((rate) => rate.status == 'older_published')
                    .length,
              ),
              if (rates.isEmpty)
                _status('No verified provider rates are available.'),
            ],
            TextButton(
              onPressed: () => _openPage(5),
              child: const Text('View electricity rates'),
            ),
          ],
        ),
      );
    },
  );

  Widget _recentRecords() => _panel(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Recent records'),
        const SizedBox(height: 12),
        FutureBuilder<_Collection<_Row>>(
          future: _consumption,
          builder: (context, meter) => FutureBuilder<_Collection<_Row>>(
            future: _forecasts,
            builder: (context, forecast) {
              if (meter.connectionState == ConnectionState.waiting ||
                  forecast.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator(
                  semanticsLabel: 'Loading recent records',
                );
              }
              final events = <({DateTime date, String household, int page})>[];
              for (final (source, page, field) in [
                (meter, 3, 'date'),
                (forecast, 4, 'created_at'),
              ]) {
                for (final row in source.data?.items ?? <_Row>[]) {
                  final date = DateTime.tryParse(_text(row[field]));
                  if (date != null) {
                    events.add((
                      date: date,
                      household: _text(row['household']),
                      page: page,
                    ));
                  }
                }
              }
              events.sort((a, b) => b.date.compareTo(a.date));
              final incomplete =
                  meter.data?.error != null || forecast.data?.error != null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (incomplete)
                    _status(
                      'Some records could not be loaded. Open the module to retry.',
                      error: true,
                    ),
                  if (events.isEmpty && !incomplete)
                    _status(
                      'Recent meter readings and forecasts will appear here.',
                    ),
                  for (final (index, event) in events.take(5).indexed)
                    _TimelineEntry(
                      first: index == 0,
                      last: index == events.length.clamp(0, 5) - 1,
                      label: event.household,
                      icon: _icons[event.page],
                      accent: _metricAccent(context, event.page),
                      date: MaterialLocalizations.of(context)
                          .formatShortDate(event.date.toLocal()),
                      kind: event.page == 3
                          ? 'Meter reading'
                          : 'Forecast created',
                      onTap: () => _openPage(event.page),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _buildModule() {
    final dates = MaterialLocalizations.of(context);
    return switch (_page) {
      1 => _panel(
        _records(
          future: _users,
          empty: 'No users found.',
          retry: () => setState(() {
            _users = _load(ApiService.getAdminUsers);
          }),
          columns: const ['User ID', 'Username', 'Email', 'Role', 'Registered'],
          row: (data) => [
            _text(data['user_id']),
            _text(data['username']),
            _text(data['email']),
            switch (data['role']) {
              'ADMIN' => 'Administrator',
              'HOUSEHOLD_USER' => 'Household user',
              final role => _text(role),
            },
            _date(dates, data['created_at']),
          ],
          action: (data) =>
              data['role'] == 'HOUSEHOLD_USER' && data['user_id'] is int
              ? TextButton(
                  onPressed: () => _confirmDeleteUser(data),
                  child: const Text('Delete user'),
                )
              : const SizedBox.shrink(),
        ),
      ),
      2 => _panel(
        _records(
          future: _households,
          empty: 'No households found.',
          retry: () => setState(() {
            _households = _load(ApiService.getAdminHouseholds);
          }),
          columns: const [
            'Household ID',
            'Household',
            'Meter Number',
            'Appliance Count',
            'Provider',
            'Billing Cycle Day',
            'Address',
            'Owner',
            'Email',
            'Meter readings',
            'Total kWh',
          ],
          row: (data) => [
            _text(data['household_id']),
            _text(data['household_name']),
            _text(data['meter_number']),
            data['number_of_appliances']?.toString() ?? 'Unknown',
            _text(data['electricity_provider']),
            data['billing_cycle_day']?.toString() ?? 'Unassigned',
            _text(data['address']),
            _text(data['owner']),
            _text(data['email']),
            _text(data['consumption_records']),
            _number(data['total_kwh']),
          ],
          action: (data) => TextButton(
            onPressed: _canAccess && data['household_id'] is int
                ? () => _editBillingCycle(data)
                : null,
            child: Text(
              data['billing_cycle_day'] == null
                  ? 'Assign Billing Cycle'
                  : 'Edit Billing Cycle',
            ),
          ),
        ),
      ),
      3 => _panel(
        _records(
          future: _consumption,
          empty: 'No meter readings found.',
          retry: () => setState(() {
            _consumption = _load(ApiService.getAdminConsumption);
          }),
          columns: const [
            'Record ID',
            'Household',
            'Reading Date',
            'kWh',
            'Previous Meter',
            'Current Meter',
          ],
          row: (data) => [
            _text(data['consumption_id']),
            _text(data['household']),
            _date(dates, data['date']),
            _number(data['kwh']),
            _number(data['meter_previous']),
            _number(data['meter_current']),
          ],
        ),
      ),
      4 => _panel(
        _records(
          future: _forecasts,
          empty: 'No forecasts found.',
          retry: () => setState(() {
            _forecasts = _load(ApiService.getAdminForecasts);
          }),
          columns: const [
            'Forecast ID',
            'Household',
            'Type',
            'Period',
            'Predicted kWh',
            'Estimated Bill',
            'Created',
          ],
          row: (data) {
            final type = data['forecast_type'];
            return [
              _text(data['forecast_id']),
              _text(data['household']),
              switch (type) {
                'monthly' => 'Monthly',
                'daily' => 'Legacy daily',
                _ => _text(type),
              },
              _date(dates, data['forecast_date'], month: type == 'monthly'),
              _number(data['predicted_kwh']),
              _number(data['estimated_bill'], prefix: '₱'),
              _date(dates, data['created_at']),
            ];
          },
        ),
      ),
      5 => _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                _sectionTitle('Rate history'),
                if (!_addingRate)
                  FilledButton.icon(
                    onPressed: () => setState(() => _addingRate = true),
                    icon: const Icon(AppIcons.add),
                    label: const Text('Add provider rate'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_addingRate) ...[
              _panel(
                AdminRateForm(
                  onCancel: () => setState(() => _addingRate = false),
                  onSaved: () {
                    _changeRatePage(0);
                    setState(() {
                      _coverage = _loadCoverage();
                      _addingRate = false;
                    });
                  },
                  onApiError: _handleAccessError,
                ),
              ),
              const SizedBox(height: 16),
            ],
            _records(
              future: _rates,
              empty: 'No rate records found.',
              retry: _reloadRates,
              columns: const [
                'Provider',
                '₱/kWh',
                'Billing Period',
                'Verification',
                'Source URL',
                'Remarks',
                'Added',
              ],
              row: (rate) => [
                rate.provider ?? 'Legacy / Unassigned',
                rate.ratePerKwh.toStringAsFixed(4),
                publishedPeriod(
                  dates,
                  rate.effectiveDate,
                  rate.billingPeriodEnd,
                ),
                rate.verifiedAt == null
                    ? 'Legacy / Unverified'
                    : '${rateSourceName(rate.sourceType)} · ${dates.formatShortDate(rate.verifiedAt!.toUtc().add(const Duration(hours: 8)))}',
                _text(rate.sourceUrl),
                _text(rate.remarks),
                _date(dates, rate.createdAt),
              ],
            ),
            FutureBuilder<_Collection<ProviderRate>>(
              future: _rates,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const SizedBox.shrink();
                }
                final count = snapshot.data?.items?.length ?? 0;
                if (_rateOffset == 0 && count < _ratePageSize) {
                  return const SizedBox.shrink();
                }
                return Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: _rateOffset == 0
                          ? null
                          : () => _changeRatePage(_rateOffset - _ratePageSize),
                      child: const Text('Newer rates'),
                    ),
                    TextButton(
                      onPressed: count < _ratePageSize
                          ? null
                          : () => _changeRatePage(_rateOffset + _ratePageSize),
                      child: const Text('Older rates'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _records<T>({
    required Future<_Collection<T>> future,
    required String empty,
    required VoidCallback retry,
    required List<String> columns,
    required List<String> Function(T) row,
    Widget Function(T)? action,
  }) {
    return FutureBuilder<_Collection<T>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Loading records',
          );
        }
        final data = snapshot.data;
        if (data?.error case final error?) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _status(error, error: true),
              TextButton(onPressed: retry, child: const Text('Retry')),
            ],
          );
        }
        final items = data?.items;
        if (items == null || items.isEmpty) return _status(empty);
        return _AdminTable(
          columns: columns,
          currentPageOnly: T == ProviderRate,
          rows: items.map(row).toList(),
          actions: action == null ? null : items.map(action).toList(),
        );
      },
    );
  }

  Widget _sectionTitle(String title) => Text(
    title,
    style: TextStyle(
      color: LandingColors.textPrimary,
      fontSize: AppText.sectionTitle,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _status(String message, {bool error = false}) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(
        color: error
            ? Theme.of(context).colorScheme.error
            : LandingColors.textSecondary,
        fontSize: AppText.body,
      ),
    ),
  );
}

class _BillingCycleDialog extends StatefulWidget {
  const _BillingCycleDialog({
    required this.id,
    required this.name,
    required this.day,
    required this.onAccessError,
  });

  final int id;
  final String name;
  final int? day;
  final ValueChanged<ApiException> onAccessError;

  @override
  State<_BillingCycleDialog> createState() => _BillingCycleDialogState();
}

class _BillingCycleDialogState extends State<_BillingCycleDialog> {
  final _form = GlobalKey<FormState>();
  late int? _day = widget.day;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !validateFields(_form.currentState)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.updateAdminBillingCycle(
        householdId: widget.id,
        billingCycleDay: _day!,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401 || error.statusCode == 403) {
        Navigator.of(context).pop();
        widget.onAccessError(error);
        return;
      }
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.day == null ? 'Assign billing cycle' : 'Edit billing cycle',
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text('Applies to current cycle estimates and new forecasts.'),
            const SizedBox(height: AppSpacing.md),
            SmartTextFormField(
              initialValue: widget.day?.toString(),
              enabled: !_saving,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Billing Cycle Day',
                helperText: 'Choose the monthly billing day (1–31).',
                errorMaxLines: 2,
              ),
              onChanged: (text) => _day = int.tryParse(text.trim(), radix: 10),
              validator: (text) {
                final day = _day;
                if (day == null || day < 1 || day > 31) {
                  return 'Enter a whole number from 1 to 31';
                }
                return null;
              },
              onFieldSubmitted: (_) => _save(),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save Billing Cycle'),
        ),
      ],
    ),
  );
}

class _AdminPanel extends StatelessWidget {
  const _AdminPanel({required this.child, required this.padding});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.surface.withValues(alpha: .91),
            colors.surface.withValues(alpha: .70),
          ],
        ),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .53)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF08182F).withValues(alpha: dark ? .23 : .10),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _DeleteUserDialog extends StatefulWidget {
  const _DeleteUserDialog({
    required this.userId,
    required this.username,
    required this.onAccessError,
  });
  final int userId;
  final String username;
  final ValueChanged<ApiException> onAccessError;

  @override
  State<_DeleteUserDialog> createState() => _DeleteUserDialogState();
}

class _DeleteUserDialogState extends State<_DeleteUserDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService.deleteAdminHouseholdUser(widget.userId);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401 || error.statusCode == 403) {
        Navigator.of(context).pop();
        widget.onAccessError(error);
        return;
      }
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Delete household user?'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Delete ${widget.username} and their households, meter readings, billing records, and forecasts. This action is permanent.',
              ),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(error, style: TextStyle(color: colors.error)),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: _busy ? null : _delete,
            child: Text(_busy ? 'Deleting…' : 'Delete user'),
          ),
        ],
      ),
    );
  }
}

class _AdminTable extends StatefulWidget {
  const _AdminTable({
    required this.columns,
    required this.rows,
    this.actions,
    required this.currentPageOnly,
  });
  final List<String> columns;
  final List<List<String>> rows;
  final List<Widget>? actions;
  final bool currentPageOnly;

  @override
  State<_AdminTable> createState() => _AdminTableState();
}

class _AdminTableState extends State<_AdminTable> {
  static const _pageSize = 20;
  static const _numericColumns = {
    'User ID',
    'Household ID',
    'Record ID',
    'Forecast ID',
    'Appliance Count',
    'Billing Cycle Day',
    'Meter readings',
    'Total kWh',
    'kWh',
    'Previous Meter',
    'Current Meter',
    'Predicted kWh',
    'Estimated Bill',
    '₱/kWh',
  };
  String _query = '';
  String? _filter;
  int _page = 0;

  int get _statusColumn => widget.columns.indexWhere(
    (name) => const {'Role', 'Type', 'Verification'}.contains(name),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColumn = _statusColumn;
    final available =
        statusColumn < 0
              ? <String>[]
              : widget.rows
                    .map((row) => row[statusColumn].split(' · ').first)
                    .toSet()
                    .toList()
          ..sort();
    final filter = available.contains(_filter) ? _filter : null;
    final matches = [
      for (final (index, row) in widget.rows.indexed)
        if ((filter == null ||
                row[statusColumn].split(' · ').first == filter) &&
            row.any((cell) => cell.toLowerCase().contains(_query)))
          index,
    ];
    final pageCount = ((matches.length + _pageSize - 1) ~/ _pageSize).clamp(
      1,
      matches.length + 1,
    );
    final page = _page.clamp(0, pageCount - 1);
    final pageRows = widget.currentPageOnly
        ? matches
        : matches.skip(page * _pageSize).take(_pageSize);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 310),
              child: TextField(
                decoration: InputDecoration(
                  labelText: widget.currentPageOnly
                      ? 'Search this page'
                      : 'Search records',
                  prefixIcon: const Icon(Iconsax.search_normal_copy),
                ),
                onChanged: (value) => setState(() {
                  _query = value.trim().toLowerCase();
                  _page = 0;
                }),
              ),
            ),
            if (available.isNotEmpty)
              Container(
                width: 224,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(14),
                    icon: const Icon(AppIcons.chevronDown, size: 16),
                    key: ValueKey(filter),
                    value: filter,
                    hint: Text(
                      'Filter by ${widget.columns[statusColumn].toLowerCase()}',
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('All')),
                      for (final option in available)
                        DropdownMenuItem(
                          value: option,
                          child: Text(option, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _filter = value == '' ? null : value;
                      _page = 0;
                    }),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (matches.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('No records match your search or filter.'),
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: .65),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ScrollableDataTable(
                bottomPadding: 8,
                child: SelectionArea(
                  child: DataTable(
                    horizontalMargin: 14,
                    columnSpacing: 22,
                    headingRowHeight: 48,
                    dataRowMinHeight: 48,
                    dataRowMaxHeight: 54,
                    headingRowColor: WidgetStatePropertyAll(
                      colors.surfaceContainerHighest,
                    ),
                    headingTextStyle: TextStyle(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                    columns: [
                      ...widget.columns.map(
                        (title) => DataColumn(
                          label: Text(title),
                          numeric: _numericColumns.contains(title),
                        ),
                      ),
                      if (widget.actions != null)
                        const DataColumn(label: Text('Actions')),
                    ],
                    rows: [
                      for (final index in pageRows)
                        DataRow(
                          color: index.isOdd
                              ? WidgetStatePropertyAll(
                                  colors.surfaceContainerLow,
                                )
                              : null,
                          cells: [
                            for (final (column, value)
                                in widget.rows[index].indexed)
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 225,
                                  ),
                                  child: Tooltip(
                                    message: value,
                                    excludeFromSemantics: true,
                                    child: column == statusColumn
                                        ? DecoratedBox(
                                            decoration: BoxDecoration(
                                              color:
                                                  value.contains('Unverified')
                                                  ? colors
                                                        .surfaceContainerHighest
                                                  : colors.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                              child: Text(
                                                value,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                        : Text(
                                            value,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                  ),
                                ),
                              ),
                            if (widget.actions case final actions?)
                              DataCell(actions[index]),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${matches.length} of ${widget.rows.length} records${widget.currentPageOnly ? ' on this page' : ''}',
            ),
            if (!widget.currentPageOnly && pageCount > 1)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: .60),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Previous page',
                      icon: const Icon(AppIcons.chevronLeft),
                      onPressed: page == 0
                          ? null
                          : () => setState(() => _page = page - 1),
                    ),
                    Text('${page + 1} / $pageCount'),
                    IconButton.filledTonal(
                      tooltip: 'Next page',
                      icon: const Icon(AppIcons.chevronRight),
                      onPressed: page + 1 >= pageCount
                          ? null
                          : () => setState(() => _page = page + 1),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _text(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? '—' : text;
}

String _number(Object? value, {String prefix = ''}) =>
    value is num ? '$prefix${value.toStringAsFixed(2)}' : '—';

String _date(MaterialLocalizations dates, Object? value, {bool month = false}) {
  final date = value is DateTime ? value : DateTime.tryParse('${value ?? ''}');
  if (date == null) return '—';
  final local = date.toLocal();
  return month ? dates.formatMonthYear(local) : dates.formatShortDate(local);
}
