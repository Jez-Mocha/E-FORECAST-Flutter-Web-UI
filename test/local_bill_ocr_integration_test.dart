import 'dart:io';

import 'package:e_forecast/models/household.dart';
import 'package:e_forecast/screens/historical_consumption_screen.dart';
import 'package:e_forecast/screens/usage_history_screen.dart';
import 'package:e_forecast/screens/usage_monitoring_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'record_consumption_test.dart' show field, iso, manualField, tapOption;

const _imagePath = String.fromEnvironment('LOCAL_OCR_BILL_PNG');

class _RealHttpOverrides extends HttpOverrides {}

/// Tap with real network I/O enabled. Pump the fake-time UI while waiting
/// for the backend response so loading indicators cannot stall pumpAndSettle.
Future<void> _submitLive(
  WidgetTester tester,
  Finder button,
  Finder outcome,
) async {
  await tester.ensureVisible(button);
  await tester.runAsync(() => tester.tap(button));
  await _waitFor(tester, outcome);
}

Future<void> _waitFor(WidgetTester tester, Finder outcome) async {
  for (var step = 0; step < 300; step++) {
    await tester.pump(const Duration(milliseconds: 32));
    if (outcome.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
  expect(outcome, findsOneWidget);
}

Future<void> _closeSuccess(WidgetTester tester, Future<bool?> result) async {
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(find.text('Done'));
  final screen = find.byType(HistoricalConsumptionScreen);
  for (var step = 0; step < 100 && screen.evaluate().isNotEmpty; step++) {
    await tester.pump(const Duration(milliseconds: 32));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  expect(screen, findsNothing);
  expect(await result, isTrue);
}

void main() {
  tearDown(ApiService.logout);

  testWidgets(
    'live manual and OCR forms save to isolated PostgreSQL after review',
    (tester) async {
      final url = Uri.parse(ApiService.baseUrl);
      expect(url.scheme, 'http');
      expect(url.host, '127.0.0.1');
      expect(url.hasPort, isTrue);
      expect(url.port, isNot(8000));

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 1150);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now();
      DateTime month(int offset) => DateTime(now.year, now.month + offset);
      String monthText(int offset) => iso(month(offset)).substring(0, 7);

      await http.runWithClient(() async {
        final homes = (await tester.runAsync(() async {
          final stamp = DateTime.now().millisecondsSinceEpoch;
          await ApiService.register(
            username: 'web_reconciled_$stamp',
            email: 'web_reconciled_$stamp@gmail.com',
            password: 'local-ocr-$stamp',
          );
          Future<Household> home(String suffix) => ApiService.createHousehold(
            householdName: 'Historical test $suffix',
            address: 'Test street, Test city',
            meterNumber: '$suffix-$stamp',
            numberOfAppliances: 8,
            electricityProvider: 'ANECO',
            billingCycleDay: 18,
          );
          return (manual: await home('MANUAL'), scan: await home('OCR'));
        }))!;
        final id = homes.scan.id!;
        final image = File(_imagePath).readAsBytesSync();

        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(navigatorKey: navigator, home: const Scaffold()),
        );
        Future<bool?> open(Widget child) => navigator.currentState!.push<bool>(
          MaterialPageRoute(builder: (_) => child),
        );

        final confirm = find.byWidgetPredicate(
          (widget) =>
              widget is FilledButton &&
              widget.onPressed != null &&
              widget.child != null,
        );
        final success = find.text('6 billing months recorded successfully.');
        final manual = open(
          HistoricalConsumptionScreen(household: homes.manual),
        );
        await tester.pumpAndSettle();
        await _submitLive(tester, find.text('Manual Input'), manualField(6));
        await _waitFor(
          tester,
          find.descendant(of: confirm, matching: find.text('Review entries')),
        );
        for (var index = 1; index <= 6; index++) {
          final input = manualField(index);
          await tester.ensureVisible(input);
          await tester.enterText(input, '100.25');
        }
        await tapOption(tester, 'Review entries');
        await _submitLive(tester, find.text('Confirm and Save'), success);
        await _closeSuccess(tester, manual);

        final scanned = open(
          HistoricalConsumptionScreen(
            household: homes.scan,
            pickBillImage: () async => XFile.fromData(
              image,
              path: 'synthetic.png',
              name: 'synthetic.png',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _submitLive(
          tester,
          find.text('Upload Electricity Bill'),
          find.text('Choose Bill Image'),
        );
        await tapOption(tester, 'Choose Bill Image');
        await _submitLive(
          tester,
          find.text('Scan Bill'),
          find.text('Review Historical Consumption'),
        );
        expect(
          tester.widget<TextField>(field('Billing Month 1')).controller!.text,
          monthText(-5),
        );
        expect(
          tester.widget<TextField>(field('Billed kWh 1')).controller!.text,
          '186.25',
        );
        expect(
          tester.widget<TextField>(field('Billed kWh 3')).controller!.text,
          '',
        );
        expect(
          tester.widget<TextField>(field('Billed kWh 6')).controller!.text,
          '120.25',
        );
        final before = (await tester.runAsync(
          () => ApiService.getMonthlyConsumptionHistory(id),
        ))!;
        expect(before, isEmpty);

        await tester.ensureVisible(field('Billed kWh 1'));
        await tester.enterText(field('Billed kWh 1'), '185.75');
        for (var index = 3; index <= 5; index++) {
          final input = field('Billed kWh $index');
          await tester.ensureVisible(input);
          await tester.enterText(input, '100');
        }
        await _waitFor(
          tester,
          find.descendant(of: confirm, matching: find.text('Confirm and Save')),
        );
        await _submitLive(tester, find.text('Confirm and Save'), success);
        await _closeSuccess(tester, scanned);

        await tester.runAsync(() async {
          expect(
            await ApiService.getMonthlyConsumptionHistory(homes.manual.id!),
            hasLength(6),
          );
          final history = await ApiService.getMonthlyConsumptionHistory(id);
          expect(history, hasLength(6));
          expect(
            history.singleWhere((row) => row.month == month(-5)).kwh,
            185.75,
          );
          expect(
            history.singleWhere((row) => row.month == month(0)).kwh,
            120.25,
          );
          await expectLater(
            ApiService.recordMonthlyConsumptionBatch(
              householdId: id,
              records: history,
            ),
            throwsA(
              isA<ApiException>().having(
                (error) => error.code,
                'code',
                'DUPLICATE_MONTHLY_CONSUMPTION',
              ),
            ),
          );
          expect(
            await ApiService.getMonthlyConsumptionHistory(id),
            hasLength(6),
          );
          final forecast = await ApiService.generateForecast(householdId: id);
          expect(forecast.month, month(1));
        });
        // Fetch actual billed records through both reporting screens.
        for (final view in [
          UsageHistoryScreen(household: homes.scan),
          UsageMonitoringScreen(household: homes.scan),
        ]) {
          await tester.runAsync(() async {
            open(view);
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
          });
          final monthlyTab = find.text('Billed Monthly Usage').hitTestable();
          await _waitFor(tester, monthlyTab);
          await _submitLive(tester, monthlyTab, find.text('185.75 kWh'));
          navigator.currentState!.pop();
          await tester.pumpAndSettle();
        }
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => IOClient(_RealHttpOverrides().createHttpClient(null)));
    },
    skip: _imagePath.isEmpty,
  );
}
