/// The last saved cumulative reading and its date.
typedef MeterReading = ({double value, DateTime date});

class ProviderRate {
  const ProviderRate({
    required this.id,
    required this.ratePerKwh,
    required this.effectiveDate,
    this.provider,
    this.sourceUrl,
    this.remarks,
    this.createdAt,
    this.billingPeriodEnd,
    this.verifiedAt,
    this.sourceType,
    this.status,
  });

  final int id;
  final String? provider;
  final double ratePerKwh;
  final DateTime effectiveDate;
  final String? sourceUrl;
  final String? remarks;
  final DateTime? createdAt;
  final DateTime? billingPeriodEnd;
  final DateTime? verifiedAt;
  final String? sourceType;
  final String? status;

  factory ProviderRate.fromJson(Map<String, dynamic> json) => ProviderRate(
    id: json['rate_id'] as int,
    ratePerKwh: (json['rate_per_kwh'] as num).toDouble(),
    effectiveDate: DateTime.parse(json['effective_date'] as String),
    provider: json['provider'] as String?,
    sourceUrl: json['source_url'] as String?,
    remarks: json['remarks'] as String?,
    createdAt: DateTime.tryParse('${json['created_at'] ?? ''}'),
    billingPeriodEnd: DateTime.tryParse('${json['billing_period_end']}'),
    verifiedAt: DateTime.tryParse('${json['verified_at']}'),
    sourceType: json['source_type'] as String?,
    status: json['status'] as String?,
  );
}

class MonthlyConsumption {
  const MonthlyConsumption({required this.month, required this.kwh});

  final DateTime month;
  final double kwh;

  static String? validateKwh(String? value) {
    final kwh = double.tryParse(value?.trim() ?? '');
    if (kwh == null || !kwh.isFinite || kwh < 0.01) {
      return 'Enter a consumption total of at least 0.01 kWh';
    }
    if (kwh > 99_999_999.99) return 'Consumption exceeds the supported range';
    return null;
  }

  static DateTime? parseMonth(String value) {
    final match = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$').firstMatch(value.trim());
    if (match == null) return null;
    final year = int.parse(match[1]!);
    return year == 0 ? null : DateTime(year, int.parse(match[2]!));
  }

  static bool hasConsecutiveRecentMonths(
    Iterable<DateTime> months, {
    required DateTime currentMonth,
  }) {
    final sorted = months.toList()..sort((a, b) => b.compareTo(a));
    if (sorted.length < 6 || sorted.first.isAfter(currentMonth)) return false;
    final latest = sorted.first;
    return List.generate(
      5,
      (i) => DateTime(latest.year, latest.month - i - 1),
    ).indexed.every((entry) => sorted[entry.$1 + 1] == entry.$2);
  }

  factory MonthlyConsumption.fromJson(Map<String, dynamic> json) =>
      MonthlyConsumption(
        month:
            parseMonth(json['billing_month'] as String) ??
            (throw const FormatException('Invalid billing month')),
        kwh: (json['consumption_kwh'] as num).toDouble(),
      );
}

/// A printed historical month may have an unreadable consumption value.
class HistoricalOcrRecord {
  const HistoricalOcrRecord({required this.month, this.kwh});

  final DateTime month;
  final double? kwh;

  factory HistoricalOcrRecord.fromJson(Map<String, dynamic> json) =>
      HistoricalOcrRecord(
        month:
            MonthlyConsumption.parseMonth(json['billing_month'] as String) ??
            (throw const FormatException('Invalid OCR billing month')),
        kwh: (json['consumption_kwh'] as num?)?.toDouble(),
      );
}

/// An OCR draft. Every field requires review before saving consumption.
class BillOcrDraft {
  const BillOcrDraft({
    this.billingMonth,
    this.consumptionKwh,
    this.totalBillAmount,
    this.historicalRecords = const [],
  });

  final String? billingMonth;
  final double? consumptionKwh;
  final double? totalBillAmount;
  final List<HistoricalOcrRecord> historicalRecords;

  factory BillOcrDraft.fromJson(Map<String, dynamic> json) => BillOcrDraft(
    billingMonth: json['billing_month'] as String?,
    consumptionKwh: (json['consumption_kwh'] as num?)?.toDouble(),
    totalBillAmount: (json['total_bill_amount'] as num?)?.toDouble(),
    historicalRecords: ((json['historical_records'] as List?) ?? const [])
        .map((row) => HistoricalOcrRecord.fromJson(row as Map<String, dynamic>))
        .toList(growable: false),
  );
}
