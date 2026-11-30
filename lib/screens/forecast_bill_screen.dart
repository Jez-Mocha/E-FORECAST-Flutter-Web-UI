import 'package:flutter/material.dart';

import '../landing/landing_widgets.dart'
    show LandingCard, LandingContainer, LandingStatTile;
import '../models/billing_cycle.dart';
import '../models/billing_data.dart';
import '../models/forecast_result.dart';
import '../models/household.dart';
import '../services/api_service.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';
import '../widgets/rate_source.dart';
import '../widgets/app_back_link.dart';
import '../widgets/app_top_bar.dart';
import 'historical_consumption_screen.dart';
import 'record_consumption_screen.dart';

typedef _BillEstimate = ({
  BillingCycle cycle,
  BillingUsage usage,
  ProviderRate rate,
});
typedef _BillLoad = ({_BillEstimate? estimate, Object? error});

/// Forecast & Bill.
/// Shows billing-cycle estimates from meter readings and an independent
/// next-month forecast from the backend.
class ForecastBillScreen extends StatefulWidget {
  final Household household;

  const ForecastBillScreen({super.key, required this.household});

  @override
  State<ForecastBillScreen> createState() => _ForecastBillScreenState();
}

class _ForecastBillScreenState extends State<ForecastBillScreen> {
  Future<_BillLoad>? _bill;

  // The forecast from the backend. Null until one is generated.
  ForecastResult? _result;

  // True while the backend is working.
  bool _isLoading = false;

  String? _historyMessage;
  bool _forecastRateMissing = false;

