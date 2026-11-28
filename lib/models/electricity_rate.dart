import 'billing_data.dart';

/// Provider metadata and the latest residential publication for a carousel card.
class ElectricityRate {
  final String code;
  final String provider;
  final String area;
  final ProviderRate? publication;

  const ElectricityRate({
    required this.code,
    required this.provider,
    required this.area,
    this.publication,
  });

  ElectricityRate withPublication(ProviderRate? rate) => ElectricityRate(
    code: code,
    provider: provider,
    area: area,
    publication: rate,
  );

  String get rateText => publication == null
      ? 'Rate unavailable'
      : '₱${formatRate(publication!.ratePerKwh)} / kWh';
}

String formatRate(double rate) =>
    rate.toStringAsFixed(4).replaceFirst(RegExp(r'0{1,2}$'), '');

const List<ElectricityRate> electricityRates = [
  ElectricityRate(code: 'ANECO', provider: 'ANECO', area: 'Agusan del Norte'),
  ElectricityRate(
    code: 'DLPC',
    provider: 'Davao Light',
    area: 'Davao City area',
  ),
  ElectricityRate(code: 'DORECO', provider: 'DORECO', area: 'Davao Oriental'),
];
