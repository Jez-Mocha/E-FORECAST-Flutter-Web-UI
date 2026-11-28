import 'dart:io';

import 'package:e_forecast/screens/record_consumption_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'record_consumption_test.dart' show field, iso, tapOption;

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
  final screen = find.byType(RecordConsumptionScreen);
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
        final household = (await tester.runAsync(() async {
          final stamp = DateTime.now().millisecondsSinceEpoch;
          await ApiService.register(
            username: 'web_ocr_$stamp',
            email: 'web_ocr_$stamp@gmail.com',
            password: 'local-ocr-$stamp',
          );
          final home = await ApiService.createHousehold(
            householdName: 'Synthetic OCR web test',
            address: 'Test street, Test city',
            meterNumber: 'OCR-$stamp',
            numberOfAppliances: 8,
            electricityProvider: 'ANECO',
            billingCycleDay: 18,
          );
          for (var offset = -5; offset <= -2; offset++) {
            await ApiService.recordMonthlyConsumption(
              householdId: home.id!,
              billingMonth: month(offset),
              consumptionKwh: 100,
            );
          }
          return home;
        }))!;
        final id = household.id!;
        final image = File(_imagePath).readAsBytesSync();

        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(navigatorKey: navigator, home: const Scaffold()),
        );
        Future<bool?> open() => navigator.currentState!.push<bool>(
          MaterialPageRoute(
            builder: (_) => RecordConsumptionScreen(
              household: household,
              pickBillImage: () async => XFile.fromData(
                image,
                path: 'synthetic.png',
                name: 'synthetic.png',
              ),
            ),
          ),
        );

        final manual = open();
        await tester.pumpAndSettle();
        await tapOption(tester, 'Manual Entry');
        await tapOption(tester, 'Single Month');
        await tester.enterText(field('Consumption in kWh'), '120.25');
        final success = find.text('Consumption recorded successfully.');
        await _submitLive(
          tester,
          find.widgetWithText(ElevatedButton, 'Record Consumption'),
          success,
        );
        await _closeSuccess(tester, manual);

        final scanned = open();
        await tester.pumpAndSettle();
        await tapOption(tester, 'Upload Electricity Bill');
        await tapOption(tester, 'Choose Bill Image');
        await _submitLive(
          tester,
          find.text('Scan Bill'),
          find.text('Review Bill Details'),
        );
        expect(
          tester.widget<TextField>(field('Billing Month')).controller!.text,
          monthText(-1),
        );
        expect(
          tester
              .widget<TextField>(field('Consumption in kWh'))
              .controller!
              .text,
          '186.25',
        );
        expect(
          tester
              .widget<TextField>(field('Total Bill Amount (₱)'))
              .controller!
              .text,
          '2145.75',
        );
        final before = (await tester.runAsync(
          () => ApiService.getMonthlyConsumptionHistory(id),
        ))!;
        expect(before, hasLength(5));
        await tester.runAsync(
          () => expectLater(
            ApiService.generateForecast(householdId: id),
            throwsA(
              isA<ApiException>().having(
                (e) => e.code,
                'code',
                'INSUFFICIENT_HISTORICAL_DATA',
              ),
            ),
          ),
        );

        await tester.enterText(field('Billing Month'), monthText(0));
        await tester.enterText(field('Consumption in kWh'), '185.75');
        await _submitLive(
          tester,
          find.text('Confirm and Save'),
          find.textContaining('already exists'),
        );
        await tester.enterText(field('Billing Month'), monthText(-1));
        await _submitLive(tester, find.text('Confirm and Save'), success);
        await _closeSuccess(tester, scanned);

        await tester.runAsync(() async {
          final history = await ApiService.getMonthlyConsumptionHistory(id);
          expect(history, hasLength(6));
          expect(
            history.singleWhere((row) => row.month == month(-1)).kwh,
            185.75,
          );
          expect(
            history.singleWhere((row) => row.month == month(0)).kwh,
            120.25,
          );
          final forecast = await ApiService.generateForecast(householdId: id);
          expect(forecast.month, month(1));
        });
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => IOClient(_RealHttpOverrides().createHttpClient(null)));
    },
    skip: _imagePath.isEmpty,
  );
}