  // A friendly message for any other error.
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _bill = _loadBill();
  }

  String? get _missingBillSettings {
    final household = widget.household;
    if (household.id == null) {
      return 'Save this household to see bill estimates.';
    }
    final day = household.billingCycleDay;
    if (day == null || day < 1 || day > 31) {
      return 'Ask an administrator to set the billing cycle day for meter-based bill estimates.';
    }
    if (household.provider.trim().isEmpty) {
      return 'This household has no electricity provider configured.';
    }
    return null;
  }

  Future<_BillLoad>? _loadBill() => _missingBillSettings == null
      ? _fetchBill(widget.household.id!, widget.household.billingCycleDay!)
      : null;

  Future<_BillLoad> _fetchBill(int id, int billingDay) async {
    try {
      final today = DateTime.now();
      final cycle = BillingCycle.current(today, billingDay);
      final rate = await ApiService.getCurrentElectricityRate(
        id,
        asOf: cycle.end,
      );
      // A legacy reading may need a matching meter baseline before the cycle.
      final readings = await ApiService.getConsumptionHistory(
        id,
        endDate: today,
      );
      return (
        estimate: (
          cycle: cycle,
          usage: cycle.measuredUsage(readings, today),
          rate: rate,
        ),
        error: null,
      );
    } catch (error) {
      return (estimate: null, error: error);
    }
  }

  /// Asks the backend for a forecast.
  Future<void> _generate() async {
    final id = widget.household.id;

    // Ignore extra taps while a forecast is already being generated.
    if (id == null || _isLoading) return;

    setState(() {
      _isLoading = true;
      _historyMessage = null;
      _forecastRateMissing = false;
      _errorMessage = null;
    });

    try {
      final result = await ApiService.generateForecast(householdId: id);

      if (!mounted) return;

      setState(() {
        _result = result;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _result = null;
        _isLoading = false;
        if (e.code == 'INSUFFICIENT_HISTORICAL_DATA' ||
            e.code == 'INVALID_MONTHLY_HISTORY') {
          _historyMessage = e.code == 'INSUFFICIENT_HISTORICAL_DATA'
              ? 'Not enough historical data for forecasting.'
              : e.message;
        } else {
          _forecastRateMissing = _isMissingRate(e);
          _errorMessage = e.message;
        }
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _result = null;
        _isLoading = false;
        _errorMessage = 'Something went wrong. Please try again.';
      });
    }
  }

  /// Reloads estimates if the user saved a reading from this screen.
  Future<void> _openRecordConsumption() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RecordConsumptionScreen(household: widget.household),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() {
      _bill = _loadBill();
      _result = null;
      _historyMessage = null;
      _errorMessage = null;
    });
  }

  Future<void> _openHistoricalConsumption() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            HistoricalConsumptionScreen(household: widget.household),
      ),
    );
    if (!mounted || saved != true) return;
    setState(() {
      _result = null;
      _historyMessage = null;
      _errorMessage = null;
    });
  }

  bool _isMissingRate(ApiException error) =>
      error.code == 'RATE_NOT_FOUND' ||
      error.code == 'RATE_UNAVAILABLE' ||
      error.code == 'PROVIDER_NOT_CONFIGURED';

  /// Back link: returns to the household dashboard.
  void _goBack() => Navigator.of(context).pop();

  void _openForecastHistory() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _ForecastHistoryScreen(household: widget.household),
    ),
  );

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Same pattern as the other screens: the theme-aware light theme.
    return Theme(
      data: AppTheme.lightTheme,
      child: Scaffold(
        backgroundColor: LandingColors.backgroundSoft,
        body: Column(
          children: [
            const AppTopBar(),
            Expanded(
              child: SingleChildScrollView(
                child: LandingContainer(
                  maxWidth: AppLayout.contentMaxWidth,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppBackLink(
                          label: widget.household.name,
                          onPressed: _goBack,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _buildHeader(),
                        const SizedBox(height: AppSpacing.xl),
                        _buildPanels(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Title and short description.
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Forecast & Bill',
          style: TextStyle(
            color: LandingColors.textPrimary,
            fontSize: AppText.pageTitle,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'See bill estimates and next-month electricity use for '
          '${widget.household.name}.',
          style: TextStyle(
            color: LandingColors.textSecondary,
            fontSize: AppText.body,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildPanels() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.lg;
        final textScale =
            MediaQuery.textScalerOf(context).scale(AppText.body) / AppText.body;
        final sideBySide = constraints.maxWidth >= 824 * textScale;
        final panelWidth = sideBySide
            ? (constraints.maxWidth - gap) / 2
            : constraints.maxWidth;
        final stackStats = panelWidth < 360 * textScale;

        return FutureBuilder<_BillLoad>(
          future: _bill,
          builder: (context, snapshot) {
            final bill = _ForecastPanel(
              title: 'Billing Cycle Estimates',
              icon: AppIcons.billBold,
              content: _buildBillEstimates(snapshot, stackStats: stackStats),
            );
            final forecast = _ForecastPanel(
              title: 'Monthly XGBoost Forecast',
              icon: AppIcons.forecastBold,
              violet: true,
              content: _buildBody(stackStats: stackStats),
              secondaryAction: widget.household.id == null
                  ? null
                  : _PanelAction(
                      label: 'View Forecast History',
                      icon: AppIcons.history,
                      onPressed: _openForecastHistory,
                      outlined: true,
                    ),
            );
            if (sideBySide) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: bill),
                    const SizedBox(width: gap),
                    Expanded(child: forecast),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                bill,
                const SizedBox(height: gap),
                forecast,
              ],
            );
          },
        );
      },
    );
  }

  _PanelContent _buildBillEstimates(
    AsyncSnapshot<_BillLoad> snapshot, {
    required bool stackStats,
  }) {
    final missingSettings = _missingBillSettings;
    if (missingSettings != null) {
      return _buildState(
        title: 'Billing settings unavailable',
        message: missingSettings,
      );
    }

    if (snapshot.connectionState == ConnectionState.waiting) {
      return _buildState(
        title: 'Loading bill estimates…',
        message: 'Checking the provider rate and meter history.',
        loading: true,
      );
    }
    final bill = snapshot.data?.estimate;
    if (bill != null) {
      return _buildBillResult(
        bill.cycle,
        bill.usage,
        bill.rate,
        stackStats: stackStats,
      );
    }
    final error = snapshot.data?.error;
    final rateMissing = error is ApiException && _isMissingRate(error);
    return _buildState(
      title: rateMissing
          ? 'Provider rate unavailable'
          : 'Could not load bill estimates',
      message: error is ApiException ? error.message : 'Please try again.',
      action: _PanelAction(
        label: 'Retry Bill Estimates',
        onPressed: () => setState(() {
          _bill = _loadBill();
        }),
        outlined: true,
      ),
    );
  }

  _PanelContent _buildBillResult(
    BillingCycle cycle,
    BillingUsage usage,
    ProviderRate rate, {
    required bool stackStats,
  }) {
    final projected = usage.projectedKwh(cycle);
    if (projected == null) {
      return _buildState(
        title: 'No dated meter intervals for this cycle',
        message: usage.hasUndatedReadings
            ? 'Some readings have no usable previous date. Add a new meter reading to estimate this cycle.'
            : 'Record meter readings to estimate charges for this cycle.',
        action: _PanelAction(
          label: 'Record Consumption',
          onPressed: _openRecordConsumption,
        ),
      );
    }

    final dates = MaterialLocalizations.of(context);
    final period =
        '${dates.formatShortDate(cycle.start)} – ${dates.formatShortDate(cycle.end)}';
    return _PanelContent(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _caption('Cycle: $period'),
          const SizedBox(height: AppSpacing.md),
          _StatPair(
            stacked: stackStats,
            first: LandingStatTile(
              label: 'Current Estimated Bill',
              value: _money(usage.kwh * rate.ratePerKwh),
              caption:
                  '${usage.kwh.toStringAsFixed(2)} kWh recorded this cycle',
            ),
            second: LandingStatTile(
              label: 'Projected Cycle Bill',
              value: _money(projected * rate.ratePerKwh),
              caption:
                  '${projected.toStringAsFixed(2)} kWh projected over ${cycle.days} days',
              highlight: true,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _caption(
            'Energy charges at ${_rateMoney(rate.ratePerKwh)}/kWh '
            '(${publishedPeriod(dates, rate.effectiveDate, rate.billingPeriodEnd)}). '
            'Projection uses ${usage.coveredDays} days of recorded meter intervals.',
          ),
          if (rate.status == 'older_published')
            _caption(
              'This estimate uses an older published rate. The billing tariff may differ.',
            ),
          RateSourceLink(url: rate.sourceUrl, sourceType: rate.sourceType),
          if (usage.hasUndatedReadings) ...[
            const SizedBox(height: AppSpacing.sm),
            _caption('Readings without a usable previous date were excluded.'),
          ],
        ],
      ),
    );
  }

  Widget _caption(String text) => Text(
    text,
    style: TextStyle(
      color: LandingColors.textSecondary,
      fontSize: AppText.caption,
      height: 1.5,
    ),
  );

  /// Chooses what to show: no server ID, loading, not enough data, error,
  /// the result, or the first "Generate Forecast" prompt.
  _PanelContent _buildBody({required bool stackStats}) {
    if (widget.household.id == null) {
      return _buildState(
        title: 'Not saved on the server yet',
        message:
            'This household is not saved on the server yet, so a forecast '
            'cannot be generated.',
      );
    }

    if (_isLoading) {
      return _buildState(
        title: 'Generating your forecast…',
        message: 'This will only take a moment.',
        loading: true,
      );
    }

    if (_historyMessage != null) {
      return _buildState(
        title: 'Monthly consumption history needed',
        message:
            '$_historyMessage Open Historical Consumption to add billed months.',
        action: _PanelAction(
          label: 'Historical Consumption',
          onPressed: _openHistoricalConsumption,
        ),
      );
    }

    if (_errorMessage != null) {
      return _buildState(
        title: _forecastRateMissing
            ? 'Forecast rate unavailable'
            : 'Could not generate forecast',
        message: _errorMessage!,
        action: _PanelAction(label: 'Try Again', onPressed: _generate),
      );
    }

    final result = _result;

    if (result == null) {
      return _buildState(
        title: 'Ready to forecast',
        message:
            'Predict next-month use and its estimated bill from at least '
            'six consecutive billed months from Historical Consumption.',
        action: _PanelAction(label: 'Generate Forecast', onPressed: _generate),
      );
    }

    return _buildResult(result, stackStats: stackStats);
  }

  /// The two result tiles, a short note and the Generate Again button.
  _PanelContent _buildResult(
    ForecastResult result, {
    required bool stackStats,
  }) {
    final month = result.month;
    final dates = MaterialLocalizations.of(context);
    final rate = result.ratePerKwh;
    final effectiveDate = result.rateEffectiveDate;
    return _PanelContent(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatPair(
            stacked: stackStats,
            first: LandingStatTile(
              label: 'Predicted Consumption',
              value: '${result.predictedKwh.toStringAsFixed(2)} kWh',
              caption: month == null
                  ? 'Next month'
                  : dates.formatMonthYear(month),
            ),
            second: LandingStatTile(
              label: 'Forecast Estimated Bill',
              value: _money(result.estimatedBill),
              caption: rate == null
                  ? 'Cost of the predicted consumption'
                  : '${_rateMoney(rate)}/kWh${effectiveDate == null ? '' : ' · ${publishedPeriod(dates, effectiveDate, result.rateBillingPeriodEnd)}'}',
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _caption(
            result.rateMessage ?? 'This is an estimate made by the forecasting model. Your real use and bill may differ.',
          ),
          const SizedBox(height: AppSpacing.sm),
          RateSourceLink(
            url: result.rateSourceUrl,
            sourceType: result.rateSourceType,
          ),
        ],
      ),
      action: _PanelAction(
        label: 'Generate Again',
        onPressed: _generate,
        outlined: true,
      ),
    );
  }

  _PanelContent _buildState({
    required String title,
    required String message,
    bool loading = false,
    _PanelAction? action,
  }) {
    return _PanelContent(
      loading: loading,
      action: action,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: LandingColors.textPrimary,
              fontSize: AppText.cardTitle,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            style: TextStyle(
              color: LandingColors.textSecondary,
              fontSize: AppText.body,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _PanelContent {
  const _PanelContent({required this.body, this.action, this.loading = false});

  final Widget body;
  final _PanelAction? action;
  final bool loading;
}

class _PanelAction {
  const _PanelAction({
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final bool outlined;
  final IconData? icon;
}

/// Shared frame and bottom-aligned action for a billing or forecast state.
class _ForecastPanel extends StatelessWidget {
  const _ForecastPanel({
    required this.title,
    required this.icon,
    required this.content,
    this.violet = false,
    this.secondaryAction,
  });

  final String title;
  final IconData icon;
  final _PanelContent content;
  final bool violet;
  final _PanelAction? secondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fill = violet ? const Color(0xFF5B36C9) : const Color(0xFF1D4ED8);
    final accent = dark
        ? (violet ? const Color(0xFFC4ADFF) : const Color(0xFF94BCFF))
        : fill;
    final action = content.action;
    final secondary = secondaryAction;

    return LandingCard(
      padding: AppLayout.isPhone(context)
          ? const EdgeInsets.all(AppSpacing.lg)
          : const EdgeInsets.all(AppSpacing.xl),
      borderColor: Color.alphaBlend(
        accent.withValues(alpha: 0.22),
        LandingColors.border,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: dark ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(
                        LandingRadius.control,
                      ),
                    ),
                    child: content.loading
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              color: accent,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Icon(icon, size: 23, color: accent),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: LandingColors.textPrimary,
                        fontSize: AppText.sectionTitle,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Theme(
                data: theme.copyWith(
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(foregroundColor: accent),
                  ),
                ),
                child: content.body,
              ),
            ],
          ),
          if (action != null || secondary != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (action != null)
                    _ForecastButton(action: action, accent: accent, fill: fill),
                  if (action != null && secondary != null)
                    const SizedBox(height: AppSpacing.sm),
                  if (secondary != null)
                    _ForecastButton(action: secondary, accent: accent, fill: fill),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ForecastButton extends StatelessWidget {
  const _ForecastButton({
    required this.action,
    required this.accent,
    required this.fill,
  });

  final _PanelAction action;
  final Color accent;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LandingRadius.control),
        ),
      ),
      textStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      foregroundColor: WidgetStatePropertyAll(
        action.outlined ? accent : Colors.white,
      ),
    );
    final label = Text(action.label, textAlign: TextAlign.center);
    if (action.outlined) {
      final icon = action.icon;
      return OutlinedButton.icon(
        onPressed: action.onPressed,
        style: style.copyWith(
          side: WidgetStatePropertyAll(
            BorderSide(color: accent.withValues(alpha: 0.55)),
          ),
        ),
        icon: icon == null ? null : Icon(icon),
        label: label,
      );
    }
    return FilledButton(
      onPressed: action.onPressed,
      style: style.copyWith(backgroundColor: WidgetStatePropertyAll(fill)),
      child: label,
    );
  }
}

class _ForecastHistoryScreen extends StatefulWidget {
  const _ForecastHistoryScreen({required this.household});

  final Household household;

  @override
  State<_ForecastHistoryScreen> createState() => _ForecastHistoryScreenState();
}

class _ForecastHistoryScreenState extends State<_ForecastHistoryScreen> {
  late Future<List<ForecastResult>> _history = _fetch();

  Future<List<ForecastResult>> _fetch() =>
      ApiService.getForecastHistory(widget.household.id!);

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.lightTheme,
    child: Scaffold(
      backgroundColor: LandingColors.backgroundSoft,
      body: Column(
        children: [
          const AppTopBar(),
          Expanded(
            child: LandingContainer(
              maxWidth: AppLayout.contentMaxWidth,
              child: FutureBuilder<List<ForecastResult>>(
                future: _history,
                builder: (context, snapshot) {
                  final loading =
                      snapshot.connectionState != ConnectionState.done;
                  final forecasts = loading ? null : snapshot.data;
                  final count = forecasts?.length ?? 0;
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xl,
                    ),
                    itemCount: count == 0 ? 2 : count + 1,
                    itemBuilder: (context, index) => switch (index) {
                      0 => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppBackLink(
                            label: 'Forecast & Bill',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Forecast History',
                            style: TextStyle(
                              color: LandingColors.textPrimary,
                              fontSize: AppText.pageTitle,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.household.name,
                            style: TextStyle(
                              color: LandingColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                        ],
                      ),
                      _ when loading => const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Loading forecast history',
                        ),
                      ),
                      _ when snapshot.hasError => LandingCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              liveRegion: true,
                              child: const Text(
                                'Could not load forecast history.',
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _history = _fetch()),
                              child: const Text('Try Again'),
                            ),
                          ],
                        ),
                      ),
                      _ when count == 0 => const LandingCard(
                        child: Text(
                          'No forecasts yet. Generate one from Forecast & Bill.',
                        ),
                      ),
                      _ => _entry(context, forecasts![index - 1]),
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _entry(BuildContext context, ForecastResult forecast) {
    final dates = MaterialLocalizations.of(context);
    final month = forecast.month;
    final date = forecast.forecastDate;
    final rate = forecast.ratePerKwh;
    final created = forecast.createdAt;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: LandingCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              month != null
                  ? dates.formatMonthYear(month)
                  : date != null
                  ? dates.formatShortDate(date)
                  : 'Billing period unavailable',
              style: TextStyle(
                color: LandingColors.textPrimary,
                fontSize: AppText.cardTitle,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Predicted consumption · ${forecast.predictedKwh.toStringAsFixed(2)} kWh',
            ),
            Text('Estimated bill · ${_money(forecast.estimatedBill)}'),
            Text(
              'Original rate · ${rate == null ? 'Unavailable' : '${_rateMoney(rate)}/kWh'}',
            ),
            Text(
              'Generated · ${created == null ? 'Unavailable' : dates.formatShortDate(created.toLocal())}',
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPair extends StatelessWidget {
  const _StatPair({
    required this.stacked,
    required this.first,
    required this.second,
  });

  final bool stacked;
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: AppSpacing.sm),
          second,
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: first),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: second),
        ],
      ),
    );
  }
}

/// Formats an amount as pesos with commas, e.g. 1234.5 -> "₱1,234.50".
String _money(double amount) {
  final parts = amount.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  return '₱$whole.${parts[1]}';
}

String _rateMoney(double rate) =>
    '₱${rate.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}';
