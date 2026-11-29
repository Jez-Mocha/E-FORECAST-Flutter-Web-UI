import 'package:flutter/material.dart';

import '../landing/landing_widgets.dart' show LandingCard, LandingStatTile;
import '../models/billing_data.dart';
import '../services/api_service.dart';
import '../theme/app_tokens.dart';

/// Displays actual monthly bill totals independently of meter readings.
class MonthlyUsagePanel extends StatefulWidget {
  const MonthlyUsagePanel({
    super.key,
    required this.householdId,
    this.showSummary = false,
  });

  final int householdId;
  final bool showSummary;

  @override
  State<MonthlyUsagePanel> createState() => _MonthlyUsagePanelState();
}

class _MonthlyUsagePanelState extends State<MonthlyUsagePanel> {
  late var _history = ApiService.getMonthlyConsumptionHistory(
    widget.householdId,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<MonthlyConsumption>>(
    future: _history,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const LinearProgressIndicator(
          semanticsLabel: 'Loading billed months',
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        return _status(
          error is ApiException
              ? error.message
              : 'Could not load billed months.',
          retry: true,
        );
      }
      final records = snapshot.data ?? [];
      if (records.isEmpty) {
        return _status(
          'No billed months yet. Add them with Record Consumption.',
        );
      }

      final rows = records.toList()..sort((a, b) => b.month.compareTo(a.month));
      final localizations = MaterialLocalizations.of(context);
      final total = rows.fold<double>(0, (total, row) => total + row.kwh);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showSummary) ...[
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                LandingStatTile(
                  label: 'Total Billed Usage',
                  value: _kwh(total),
                  caption: '${rows.length} saved billing months',
                  highlight: true,
                ),
                LandingStatTile(
                  label: 'Average per Billed Month',
                  value: _kwh(total / rows.length),
                  caption: 'Across saved billing months',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          LandingCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: DataTable(
                    horizontalMargin: 8,
                    columnSpacing: 16,
                    columns: const [
                      DataColumn(label: Text('Billing Month')),
                      DataColumn(label: Text('Billed Usage'), numeric: true),
                    ],
                    rows: [
                      for (final row in rows)
                        DataRow(
                          cells: [
                            DataCell(
                              Text(localizations.formatMonthYear(row.month)),
                            ),
                            DataCell(Text(_kwh(row.kwh))),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  String _kwh(double value) => '${value.toStringAsFixed(2)} kWh';

  Widget _status(String message, {bool retry = false}) => LandingCard(
    padding: const EdgeInsets.all(AppSpacing.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        if (retry)
          TextButton(
            onPressed: () => setState(() {
              _history = ApiService.getMonthlyConsumptionHistory(
                widget.householdId,
              );
            }),
            child: const Text('Try Again'),
          ),
      ],
    ),
  );
}
