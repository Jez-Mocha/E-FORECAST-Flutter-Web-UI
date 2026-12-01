import 'package:e_forecast/models/billing_data.dart';
import 'package:e_forecast/models/household.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _enabled = bool.fromEnvironment('RUN_LOCAL_BACKEND_TEST');
const _adminUsername = String.fromEnvironment('LOCAL_ADMIN_USERNAME');
const _adminPassword = String.fromEnvironment('LOCAL_ADMIN_PASSWORD');

Matcher _apiError(String code, int status) => throwsA(
  isA<ApiException>()
      .having((error) => error.code, 'code', code)
      .having((error) => error.statusCode, 'status', status),
);

void main() {
  tearDown(ApiService.logout);

  test(
    'Flutter API client integrates household, history, forecast and admin flows',
    () async {
      final url = Uri.parse(ApiService.baseUrl);
      expect(url.scheme, 'http');
      expect(url.host, '127.0.0.1');
      expect(url.hasPort, isTrue);
      expect(url.port, isNot(8000));
      expect(_adminUsername, isNotEmpty);
      expect(_adminPassword, isNotEmpty);
      expect(await ApiService.testConnection(), isTrue);

      final epoch = DateTime.now().millisecondsSinceEpoch;
      final username = 'web_test_$epoch';
      final password = 'Local!household-$epoch';
      await ApiService.register(
        username: username,
        email: '$username@gmail.com',
        password: password,
      );
      final household = await ApiService.createHousehold(
        householdName: 'Web integration home',
        address: 'Test street, Test city',
        meterNumber: 'WEB-$epoch',
        numberOfAppliances: 68,
        electricityProvider: 'ANECO',
      );
      final id = household.id!;
      expect(household.numberOfAppliances, 68);
      expect(household.billingCycleDay, isNull);

      final updated = await ApiService.updateHouseholdDetails(
        householdId: id,
        meterNumber: 'NEW-$epoch',
        electricityProvider: 'ANECO',
        numberOfAppliances: 69,
      );
      expect(updated.meterNumber, 'NEW-$epoch');
      expect(updated.numberOfAppliances, 69);
      expect(updated.billingCycleDay, isNull);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final meter = await ApiService.recordConsumption(
        householdId: id,
        consumptionDate: today,
        previousReadingDate: yesterday,
        meterPrevious: 100,
        meterCurrent: 112.5,
      );
      expect(meter['kwh'], 12.5);
      await expectLater(
        ApiService.updateHouseholdDetails(
          householdId: id,
          meterNumber: 'BLOCKED-$epoch',
          electricityProvider: 'ANECO',
        ),
        _apiError('METER_HAS_READING_HISTORY', 409),
      );
      await expectLater(
        ApiService.updateAdminBillingCycle(
          householdId: id,
          billingCycleDay: 20,
        ),
        _apiError('FORBIDDEN', 403),
      );
      await expectLater(
        ApiService.generateForecast(householdId: id),
        _apiError('INSUFFICIENT_HISTORICAL_DATA', 422),
      );

      DateTime month(int offset) => DateTime(now.year, now.month + offset);
      List<MonthlyConsumption> records(List<int> offsets) => [
        for (final offset in offsets)
          MonthlyConsumption(month: month(offset), kwh: 100 + offset / 2),
      ];
      Future<int> batch(List<int> offsets) =>
          ApiService.recordMonthlyConsumptionBatch(
            householdId: id,
            records: records(offsets),
          );

      await expectLater(
        batch([-5, -4, -3, -2, -1, 1]),
        _apiError('FUTURE_BILLING_MONTH', 422),
      );
      await expectLater(
        batch([-6, -5, -4, -3, -2, -2]),
        _apiError('DUPLICATE_MONTHS_IN_BATCH', 422),
      );
      await expectLater(
        batch([-6, -5, -4, -3, -2, 0]),
        _apiError('NON_CONSECUTIVE_MONTHLY_HISTORY', 422),
      );
      expect(await ApiService.getMonthlyConsumptionHistory(id), isEmpty);

      for (final record in records([-7, -6, -5, -4, -3, -1])) {
        await ApiService.recordMonthlyConsumption(
          householdId: id,
          billingMonth: record.month,
          consumptionKwh: record.kwh,
        );
      }
      await expectLater(
        ApiService.generateForecast(householdId: id),
        _apiError('INVALID_MONTHLY_HISTORY', 422),
      );

      await expectLater(
        batch([-12, -11, -10, -9, -8, -7]),
        _apiError('DUPLICATE_MONTHLY_CONSUMPTION', 409),
      );
      expect(await ApiService.getMonthlyConsumptionHistory(id), hasLength(6));
      expect(await batch([-12, -11, -10, -9, -8, -2]), 6);
      final history = await ApiService.getMonthlyConsumptionHistory(id);
      expect(history, hasLength(12));
      expect(await batch(List.generate(120, (index) => -13 - index)), 120);
      expect(await ApiService.getMonthlyConsumptionHistory(id), hasLength(132));
      final latestSix = await ApiService.getMonthlyConsumptionHistory(
        id,
        startMonth: month(-6),
        endMonth: month(-1),
      );
      expect(latestSix, hasLength(6));
      expect(history.singleWhere((row) => row.month == month(-7)).kwh, 96.5);
      expect((await ApiService.getConsumptionHistory(id)).single.kwh, 12.5);
      final summary = await ApiService.getUsageSummary(
        householdId: id,
        startDate: yesterday,
        endDate: today,
      );
      expect(summary.totalKwh, 12.5);
      expect(summary.daysRecorded, 1);
      await expectLater(
        ApiService.generateForecast(householdId: id),
        _apiError('BILLING_CYCLE_NOT_ASSIGNED', 422),
      );
      await ApiService.login(
        usernameOrEmail: _adminUsername,
        password: _adminPassword,
      );
      await ApiService.updateAdminBillingCycle(
        householdId: id,
        billingCycleDay: 18,
      );
      await ApiService.login(usernameOrEmail: username, password: password);
      final forecast = await ApiService.generateForecast(householdId: id);
      expect(forecast.month, month(1));
      expect(forecast.provider, 'ANECO');
      final rate = await ApiService.getCurrentElectricityRate(
        id,
        asOf: DateTime(month(1).year, month(1).month, 18),
      );
      expect(rate, isNotNull);
      expect(forecast.ratePerKwh, rate.ratePerKwh);
      expect(forecast.rateBillingPeriodEnd, rate.billingPeriodEnd);
      expect(forecast.rateSourceUrl, rate.sourceUrl);
      expect(
        forecast.estimatedBill,
        closeTo(forecast.predictedKwh * rate.ratePerKwh, 0.08),
      );

      await ApiService.login(
        usernameOrEmail: _adminUsername,
        password: _adminPassword,
      );
      await ApiService.updateAdminBillingCycle(
        householdId: id,
        billingCycleDay: 20,
      );
      final adminRow = (await ApiService.getAdminHouseholds()).singleWhere(
        (row) => row['household_id'] == id,
      );
      expect(adminRow, containsPair('billing_cycle_day', 20));
      expect(adminRow, containsPair('meter_number', 'NEW-$epoch'));
      expect(adminRow, containsPair('number_of_appliances', 69));
      expect(adminRow, containsPair('electricity_provider', 'ANECO'));
      expect(adminRow, containsPair('consumption_records', 1));

      await ApiService.login(usernameOrEmail: username, password: password);
      final refreshed = (await ApiService.getHouseholds())
          .map(Household.fromJson)
          .singleWhere((row) => row.id == id);
      expect(refreshed.billingCycleDay, 20);
      expect(refreshed.numberOfAppliances, 69);
    },
    skip: _enabled
        ? false
        : 'Requires the isolated loopback backend and test admin.',
  );
}
