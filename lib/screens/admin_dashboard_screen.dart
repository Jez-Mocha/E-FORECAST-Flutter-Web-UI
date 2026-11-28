import 'package:flutter/material.dart';

import '../landing/landing_widgets.dart'
    show LandingSecondaryButton, LandingStatTile, ThemeToggleButton;
import '../models/auth_session.dart';
import '../models/billing_data.dart';
import '../services/api_service.dart';
import '../theme/app_effects.dart';
import '../theme/app_theme.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';
import '../widgets/rate_source.dart';
import '../widgets/admin_rate_form.dart';
import '../widgets/app_components.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/app_message.dart';
import 'home_screen.dart';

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
    }
  }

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
      builder: (_) => _BillingCycleDialog(
        id: row['household_id'] as int,
        name: _text(row['household_name']),
        day: row['billing_cycle_day'] as int?,
        onAccessError: _handleAccessError,
      ),
    );
    if (!mounted || saved != true || !_canAccess) return;
    setState(() {
      _households = _load(ApiService.getAdminHouseholds);
    });
    showTemporaryMessage(context, 'Billing cycle saved.');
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

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.lightTheme,
      child: Scaffold(
        body: AppBackground(
          child: Column(
            children: [
              const AppTopBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppLayout.pagePadding),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppLayout.contentMaxWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHeader(),
                          const SizedBox(height: AppSpacing.xl),
                          if (_canAccess) ...[
                            _buildOverview(),
                            const SizedBox(height: AppSpacing.xl),
                            ..._buildSections(),
                          ] else
                            GlassCard(
                              child: _status(
                                'Administrator access required. Sign in with an administrator account.',
                                error: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return GlassCard(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.lg,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIconBadge(
                icon: Icons.admin_panel_settings_outlined,
                size: 44,
              ),
              const SizedBox(width: AppSpacing.md),
              Flexible(
                child: Text(
                  'Admin Dashboard',
                  style: TextStyle(
                    color: LandingColors.textPrimary,
                    fontSize: AppText.pageTitle,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ThemeToggleButton(),
              const SizedBox(width: AppSpacing.sm),
              LandingSecondaryButton(label: 'Sign Out', onPressed: _signOut),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Overview'),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 450
                ? 2
                : 1;
            final width =
                (constraints.maxWidth - AppSpacing.md * (columns - 1)) /
                columns;
            return Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                SizedBox(width: width, child: _count('Users', _users)),
                SizedBox(
                  width: width,
                  child: _count('Households', _households),
                ),
                SizedBox(
                  width: width,
                  child: _count('Meter readings', _consumption),
                ),
                SizedBox(width: width, child: _count('Forecasts', _forecasts)),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _count(String label, Future<_Collection<_Row>> future) =>
      FutureBuilder<_Collection<_Row>>(
        future: future,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState == ConnectionState.waiting;
          final rows = snapshot.data?.items;
          return LandingStatTile(
            label: label,
            value: loading ? '…' : rows?.length.toString() ?? '—',
            caption: loading
                ? 'Loading'
                : rows == null
                ? 'Unavailable'
                : 'Total records',
          );
        },
      );

  List<Widget> _buildSections() {
    final dates = MaterialLocalizations.of(context);
    return [
      _section(
        title: 'User Management',
        icon: Icons.people_outline_rounded,
        child: _records(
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
            _text(data['role']),
            _date(dates, data['created_at']),
          ],
        ),
      ),
      _section(
        title: 'Household Monitoring',
        icon: Icons.home_work_outlined,
        child: _records(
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
            _text(data['billing_cycle_day']),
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
            child: const Text('Edit Billing Cycle'),
          ),
        ),
      ),
      _section(
        title: 'Consumption Records',
        icon: Icons.speed_outlined,
        child: _records(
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
      _section(
        title: 'Forecast Records',
        icon: Icons.insights_outlined,
        child: _records(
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
      _section(
        title: 'Electricity Rates',
        icon: Icons.bolt_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminRateForm(
              onSaved: () => _changeRatePage(0),
              onApiError: _handleAccessError,
            ),
            const SizedBox(height: AppSpacing.xl),
            _sectionTitle('Rate History'),
            const SizedBox(height: AppSpacing.md),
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
    ];
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          key: ValueKey(title),
          maintainState: true,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          leading: AppIconBadge(icon: icon, size: 34),
          title: Text(
            title,
            style: TextStyle(
              color: LandingColors.textPrimary,
              fontSize: AppText.cardTitle,
              fontWeight: FontWeight.w700,
            ),
          ),
          children: [child],
        ),
      ),
    );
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
    if (_saving || !_form.currentState!.validate()) return;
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
      title: const Text('Edit Billing Cycle'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.name),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              initialValue: widget.day?.toString(),
              enabled: !_saving,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Billing Cycle Day',
                helperText: 'Day of the month (1–31)',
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

class _AdminTable extends StatefulWidget {
  const _AdminTable({required this.columns, required this.rows, this.actions});

  final List<String> columns;
  final List<List<String>> rows;
  final List<Widget>? actions;

  @override
  State<_AdminTable> createState() => _AdminTableState();
}

class _AdminTableState extends State<_AdminTable> {
  final _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Scrollbar(
      controller: _scroll,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: SelectionArea(
            child: DataTable(
              headingRowColor: WidgetStatePropertyAll(
                LandingColors.backgroundSoft,
              ),
              columnSpacing: AppSpacing.xl,
              columns: [
                if (widget.actions != null)
                  const DataColumn(label: Text('Actions')),
                ...widget.columns.map(
                  (title) => DataColumn(label: Text(title)),
                ),
              ],
              rows: [
                for (final (index, row) in widget.rows.indexed)
                  DataRow(
                    cells: [
                      if (widget.actions case final actions?)
                        DataCell(actions[index]),
                      for (final value in row)
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 240),
                            child: Tooltip(
                              message: value,
                              excludeFromSemantics: true,
                              child: Text(
                                value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
