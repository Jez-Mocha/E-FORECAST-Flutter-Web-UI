import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/landing_colors.dart';

/// A reusable card that shows one household's basic information.
/// It only displays what it is given. It has no data of its own.
/// If [onView] is given, a "View Household" button is shown.
class HouseholdCard extends StatefulWidget {
  final int? householdId;
  final String name;
  final String address;
  final int? numberOfAppliances;
  final String provider;
  final VoidCallback? onView;
  final VoidCallback? onDelete;
  final bool isDeleting;

  const HouseholdCard({
    super.key,
    required this.householdId,
    required this.name,
    required this.address,
    required this.numberOfAppliances,
    required this.provider,
    this.onView,
    this.onDelete,
    this.isDeleting = false,
  });

  @override
  State<HouseholdCard> createState() => _HouseholdCardState();
}

class _HouseholdCardState extends State<HouseholdCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final appearance =
        _appearances[((widget.householdId ?? 1) - 1) % _appearances.length];
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? appearance.darkAccent : appearance.lightAccent;
    final onAccent = dark ? AppPalette.dark.background : Colors.white;
    final surface = dark ? appearance.darkSurface : appearance.pastel;
    final paleSurface = Color.lerp(surface, onAccent, dark ? 0.6 : 0.48)!;
    final outline = Color.lerp(surface, accent, dark ? 0.38 : 0.40)!;
    final mutedInk = Color.lerp(accent, LandingColors.textPrimary, 0.5)!;
    final chipFill = Color.lerp(
      surface,
      dark ? accent : Colors.white,
      dark ? 0.13 : 0.23,
    )!;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              paleSurface,
              Color.lerp(surface, accent, _hovered ? 0.05 : 0)!,
            ],
          ),
          borderRadius: BorderRadius.circular(LandingRadius.card),
          border: Border.all(
            color: Color.lerp(outline, accent, _hovered ? 0.25 : 0)!,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: _hovered ? 0.23 : 0.15),
              blurRadius: _hovered ? 20 : 15,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _HouseholdIcon(
                  icon: appearance.icon,
                  foreground: accent,
                  background: chipFill,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: LandingColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              AppIcons.location,
                              size: 14,
                              color: mutedInk,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              widget.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: mutedInk,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: outline.withValues(alpha: 0.65), height: 1),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _InfoPill(
                  icon: AppIcons.appliances,
                  accent: accent,
                  background: chipFill,
                  border: outline,
                  label: switch (widget.numberOfAppliances) {
                    null => 'Appliances unknown',
                    1 => '1 appliance',
                    final count => '$count appliances',
                  },
                ),
                _InfoPill(
                  icon: AppIcons.electricity,
                  label: widget.provider,
                  accent: accent,
                  background: chipFill,
                  border: outline,
                ),
              ],
            ),
            if (widget.onView != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.isDeleting ? null : widget.onView,
                      icon: const Icon(AppIcons.forward, size: 16),
                      label: const Text(
                        'View Household',
                        textAlign: TextAlign.center,
                      ),
                      style: FilledButton.styleFrom(
                        foregroundColor: onAccent,
                        backgroundColor: accent,
                        overlayColor: onAccent,
                        disabledBackgroundColor: chipFill,
                        disabledForegroundColor: mutedInk,
                        elevation: 0,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            LandingRadius.control,
                          ),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          letterSpacing: 0.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (widget.onDelete != null) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Delete ${widget.name}',
                      child: SizedBox.square(
                        dimension: 44,
                        child: OutlinedButton(
                          onPressed: widget.isDeleting ? null : widget.onDelete,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: LandingColors.danger,
                            side: BorderSide(
                              color: LandingColors.danger.withValues(
                                alpha: 0.65,
                              ),
                            ),
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                          ),
                          child: widget.isDeleting
                              ? SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: LandingColors.danger,
                                    semanticsLabel: 'Deleting ${widget.name}',
                                  ),
                                )
                              : const Icon(
                                  AppIcons.delete,
                                  size: 19,
                                ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Keep each household's icon and accent tied to its ID, independent of list order.
const _appearances =
    <
      ({
        IconData icon,
        Color lightAccent,
        Color darkAccent,
        Color pastel,
        Color darkSurface,
      })
    >[
      (
        icon: AppIcons.bungalow,
        lightAccent: Color(0xFF164E88),
        darkAccent: Color(0xFF9DCFFF),
        pastel: Color(0xFFA9D0FA),
        darkSurface: Color(0xFF18375B),
      ),
      (
        icon: AppIcons.apartment,
        lightAccent: Color(0xFF145B43),
        darkAccent: Color(0xFF8DE2BF),
        pastel: Color(0xFF9FE3C9),
        darkSurface: Color(0xFF164338),
      ),
      (
        icon: AppIcons.cottage,
        lightAccent: Color(0xFF5D3E88),
        darkAccent: Color(0xFFD5BDFF),
        pastel: Color(0xFFD4BEF8),
        darkSurface: Color(0xFF3B2C56),
      ),
      (
        icon: AppIcons.villa,
        lightAccent: Color(0xFF883D29),
        darkAccent: Color(0xFFFFB99E),
        pastel: Color(0xFFFFC1AA),
        darkSurface: Color(0xFF512E28),
      ),
      (
        icon: AppIcons.cabin,
        lightAccent: Color(0xFF853655),
        darkAccent: Color(0xFFF8B1D1),
        pastel: Color(0xFFF6BBD4),
        darkSurface: Color(0xFF502B40),
      ),
      (
        icon: AppIcons.house,
        lightAccent: Color(0xFF755017),
        darkAccent: Color(0xFFF2D081),
        pastel: Color(0xFFFBDC91),
        darkSurface: Color(0xFF493619),
      ),
      (
        icon: AppIcons.residences,
        lightAccent: Color(0xFF15556A),
        darkAccent: Color(0xFF9DE0EE),
        pastel: Color(0xFFAAE0EB),
        darkSurface: Color(0xFF184049),
      ),
      (
        icon: AppIcons.otherHouses,
        lightAccent: Color(0xFF3F5D23),
        darkAccent: Color(0xFFBDE092),
        pastel: Color(0xFFC8E3A7),
        darkSurface: Color(0xFF344421),
      ),
    ];

/// The small rounded square with a residential icon.
class _HouseholdIcon extends StatelessWidget {
  const _HouseholdIcon({
    required this.icon,
    required this.foreground,
    required this.background,
  });

  final IconData icon;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(LandingRadius.control),
      ),
      child: Icon(icon, color: foreground, size: 24),
    );
  }
}

/// A small tinted label with an icon (used for appliances and provider).
class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;

  final Color accent;
  final Color background;
  final Color border;

  const _InfoPill({
    required this.icon,
    required this.label,
    required this.accent,
    required this.background,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(LandingRadius.control),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: accent,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
