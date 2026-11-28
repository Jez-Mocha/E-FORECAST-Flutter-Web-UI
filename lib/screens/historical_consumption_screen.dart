import 'package:flutter/material.dart';

import '../models/billing_data.dart';
import '../models/household.dart';
import '../services/api_service.dart';
import '../theme/app_effects.dart';
import '../theme/app_tokens.dart';
import '../theme/landing_colors.dart';
import '../widgets/app_back_link.dart';
import '../widgets/app_components.dart';
import '../widgets/app_message.dart';
import '../widgets/app_top_bar.dart';
import '../widgets/bill_upload_form.dart';

class HistoricalConsumptionScreen extends StatefulWidget {
  const HistoricalConsumptionScreen({
    super.key,
    required this.household,
    this.pickBillImage,
  });

  final Household household;
  final BillImagePicker? pickBillImage;

  @override
  State<HistoricalConsumptionScreen> createState() =>
      _HistoricalConsumptionScreenState();
}

enum _Source { upload, manual }

class _HistoricalEntry {
  _HistoricalEntry(this.month, [this.kwh = '']);
  String month;
  String kwh;
}

class _HistoricalConsumptionScreenState
    extends State<HistoricalConsumptionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _manualScroll = ScrollController();
  final _reviewHeading = FocusNode(skipTraversal: true);
  bool _manualReview = false;
  _Source? _source;
  late List<_HistoricalEntry> _entries = _createEntries(_currentMonth);
  Set<DateTime>? _savedMonths;
  String? _historyError;
  String? _saveError;
  bool _reviewing = false;
  bool _loading = false;
  bool _saving = false;
  bool _validateEdits = false;

  @override
  void dispose() {
    _manualScroll.dispose();
    _reviewHeading.dispose();
    super.dispose();
  }

  int? get _id => widget.household.isSample ? null : widget.household.id;

  DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  String _monthLabel(DateTime month) =>
      '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}';

  List<_HistoricalEntry> _createEntries(DateTime latestMonth) => List.generate(
    6,
    (index) => _HistoricalEntry(
      _monthLabel(DateTime(latestMonth.year, latestMonth.month - 5 + index)),
    ),
  );

  void _select(_Source source) {
    setState(() {
      _source = source;
      _manualReview = false;
      _entries = _createEntries(_currentMonth);
      _reviewing = false;
      _validateEdits = false;
      _saveError = null;
    });
    _loadSavedMonths();
  }

  Future<void> _loadSavedMonths() async {
    final id = _id;
    if (id == null || _loading) return;
    setState(() {
      _loading = true;
      _historyError = null;
    });
    try {
      final rows = await ApiService.getMonthlyConsumptionHistory(id);
      if (mounted) {
        setState(() => _savedMonths = rows.map((row) => row.month).toSet());
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _historyError = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeLatestMonth() async {
    final chosen = await showDatePicker(
      context: context,
      initialDate: _currentMonth,
      firstDate: DateTime(1900, 6),
      lastDate: DateTime.now(),
      helpText: 'Select the last billing month',
    );
    if (chosen == null || !mounted) return;
    final old = {for (final entry in _entries) entry.month.trim(): entry.kwh};
    setState(() {
      _entries = _createEntries(chosen);
      for (final entry in _entries) {
        entry.kwh = old[entry.month] ?? '';
      }
      _validateEdits = false;
      _saveError = null;
    });
  }

  void _reviewScan(BillOcrDraft? draft) {
    setState(() {
      _reviewing = draft != null;
      _validateEdits = false;
      _saveError = null;
      if (draft == null) return;
      final found = <DateTime, double?>{
        for (final row in draft.historicalRecords)
          if (!row.month.isAfter(_currentMonth)) row.month: row.kwh,
      };
      final billMonth = MonthlyConsumption.parseMonth(draft.billingMonth ?? '');
      if (found.length < 120 &&
          billMonth != null &&
          !billMonth.isAfter(_currentMonth)) {
        found.putIfAbsent(billMonth, () => draft.consumptionKwh);
      }
      final dates = found.keys.toList()..sort();
      final latest = dates.lastOrNull ?? _currentMonth;
      final byMonth = {
        for (final date in dates)
          _monthLabel(date): _HistoricalEntry(
            _monthLabel(date),
            found[date]?.toStringAsFixed(2) ?? '',
          ),
      };
      for (final entry in _createEntries(latest)) {
        if (byMonth.length < 120) byMonth.putIfAbsent(entry.month, () => entry);
      }
      _entries = byMonth.values.toList()
        ..sort((a, b) => a.month.compareTo(b.month));
    });
  }

  String? _validateMonth(String? value, _HistoricalEntry entry) {
    final month = MonthlyConsumption.parseMonth(value ?? '');
    if (month == null) return 'Use YYYY-MM';
    if (month.isAfter(_currentMonth)) return 'Choose this month or earlier';
    if (_savedMonths?.contains(month) ?? false) {
      return 'This month is already saved';
    }
    if (_entries.any(
      (other) =>
          other != entry && MonthlyConsumption.parseMonth(other.month) == month,
    )) {
      return 'This month appears twice';
    }
    return null;
  }

  void _addMonth() {
    final dates =
        _entries
            .map((entry) => MonthlyConsumption.parseMonth(entry.month))
            .whereType<DateTime>()
            .toList()
          ..sort();
    final first = dates.firstOrNull;
    final earlier = first == null
        ? null
        : DateTime(first.year, first.month - 1);
    setState(() {
      _entries.add(
        _HistoricalEntry(
          earlier == null || earlier.year < 1 ? '' : _monthLabel(earlier),
        ),
      );
      _saveError = null;
    });
  }

  List<MonthlyConsumption>? _validatedRecords() {
    setState(() => _validateEdits = true);
    final form = _formKey.currentState;
    if (form == null && !_manualReview) return null;
    if (form != null && !form.validate()) return null;
    if (_source == _Source.manual &&
        _entries.any(
          (entry) =>
              _validateMonth(entry.month, entry) != null ||
              MonthlyConsumption.validateKwh(entry.kwh) != null,
        )) {
      setState(() => _manualReview = false);
      return null;
    }
    final records = [
      for (final entry in _entries)
        MonthlyConsumption(
          month: MonthlyConsumption.parseMonth(entry.month)!,
          kwh: double.parse(entry.kwh.trim()),
        ),
    ];
    final saved = _savedMonths;
    if (saved != null &&
        _historyError == null &&
        !MonthlyConsumption.hasConsecutiveRecentMonths({
          ...saved,
          for (final record in records) record.month,
        }, currentMonth: _currentMonth)) {
      setState(
        () => _saveError = 'The latest six saved and entered billing months must be consecutive.',
      );
      return null;
    }
    return records;
  }

  void _reviewManualEntries() {
    if (_loading || _validatedRecords() == null) return;
    setState(() {
      _manualReview = true;
      _saveError = null;
    });
    _scrollManualToStart();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _manualReview && _source == _Source.manual) {
        _reviewHeading.requestFocus();
      }
    });
  }

  Future<void> _saveAll() async {
    final id = _id;
    if (id == null || _saving || _loading) return;
    final records = _validatedRecords();
    if (records == null) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final count = await ApiService.recordMonthlyConsumptionBatch(
        householdId: id,
        records: records,
      );
      if (!mounted) return;
      await showSuccessPopup(
        context,
        message: '$count billing months recorded successfully.',
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = error.message;
      });
      if (error.code == 'DUPLICATE_MONTHLY_CONSUMPTION' ||
          error.code == 'NON_CONSECUTIVE_MONTHLY_HISTORY' ||
          error.statusCode == null) {
        await _loadSavedMonths();
      }
    }
  }

  void _back() {
    if (_saving) return;
    if (_manualReview && _source == _Source.manual) {
      _editManualEntries();
    } else if (_source == null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _source = null);
    }
  }

  TextStyle get _secondary => TextStyle(
    color: LandingColors.textSecondary,
    fontSize: AppText.body,
    height: 1.5,
  );
  TextStyle get _title => TextStyle(
    color: LandingColors.textPrimary,
    fontWeight: FontWeight.w700,
    fontSize: AppText.cardTitle,
  );

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: _source == null && !_saving,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && _source != null) _back();
    },
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: Column(
          children: [
            const AppTopBar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppBackLink(
                          label: _source == null
                              ? widget.household.name
                              : _source == _Source.manual && _manualReview
                              ? 'Manual Input'
                              : 'Historical Options',
                          onPressed: _back,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Historical Consumption',
                          style: _title.copyWith(fontSize: AppText.pageTitle),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add billed monthly usage for ${widget.household.name}.',
                          style: _secondary,
                        ),
                        const SizedBox(height: 20),
                        if (_source == null)
                          _buildOptionSelector()
                        else if (_id == null)
                          GlassCard(
                            blur: 0,
                            child: Text(
                              'Save this household before adding historical consumption.',
                              style: _secondary,
                            ),
                          )
                        else ...[
                          if (_source == _Source.upload)
                            BillUploadForm(
                              householdId: _id,
                              pickImage: widget.pickBillImage,
                              enabled: !_saving,
                              onDraft: _reviewScan,
                            ),
                          if (_source == _Source.manual)
                            _buildManualCard()
                          else if (_reviewing) ...[
                            const SizedBox(height: 16),
                            _buildEntryCard(),
                          ],
                        ],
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

  Widget _buildOptionSelector() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth < 560
          ? constraints.maxWidth
          : (constraints.maxWidth - 16) / 2;
      return Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          _option(
            width,
            'Upload Electricity Bill',
            'Scan printed usage and review the draft.',
            Icons.document_scanner_outlined,
            _Source.upload,
          ),
          _option(
            width,
            'Manual Input',
            'Enter 6–120 billing months.',
            Icons.edit_note_rounded,
            _Source.manual,
          ),
        ],
      );
    },
  );

  Widget _option(
    double width,
    String title,
    String description,
    IconData icon,
    _Source source,
  ) => SizedBox(
    width: width,
    child: GlassCard(
      blur: 0,
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(LandingRadius.card),
          onTap: () => _select(source),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIconBadge(icon: icon, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _title),
                      const SizedBox(height: 4),
                      Text(description, style: _secondary),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: LandingColors.primary),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  String _readableMonth(DateTime month) =>
      MaterialLocalizations.of(context).formatMonthYear(month);

  DateTime _manualMonth(_HistoricalEntry entry) =>
      MonthlyConsumption.parseMonth(entry.month)!;

  Future<void> _chooseManualPeriod() async {
    final chosen = await showDialog<DateTime>(
      context: context,
      builder: (_) => _BillingPeriodDialog(
        initialMonth: _manualMonth(_entries.last),
        latestMonth: _currentMonth,
      ),
    );
    if (chosen == null || !mounted) return;

    final retained = {for (final entry in _entries) entry.month: entry};
    setState(() {
      _entries = List.generate(_entries.length, (index) {
        final month = _monthLabel(
          DateTime(chosen.year, chosen.month - _entries.length + 1 + index),
        );
        return retained[month] ?? _HistoricalEntry(month);
      });
      _validateEdits = false;
      _saveError = null;
    });
    _scrollManualToStart();
  }

  void _extendManualPeriod() {
    if (_entries.length >= 120) return;
    final first = _manualMonth(_entries.first);
    final earlier = DateTime(first.year, first.month - 1);
    setState(() {
      _entries.insert(0, _HistoricalEntry(_monthLabel(earlier)));
      _saveError = null;
    });
    _scrollManualToStart();
  }

  void _removeManualMonth() {
    if (_entries.length <= 6) return;
    setState(() {
      _entries.removeAt(0);
      _saveError = null;
    });
  }

  void _editManualEntries() {
    setState(() => _manualReview = false);
    _scrollManualToStart();
  }

  void _scrollManualToStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _manualScroll.hasClients) _manualScroll.jumpTo(0);
    });
  }

  Widget _buildManualCard() {
    final period =
        '${_readableMonth(_manualMonth(_entries.first))} – '
        '${_readableMonth(_manualMonth(_entries.last))}';
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_manualReview)
          Focus(
            focusNode: _reviewHeading,
            child: Semantics(
              header: true,
              child: Text('Review Monthly Records', style: _title),
            ),
          )
        else
          Text('Manual Input', style: _title),
        const SizedBox(height: 6),
        if (_manualReview)
          Text(
            'Check the billing months and kWh before saving.',
            style: _secondary,
          )
        else
          Text(
            'The latest six months in the combined history must be consecutive.',
            style: _secondary,
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Billing period', style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(period, style: _secondary),
              ],
            ),
            if (!_manualReview)
              OutlinedButton.icon(
                onPressed: _saving ? null : _chooseManualPeriod,
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Change period'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (!_manualReview) _buildManualProgress(),
        if (_loading) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(
            semanticsLabel: 'Checking saved billing months',
          ),
        ],
        if (_historyError case final error?) ...[
          const SizedBox(height: 8),
          Text(error, style: _secondary),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _saving ? null : _loadSavedMonths,
              child: const Text('Retry History Check'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _buildManualTable(),
        const SizedBox(height: 12),
        if (_saveError case final error?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (!_manualReview) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _saving || _entries.length >= 120
                    ? null
                    : _extendManualPeriod,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add earlier month'),
              ),
              if (_entries.length > 6)
                TextButton(
                  onPressed: _saving ? null : _removeManualMonth,
                  child: const Text('Remove earliest month'),
                ),
              Text('${_entries.length} of 120 months', style: _secondary),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_manualReview)
                OutlinedButton(
                  onPressed: _saving ? null : _editManualEntries,
                  child: const Text('Edit entries'),
                ),
              FilledButton.icon(
                onPressed: _saving || _loading
                    ? null
                    : (_manualReview ? _saveAll : _reviewManualEntries),
                icon: Icon(
                  _manualReview
                      ? Icons.check_rounded
                      : Icons.arrow_forward_rounded,
                ),
                label: Text(
                  _saving
                      ? 'Saving…'
                      : (_manualReview ? 'Confirm and Save' : 'Review entries'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return GlassCard(
      blur: 0,
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        autovalidateMode: _validateEdits
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: content,
      ),
    );
  }

  Widget _buildManualProgress() {
    final complete = _entries
        .where(
          (entry) =>
              !(_savedMonths?.contains(_manualMonth(entry)) ?? false) &&
              MonthlyConsumption.validateKwh(entry.kwh) == null,
        )
        .length;
    return Row(
      children: [
        Expanded(
          child: LinearProgressIndicator(
            value: complete / _entries.length,
            color: LandingColors.primary,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
            semanticsLabel: 'Completed monthly records',
          ),
        ),
        const SizedBox(width: 12),
        Text('$complete of ${_entries.length} complete', style: _secondary),
      ],
    );
  }

  Widget _buildManualTable() => Container(
    key: const ValueKey("manual-consumption-table"),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      border: Border.all(color: LandingColors.border),
      borderRadius: BorderRadius.circular(LandingRadius.control),
    ),
    child: Column(
      children: [
        ColoredBox(
          color: LandingColors.backgroundSoft,
          child: _manualTableRow(
            month: _columnTitle('Billing month'),
            consumption: _columnTitle('Consumption (kWh)'),
            status: _columnTitle('Status'),
          ),
        ),
        Divider(height: 1, color: LandingColors.border),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 352),
          child: Scrollbar(
            controller: _manualScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _manualScroll,
              primary: false,
              child: FocusTraversalGroup(
                policy: WidgetOrderTraversalPolicy(),
                child: Column(
                  children: [
                    for (final (index, entry) in _entries.indexed) ...[
                      if (index > 0)
                        Divider(height: 1, color: LandingColors.border),
                      _buildManualRow(entry),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _columnTitle(String label) => Semantics(
    header: true,
    child: Text(label, style: Theme.of(context).textTheme.labelLarge),
  );

  Widget _manualTableRow({
    required Widget month,
    required Widget consumption,
    required Widget status,
  }) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(12, 5, 16, 5),
    child: Row(
      children: [
        Expanded(flex: 5, child: month),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: consumption),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          child: Align(alignment: AlignmentDirectional.center, child: status),
        ),
      ],
    ),
  );

  Widget _buildManualRow(_HistoricalEntry entry) {
    final month = _manualMonth(entry);
    final label = _readableMonth(month);
    final saved = _savedMonths?.contains(month) ?? false;
    final invalid = MonthlyConsumption.validateKwh(entry.kwh) != null;
    final hasError = saved || (_validateEdits && invalid);
    final complete = !saved && !invalid;
    final colors = Theme.of(context).colorScheme;
    final status = saved
        ? 'Already saved'
        : (complete ? 'Complete' : (hasError ? 'Check value' : 'Pending'));
    return KeyedSubtree(
      key: ObjectKey(entry),
      child: _manualTableRow(
        month: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
            if (saved)
              Text(
                'This month is already saved',
                style: TextStyle(
                  color: colors.error,
                  fontSize: AppText.caption,
                ),
              ),
          ],
        ),
        consumption: _manualReview
            ? Text(double.parse(entry.kwh.trim()).toStringAsFixed(2))
            : Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 144),
                  child: Semantics(
                    label: 'Consumption in kWh for $label',
                    child: TextFormField(
                      key: ValueKey('manual-kwh-${entry.month}'),
                      initialValue: entry.kwh,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'kWh',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        errorMaxLines: 4,
                      ),
                      onChanged: (value) => setState(() {
                        entry.kwh = value;
                        _saveError = null;
                      }),
                      validator: MonthlyConsumption.validateKwh,
                    ),
                  ),
                ),
              ),
        status: Tooltip(
          message: status,
          child: Icon(
            hasError
                ? Icons.error_outline_rounded
                : (complete
                      ? Icons.check_circle_rounded
                      : Icons.circle_outlined),
            size: 18,
            color: hasError
                ? colors.error
                : (complete
                      ? LandingColors.secondary
                      : LandingColors.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _buildEntryCard() => GlassCard(
    blur: 0,
    child: Form(
      key: _formKey,
      autovalidateMode: _validateEdits
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _reviewing ? 'Review Historical Consumption' : 'Manual Input',
            style: _title,
          ),
          const SizedBox(height: 6),
          Text(
            'Enter 6–120 new billing months. The latest six months in the combined history must be consecutive.',
            style: _secondary,
          ),
          if (_reviewing)
            Text(
              'Fill in blank months and check scanned values against the bill.',
              style: _secondary,
            ),
          if (_entries.length == 6)
            TextButton(
              onPressed: _saving ? null : _changeLatestMonth,
              child: const Text('Choose Six-Month Period'),
            ),
          if (_loading)
            const LinearProgressIndicator(
              semanticsLabel: 'Checking saved billing months',
            ),
          if (_historyError case final error?) ...[
            Text(error, style: _secondary),
            TextButton(
              onPressed: _loadSavedMonths,
              child: const Text('Retry History Check'),
            ),
          ],
          for (final (index, entry) in _entries.indexed)
            _buildMonthInputRow(index, entry),
          const SizedBox(height: 12),
          if (_saveError case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _saving || _entries.length >= 120 ? null : _addMonth,
                icon: const Icon(Icons.add),
                label: Text('Add Month (${_entries.length}/120)'),
              ),
              FilledButton.icon(
                onPressed: _saving || _loading ? null : _saveAll,
                icon: const Icon(Icons.check_rounded),
                label: Text(_saving ? 'Saving…' : 'Confirm and Save'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildMonthInputRow(int index, _HistoricalEntry entry) => Padding(
    key: ObjectKey(entry),
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            initialValue: entry.month,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: 'Billing Month ${index + 1}',
              hintText: 'YYYY-MM',
            ),
            onChanged: (value) => entry.month = value,
            validator: (value) => _validateMonth(value, entry),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            initialValue: entry.kwh,
            enabled: !_saving,
            decoration: InputDecoration(labelText: 'Billed kWh ${index + 1}'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => entry.kwh = value,
            validator: MonthlyConsumption.validateKwh,
          ),
        ),
        if (_entries.length > 6)
          IconButton(
            tooltip: 'Remove month ${index + 1}',
            onPressed: _saving
                ? null
                : () => setState(() {
                    _entries.remove(entry);
                    _saveError = null;
                  }),
            icon: const Icon(Icons.remove_circle_outline),
          ),
      ],
    ),
  );
}

class _BillingPeriodDialog extends StatefulWidget {
  const _BillingPeriodDialog({
    required this.initialMonth,
    required this.latestMonth,
  });

  final DateTime initialMonth;
  final DateTime latestMonth;

  @override
  State<_BillingPeriodDialog> createState() => _BillingPeriodDialogState();
}

class _BillingPeriodDialogState extends State<_BillingPeriodDialog> {
  late int _year = widget.initialMonth.year;
  late int _month = widget.initialMonth.month;
  int get _lastMonth =>
      _year == widget.latestMonth.year ? widget.latestMonth.month : 12;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return AlertDialog(
      title: const Text('Choose billing period'),
      scrollable: true,
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              initialValue: _year,
              isExpanded: true,
              menuMaxHeight: 280,
              decoration: const InputDecoration(labelText: 'Year'),
              items: [
                for (var year = widget.latestMonth.year; year >= 1900; year--)
                  DropdownMenuItem(value: year, child: Text('$year')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _year = value;
                  if (_month > _lastMonth) _month = _lastMonth;
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey(_year),
              initialValue: _month,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Last billing month',
              ),
              items: [
                for (var month = 1; month <= _lastMonth; month++)
                  DropdownMenuItem(
                    value: month,
                    child: Text(
                      localizations.formatMonthYear(DateTime(_year, month)),
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _month = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(DateTime(_year, _month)),
          child: const Text('Apply period'),
        ),
      ],
    );
  }
}
