import 'package:flutter/material.dart';

import '../landing/landing_widgets.dart' show LandingLogo;
import '../theme/app_icons.dart';
import '../theme/app_effects.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';
import 'app_components.dart';
import 'rate_carousel.dart';

/// Left sidebar of the desktop dashboard: a tall frosted-glass panel.
///
/// Top: the E-FORECAST logo.
/// Middle: navigation links, then the "Electricity Rates" section with the
/// animated [RateCarousel].
class DashboardSidebar extends StatelessWidget {
  /// Width of the sidebar on desktop (shared value from app_tokens.dart).
  static const double width = AppLayout.sidebarWidth;

  /// Height of the logo area (shared value from app_tokens.dart).
  static const double headerHeight = AppLayout.topBarHeight;

  /// Opens the existing Add Household screen.
  final VoidCallback onAddHousehold;
  final VoidCallback? onCurrent;
  final VoidCallback? onProfile;
  final VoidCallback? onLogout;

  const DashboardSidebar({
    super.key,
    required this.onAddHousehold,
    this.onCurrent,
    this.onProfile,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      child: SizedBox(
        width: width,
        child: GlassCard(
          radius: 24,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Logo area ──────────────────────────────────────────────
              Container(
                height: headerHeight,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                alignment: Alignment.centerLeft,
                child: const LandingLogo(),
              ),

              // ── Navigation + Electricity Rates ─────────────────────────
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _GroupLabel('MENU'),
                            AppNavItem(
                              icon: AppIcons.householdsBold,
                              label: 'My Households',
                              selected: true,
                              onTap: onCurrent,
                            ),
                            const SizedBox(height: 4),
                            AppNavItem(
                              icon: AppIcons.add,
                              label: 'Add Household',
                              onTap: onAddHousehold,
                            ),
                            if (onProfile case final openProfile?)
                              AppNavItem(
                                icon: AppIcons.profile,
                                label: 'Profile / Settings',
                                onTap: openProfile,
                              ),
                            if (onLogout case final logout?)
                              AppNavItem(
                                icon: AppIcons.signOut,
                                label: 'Logout',
                                onTap: logout,
                              ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                    SliverLayoutBuilder(
                      builder: (context, constraints) {
                        const bottomPadding = 20.0;
                        final remaining =
                            constraints.viewportMainAxisExtent -
                            constraints.precedingScrollExtent -
                            bottomPadding;
                        return SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            20,
                            0,
                            20,
                            bottomPadding,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: remaining.clamp(
                                  0.0,
                                  double.infinity,
                                ),
                              ),
                              child: const RateCarousel(),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small uppercase label above a group of links.
class _GroupLabel extends StatelessWidget {
  final String text;

  const _GroupLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 8),
      child: Text(
        text,
        style: TextStyle(
          color: LandingColors.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }
}
