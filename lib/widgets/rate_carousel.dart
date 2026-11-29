import 'dart:async';

import 'package:flutter/material.dart';

import '../models/billing_data.dart';
import '../models/electricity_rate.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';
import '../theme/landing_colors.dart';
import '../theme/provider_rate_theme.dart';
import 'rate_source.dart';

/// Three electricity-company cards stacked like a carousel.
///
/// STEP 2.4: the cards now swap places with a smooth animation.
/// Position 0 = front (large), 1 = right (behind), 2 = left (behind).
/// Every 4 seconds the LEFT card moves to the front, the front card moves
/// to the right, and the right card moves to the left.
///
/// Rates come from the verified residential publications endpoint.
class RateCarousel extends StatefulWidget {
  final List<ElectricityRate> rates;

  /// Which provider starts in front. Default 1 = the middle one.
  final int frontIndex;

  const RateCarousel({
    super.key,
    this.rates = electricityRates,
    this.frontIndex = 1,
  }) : assert(frontIndex >= 0 && frontIndex < 3);

  @override
  State<RateCarousel> createState() => _RateCarouselState();
}

class _RateCarouselState extends State<RateCarousel>
    with SingleTickerProviderStateMixin {
  static const Duration _moveDuration = Duration(milliseconds: 700);
  static const Duration _autoInterval = Duration(seconds: 4);

  late final AnimationController _controller;
  late final CurvedAnimation _curve;
  Timer? _timer;
  double _swipeDistance = 0;
  late final _rates = _loadRates();

  // The provider that was in front when the move started, and the one that
  // is (or will be) in front when it ends. When nothing is moving, both are
  // the same.
  late int _from;
  late int _to;

  @override
  void initState() {
    super.initState();
    assert(widget.rates.length == 3, 'RateCarousel needs exactly 3 rates.');
    _from = widget.frontIndex;
    _to = widget.frontIndex;

    _controller = AnimationController(vsync: this, duration: _moveDuration);
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic);

    _startTimer();
  }

  Future<List<ElectricityRate>> _loadRates() async {
    try {
      final byCode = await ApiService.getResidentialRates();
      return [
        for (final rate in widget.rates)
          rate.withPublication(byCode[rate.code]),
      ];
    } on ApiException {
      return widget.rates;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  // ── Timer ─────────────────────────────────────────────────────────────────

  void _startTimer() {
    _timer?.cancel();
    // Automatic move: the left card comes to the front.
    _timer = Timer.periodic(_autoInterval, (_) => _goTo((_to - 1) % 3));
  }

  // ── Moving cards ──────────────────────────────────────────────────────────

  /// Brings the provider at [target] to the front.
  /// Ignored while a move is already running, to keep the motion calm.
  void _goTo(int target) {
    if (!mounted) return;
    if (target == _to) return;
    if (_controller.isAnimating) return;

    setState(() {
      _from = _to;
      _to = target;
    });
    _controller.forward(from: 0);
  }

  /// Called by the arrows and by tapping a card. Also restarts the timer so
  /// the carousel does not jump right after the user clicked.
  void _goToManually(int target) {
    if (_controller.isAnimating) return;
    _goTo(target);
    _startTimer();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ElectricityRate>>(
      future: _rates,
      builder: (context, snapshot) => _carousel(snapshot.data ?? widget.rates),
    );
  }

  Widget _carousel(List<ElectricityRate> rates) {
    return Semantics(
      container: true,
      label: 'Electricity rates',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final cardWidth = width * _Slot.frontWidthFraction;
          final horizontalPadding = (cardWidth * 0.085).clamp(12.0, 18.0);
          // Reserve room for the stacked card reveal, controls and disclaimer.
          final preferredHeight = constraints.minHeight == 0
              ? 275.0
              : (constraints.minHeight - 152).clamp(246.0, 284.0);
          final frontHeight = _CardDetails.requiredCardHeight(
            context,
            rates,
            cardWidth - horizontalPadding * 2,
          ).clamp(preferredHeight, double.infinity);
          final revealHeight = preferredHeight * 54 / 196;
          final slots = [
            for (var i = 0; i < 3; i++)
              _Slot.forPosition(i, width, frontHeight, revealHeight),
          ];

          return Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: width,
                    height: frontHeight + revealHeight,
                    child: AnimatedBuilder(
                      animation: _curve,
                      builder: (context, _) {
                        final t = _curve.value;

                        // Work out where each card is right now by blending from
                        // its old slot to its new slot.
                        final cards = <_PlacedCard>[
                          for (var i = 0; i < rates.length; i++)
                            _PlacedCard(
                              index: i,
                              rate: rates[i],
                              slot: _Slot.lerp(
                                slots[(i - _from) % 3],
                                slots[(i - _to) % 3],
                                t,
                              ),
                            ),
                        ];

                        // Paint order: lowest depth first, so the front card is
                        // always drawn last (on top), even in the middle of a move.
                        cards.sort(
                          (a, b) => a.slot.depth.compareTo(b.slot.depth),
                        );

                        return GestureDetector(
                          onHorizontalDragStart: (_) => _swipeDistance = 0,
                          onHorizontalDragUpdate: (details) =>
                              _swipeDistance += details.delta.dx,
                          onHorizontalDragEnd: (details) {
                            final velocity = details.primaryVelocity ?? 0;
                            final travel = velocity.abs() >= 300
                                ? velocity
                                : _swipeDistance;
                            if (travel.abs() >= 28) {
                              _goToManually((_to + (travel < 0 ? 1 : -1)) % 3);
                            }
                          },
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final c in cards)
                                Positioned(
                                  key: ValueKey(c.rate.provider),
                                  left: c.slot.left,
                                  top: c.slot.top,
                                  width: c.slot.width,
                                  height: c.slot.height,
                                  child: MouseRegion(
                                    cursor: c.index == _to
                                        ? SystemMouseCursors.basic
                                        : SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _goToManually(c.index),
                                      child: _RateCard(
                                        rate: c.rate,
                                        focus: c.slot.focus,
                                        horizontalPadding: horizontalPadding,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Controls(
                    rates: rates,
                    onSelect: _goToManually,
                    selected: _to,
                    onLeft: () => _goToManually((_to - 1) % 3),
                    onRight: () => _goToManually((_to + 1) % 3),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Actual rates vary by location and billing details.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: LandingColors.textSecondary,
                    fontSize: 11,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A card together with the place it currently sits.
class _PlacedCard {
  final int index;
  final ElectricityRate rate;
  final _Slot slot;

  const _PlacedCard({
    required this.index,
    required this.rate,
    required this.slot,
  });
}

/// Where and how big one card is. Everything about a position lives here,
/// so the animation can simply blend from one slot to another.
class _Slot {
  static const double frontWidthFraction = 0.86;

  final double left;
  final double top;
  final double width;
  final double height;

  /// 1.0 = fully in front (all details visible), 0.0 = behind (name only).
  final double focus;

  /// Paint order. A higher number is drawn on top.
  final double depth;

  const _Slot({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.focus,
    required this.depth,
  });

  /// [position]: 0 = front, 1 = right, 2 = left. [areaWidth] is the width of
  /// the whole stack (the usable sidebar width).
  factory _Slot.forPosition(
    int position,
    double areaWidth,
    double frontHeight,
    double revealHeight,
  ) {
    final frontWidth = areaWidth * frontWidthFraction;
    final sideWidth = areaWidth * 0.70;
    final sideHeight = frontHeight * 150 / 196;

    switch (position) {
      case 0: // Front: larger, lower, centered.
        return _Slot(
          left: (areaWidth - frontWidth) / 2,
          top: revealHeight,
          width: frontWidth,
          height: frontHeight,
          focus: 1,
          depth: 1,
        );
      case 1: // Right: smaller, higher, pushed to the right edge.
        return _Slot(
          left: areaWidth - sideWidth,
          top: 0,
          width: sideWidth,
          height: sideHeight,
          focus: 0,
          depth: 0.1,
        );
      default: // Left: smaller, higher, pushed to the left edge.
        return _Slot(
          left: 0,
          top: 0,
          width: sideWidth,
          height: sideHeight,
          focus: 0,
          depth: 0,
        );
    }
  }

  /// Blends two slots. [t] goes from 0 (all [a]) to 1 (all [b]).
  static _Slot lerp(_Slot a, _Slot b, double t) {
    double mix(double x, double y) => x + (y - x) * t;
    return _Slot(
      left: mix(a.left, b.left),
      top: mix(a.top, b.top),
      width: mix(a.width, b.width),
      height: mix(a.height, b.height),
      focus: mix(a.focus, b.focus),
      depth: mix(a.depth, b.depth),
    );
  }
}

/// One provider card. The slot's focus drives its tint and detail reveal.
class _RateCard extends StatelessWidget {
  final ElectricityRate rate;
  final double focus;

  static const double verticalPadding = 16;
  final double horizontalPadding;

  const _RateCard({
    required this.rate,
    required this.focus,
    required this.horizontalPadding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ProviderRateTheme.forProvider(rate.code);
    final brightness = Theme.of(context).brightness;
    final tint = theme.inactiveTint(brightness);
    final inactiveText = brightness == Brightness.dark
        ? AppPalette.dark.textPrimary
        : AppPalette.light.textPrimary;
    final titleColor = brightness == Brightness.dark || focus >= 0.45
        ? theme.foreground
        : inactiveText;
    final detailOpacity = ((focus - 0.4) / 0.6).clamp(0.0, 1.0);
    final front = focus >= 0.95;
    final radius = BorderRadius.circular(LandingRadius.card);

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            for (final color in theme.gradient) Color.lerp(tint, color, focus)!,
          ],
          stops: const [0, 0.56, 1],
        ),
        border: Border.all(
          color: theme.border.withValues(alpha: 0.30 + focus * 0.48),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10121A)
                .withValues(alpha: 0.07 + focus * 0.19),
            blurRadius: 7 + 12 * focus,
            offset: Offset(0, 3 + 5 * focus),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 6,
              right: 9,
              child: IgnorePointer(
                child: Icon(
                  Icons.bolt_rounded,
                  size: 82,
                  color: theme.highlight.withValues(alpha: 0.06 + 0.10 * focus),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12 + (horizontalPadding - 12) * focus,
                vertical: verticalPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rate.provider,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 14 + 4 * focus,
                      height: 1.18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  // Keep details inside the moving card while its slot shrinks.
                  Expanded(
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: Opacity(
                          opacity: detailOpacity,
                          child: ExcludeSemantics(
                            excluding: !front,
                            child: IgnorePointer(
                              ignoring: !front,
                              child: ExcludeFocus(
                                excluding: !front,
                                child: _CardDetails(rate: rate, theme: theme),
                              ),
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
    );
  }
}

/// Residential publication, date checked, and evidence link.
class _CardDetails extends StatelessWidget {
  const _CardDetails({required this.rate, required this.theme});

  final ElectricityRate rate;
  final ProviderRateTheme theme;

  static const _metadataStyle = TextStyle(
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );

  static const _priceSize = 40.0;
  static const _sourceHeight = 38.0;

  static String? _verifiedLabel(
    MaterialLocalizations dates,
    ProviderRate rate,
  ) {
    final checked = rate.verifiedAt?.toUtc().add(const Duration(hours: 8));
    return checked == null ? null : dates.formatShortDate(checked);
  }

  static String _statusLabel(ProviderRate rate) =>
      rate.status == 'older_published'
      ? 'Older published rate'
      : 'Current period';

  // Size the front slot for wrapped dates and accessibility text scaling.
  // Measure outside the animation so every slot keeps a stable target.
  static double requiredCardHeight(
    BuildContext context,
    List<ElectricityRate> rates,
    double width,
  ) {
    final dates = MaterialLocalizations.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final base = DefaultTextStyle.of(context).style.merge(_metadataStyle);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
    );
    double height(String text, {double inset = 0, TextStyle? style}) {
      painter.text = TextSpan(text: text, style: base.merge(style));
      painter.layout(maxWidth: (width - inset).clamp(1.0, double.infinity));
      return painter.height;
    }

    double sectionHeight(String title, String value) =>
        height(title, inset: _RateMeta.inset, style: _RateMeta.titleStyle) +
        3 +
        height(value, inset: _RateMeta.inset);

    var needed = 0.0;
    final header = 2 * _RateCard.verticalPadding + scaler.scale(18) * 1.18 + 4;
    for (final rate in rates) {
      final publication = rate.publication;
      var occupied = header + height(rate.area) + 9;
      if (publication == null) {
        occupied += height(
          'Rate unavailable',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        );
      } else {
        final checked = _verifiedLabel(dates, publication);
        final period = publishedPeriod(
          dates,
          publication.effectiveDate,
          publication.billingPeriodEnd,
        );
        occupied +=
            scaler.scale(_priceSize) * 1.04 +
            12 +
            sectionHeight(_RateMeta.billingPeriod, period) +
            (checked == null
                ? 0
                : 9 + sectionHeight(_RateMeta.verificationDate, checked)) +
            8 +
            height(
              _statusLabel(publication),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ) +
            10 +
            (scaler.scale(12) * 1.2 + 14).clamp(_sourceHeight, double.infinity);
      }
      if (occupied > needed) needed = occupied;
    }
    painter.dispose();
    return needed;
  }

  @override
  Widget build(BuildContext context) {
    final publication = rate.publication;
    final dates = MaterialLocalizations.of(context);
    final secondary = _metadataStyle.copyWith(color: theme.secondary);
    final checked = publication == null
        ? null
        : _verifiedLabel(dates, publication);
    return DefaultTextStyle.merge(
      style: secondary,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rate.area),
          const SizedBox(height: 9),
          if (publication == null)
            Text(
              'Rate unavailable',
              style: TextStyle(
                color: theme.foreground,
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            )
          else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  text: '₱${formatRate(publication.ratePerKwh)}',
                  children: [TextSpan(text: ' / kWh', style: secondary)],
                ),
                style: TextStyle(
                  color: theme.foreground,
                  fontSize: _priceSize,
                  height: 1.04,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _RateMeta(
              icon: AppIcons.calendarDate,
              color: theme.highlight,
              title: _RateMeta.billingPeriod,
              value: publishedPeriod(
                dates,
                publication.effectiveDate,
                publication.billingPeriodEnd,
              ),
            ),
            if (checked != null) ...[
              const SizedBox(height: 9),
              _RateMeta(
                icon: AppIcons.verified,
                color: theme.highlight,
                title: _RateMeta.verificationDate,
                value: checked,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              _statusLabel(publication),
              style: secondary.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            RateSourceLink(
              url: publication.sourceUrl,
              sourceType: publication.sourceType,
              chipStyle: TextButton.styleFrom(
                foregroundColor: theme.foreground,
                backgroundColor: Colors.white.withValues(alpha: 0.11),
                side: BorderSide(
                  color: theme.highlight.withValues(alpha: 0.45),
                ),
                minimumSize: const Size(0, _sourceHeight),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RateMeta extends StatelessWidget {
  const _RateMeta({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
  });

  static const billingPeriod = 'Billing period';
  static const verificationDate = 'Verification date';
  static const inset = 22.0;
  static const titleStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
  );

  final IconData icon;
  final Color color;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: titleStyle),
              const SizedBox(height: 3),
              Text(value),
            ],
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.rates,
    required this.selected,
    required this.onLeft,
    required this.onRight,
    required this.onSelect,
  });

  final List<ElectricityRate> rates;
  final int selected;
  final VoidCallback onLeft;
  final VoidCallback onRight;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accent = ProviderRateTheme.forProvider(rates[selected].code)
        .indicator(brightness);
    final controlStyle = IconButton.styleFrom(
      foregroundColor: LandingColors.textPrimary,
      backgroundColor: LandingColors.glassFill,
      side: BorderSide(color: LandingColors.border),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: onLeft,
          tooltip: 'Bring left card forward',
          icon: const Icon(AppIcons.chevronLeft, size: 21),
          style: controlStyle,
        ),
        for (var i = 0; i < rates.length; i++)
          Flexible(
            child: Semantics(
              selected: i == selected,
              child: IconButton(
                tooltip: 'Show ${rates[i].provider} rate',
                onPressed: () => onSelect(i),
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(36, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: i == selected ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == selected ? accent : LandingColors.textSecondary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          onPressed: onRight,
          tooltip: 'Bring right card forward',
          icon: const Icon(AppIcons.chevronRight, size: 21),
          style: controlStyle,
        ),
      ],
    );
  }
}
