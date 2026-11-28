import 'dart:convert';

import 'package:e_forecast/models/household.dart';
import 'package:e_forecast/screens/record_consumption_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/theme/landing_colors.dart';
import 'package:e_forecast/widgets/bill_upload_form.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_service_test.dart' show jsonResponse, testToken;

const _testPng =
    'iVBORw0KGgoAAAANSUhEUgAAAKAAAACgAQAAAACjtFqAAAAAJElEQVR42u3IQQEAAAQEsKN/ZwKIYHuuJldHSimllFJKKd/lAlQ8Aj/C4DGCAAAAAElFTkSuQmCC';
const role = 'HOUSEHOLD_USER';
const household = Household(
  id: 7,
  name: 'Test home',
  street: 'Test street',
  city: 'Test city',
  numberOfAppliances: 2,
  provider: 'ANECO',
  ratePerKwh: null,
  billingCycleDay: 25,
);

String iso(DateTime date) => date.toIso8601String().split('T').first;

Finder field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<Future<bool?>> openForm(
  WidgetTester tester, {
  BillImagePicker? pickBillImage,
  Size size = const Size(1440, 1150),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await ApiService.login(usernameOrEmail: 'example', password: 'test input');
  final navigator = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(navigatorKey: navigator, home: const Scaffold()),
  );
  final result = navigator.currentState!.push<bool>(
    MaterialPageRoute(
      builder: (_) => RecordConsumptionScreen(
        household: household,
        pickBillImage: pickBillImage,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return result;
}

Future<void> tapOption(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.tap(target);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> selectManual(WidgetTester tester, String method) async {
  await tapOption(tester, 'Manual Entry');
  await tapOption(tester, method);
}

Future<void> submit(WidgetTester tester) async {
  final button = find.widgetWithText(ElevatedButton, 'Record Consumption');
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> confirmSuccess(WidgetTester tester, Future<bool?> result) async {
  expect(find.text('Consumption recorded successfully.'), findsOneWidget);
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
  expect(await result, isTrue);
  ApiService.logout();
}

void main() {
  tearDown(ApiService.logout);

  testWidgets(
    'shows only the current step and returns through the choices in dark mode',
    (tester) async {
      var reads = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        reads++;
        expect(request.url.path, '/api/consumption/latest-meter');
        return jsonResponse({'has_previous_record': false}, 200);
      });

      await http.runWithClient(() async {
        final result = await openForm(tester, size: const Size(390, 850));
        ThemeController.setMode(ThemeMode.dark);
        await tester.pumpAndSettle();
        expect(find.text('Upload Electricity Bill'), findsOneWidget);
        expect(find.text('Manual Entry'), findsOneWidget);
        expect(find.text('Meter Reading'), findsNothing);
        expect(find.byType(TextFormField), findsNothing);
        expect(reads, 0);

        await tapOption(tester, 'Manual Entry');
        expect(find.text('Upload Electricity Bill'), findsNothing);
        expect(find.text('Meter Reading'), findsOneWidget);
        expect(find.text('Single Month'), findsOneWidget);
        expect(find.text('Historical Batch'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(reads, 0);

        await tapOption(tester, 'Meter Reading');
        expect(reads, 1);
        expect(field('Current meter reading'), findsOneWidget);
        expect(find.text('Single Month'), findsNothing);
        await tapOption(tester, 'Manual Entry');
        expect(find.text('Single Month'), findsOneWidget);
        expect(field('Current meter reading'), findsNothing);

        await tapOption(tester, 'Recording Options');
        await tapOption(tester, 'Upload Electricity Bill');
        expect(find.text('Choose Bill Image'), findsOneWidget);
        expect(find.text('Historical Batch'), findsNothing);
        expect(tester.takeException(), isNull);
        await tapOption(tester, 'Recording Options');
        await tapOption(tester, 'Test home');
        expect(await result, isNull);
        ThemeController.resetToLight();
        ApiService.logout();
      }, () => client);
    },
  );

  testWidgets(
    'previews a bill, leaves missing fields blank and saves only corrected values after confirmation',
    (tester) async {
      final png = base64Decode(_testPng);
      final now = DateTime.now();
      final month = iso(DateTime(now.year, now.month));
      final previous = iso(DateTime(now.year, now.month - 1));
      var scans = 0;
      var saves = 0;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/households/7/bill-ocr':
            scans++;
            expect(request.method, 'POST');
            expect(request.headers['authorization'], startsWith('Bearer '));
            expect(request.headers['content-type'], 'image/png');
            expect(request.bodyBytes, png);
            return jsonResponse({
              'billing_month': null,
              'consumption_kwh': 380.25,
              'total_bill_amount': 2145.75,
            }, 200);
          case '/api/monthly-consumption':
            final billingMonth = saves == 0 ? month : previous;
            expect(jsonDecode(request.body), {
              'household_id': 7,
              'billing_month': billingMonth,
              'consumption_kwh': 180.25,
            });
            if (saves++ == 0) {
              return jsonResponse({
                'error': {
                  'code': 'DUPLICATE_MONTHLY_CONSUMPTION',
                  'message': 'This month already has a saved record.',
                },
              }, 409);
            }
            return jsonResponse({
              'billing_month': billingMonth.substring(0, 7),
              'consumption_kwh': 180.25,
            }, 201);
          default:
            fail('Unexpected request ${request.url}');
        }
      });

      await http.runWithClient(() async {
        final result = await openForm(
          tester,
          pickBillImage: () async =>
              XFile.fromData(png, path: 'synthetic.png', name: 'synthetic.png'),
        );
        await tapOption(tester, 'Upload Electricity Bill');
        await tapOption(tester, 'Choose Bill Image');
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.semanticLabel == 'Selected electricity bill preview',
          ),
          findsOneWidget,
        );
        expect(find.text('Confirm and Save'), findsNothing);
        await tapOption(tester, 'Scan Bill');
        expect(scans, 1);
        expect(saves, 0);
        expect(
          tester.widget<TextField>(field('Billing Month')).controller!.text,
          isEmpty,
        );
        expect(
          tester
              .widget<TextField>(field('Consumption in kWh'))
              .controller!
              .text,
          '380.25',
        );
        await tapOption(tester, 'Confirm and Save');
        expect(find.text('Enter a billing month as YYYY-MM'), findsOneWidget);
        expect(saves, 0);

        await tester.enterText(field('Billing Month'), month.substring(0, 7));
        await tester.enterText(field('Consumption in kWh'), '180.25');
        await tester.enterText(field('Total Bill Amount (₱)'), '2100.00');
        await tapOption(tester, 'Confirm and Save', settle: false);
        expect(saves, 1);
        expect(
          find.text('This month already has a saved record.'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(field('Consumption in kWh'))
              .controller!
              .text,
          '180.25',
        );

        await tester.enterText(
          field('Billing Month'),
          previous.substring(0, 7),
        );
        await tapOption(tester, 'Confirm and Save', settle: false);
        expect(saves, 2);
        await confirmSuccess(tester, result);
      }, () => client);
    },
  );

  testWidgets(
    'rejects corrupted file contents and offers editable fields when OCR is unavailable',
    (tester) async {
      var picks = 0;
      var scans = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        expect(request.url.path, '/api/households/7/bill-ocr');
        scans++;
        return jsonResponse({
          'error': {'code': 'OCR_UNAVAILABLE', 'message': 'OCR unavailable'},
        }, 503);
      });
      await http.runWithClient(() async {
        await openForm(
          tester,
          pickBillImage: () async => XFile.fromData(
            base64Decode(picks++ == 0 ? 'bm90IGFuIGltYWdl' : _testPng),
            path: 'synthetic.png',
            name: 'synthetic.png',
          ),
        );
        await tapOption(tester, 'Upload Electricity Bill');
        await tapOption(tester, 'Choose Bill Image');
        expect(
          find.text('Choose a readable JPG, JPEG, or PNG image.'),
          findsOneWidget,
        );
        expect(find.text('Scan Bill'), findsNothing);
        expect(scans, 0);
        await tapOption(tester, 'Choose Bill Image');
        await tapOption(tester, 'Scan Bill');
        expect(scans, 1);
        expect(
          find.textContaining('Bill scanning is unavailable'),
          findsOneWidget,
        );
        await tapOption(tester, 'Enter Bill Details');
        expect(field('Billing Month'), findsOneWidget);
        expect(find.text('Confirm and Save'), findsOneWidget);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets(
    'validates batch months and saves six consecutive billed records',
    (tester) async {
      final now = DateTime.now();
      String month(int offset) => iso(DateTime(now.year, now.month + offset));
      String monthText(int offset) => month(offset).substring(0, 7);
      var batches = 0;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/consumption/latest-meter':
            return jsonResponse({'has_previous_record': false}, 200);
          case '/api/monthly-consumption/history':
            expect(request.url.queryParameters['household_id'], '7');
            return jsonResponse({
              'records': [
                {'billing_month': monthText(-6), 'consumption_kwh': 88},
              ],
            }, 200);
          case '/api/monthly-consumption/batch':
            batches++;
            expect(jsonDecode(request.body), {
              'household_id': 7,
              'records': [
                for (var index = 0; index < 6; index++)
                  {
                    'billing_month': month(-index),
                    'consumption_kwh': 101.5 + index,
                  },
              ],
            });
            return jsonResponse({'total_records': 6}, 201);
          default:
            fail('Unexpected request ${request.url}');
        }
      });

      await http.runWithClient(() async {
        final result = await openForm(tester);
        await selectManual(tester, 'Historical Batch');
        for (var row = 1; row <= 6; row++) {
          final kwh = field('Billed kWh $row');
          await tester.ensureVisible(kwh);
          await tester.enterText(kwh, '${100.5 + row}');
        }
        final last = field('Billing Month 6');
        await tester.enterText(last, monthText(0));
        await submit(tester);
        expect(find.text('This month appears twice'), findsNWidgets(2));
        await tester.enterText(last, monthText(1));
        await submit(tester);
        expect(find.text('Choose this month or earlier'), findsOneWidget);
        await tester.enterText(last, monthText(-6));
        await submit(tester);
        expect(find.text('This month is already saved'), findsOneWidget);
        await tester.enterText(last, monthText(-5));
        final third = field('Billing Month 3');
        await tester.ensureVisible(third);
        await tester.enterText(third, monthText(-8));
        await submit(tester);
        expect(
          find.textContaining('six saved and entered billing months'),
          findsOneWidget,
        );
        expect(batches, 0);
        await tester.ensureVisible(third);
        await tester.enterText(third, monthText(-2));
        await submit(tester);
        expect(batches, 1);
        expect(
          find.text('6 billing months recorded successfully.'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(await result, isTrue);
        ApiService.logout();
      }, () => client);
    },
  );

  testWidgets('uses actual meter baseline and sends both dates', (
    tester,
  ) async {
    final now = DateTime.now();
    final previousDate = DateTime(now.year, now.month, now.day - 1);
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/auth/login':
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        case '/api/consumption/latest-meter':
          return jsonResponse({
            'has_previous_record': true,
            'last_meter_reading': 12.25,
            'last_consumption_date': iso(previousDate),
          }, 200);
        case '/api/consumption':
          expect(jsonDecode(request.body), {
            'household_id': 7,
            'consumption_date': iso(now),
            'previous_reading_date': iso(previousDate),
            'meter_previous': 12.25,
            'meter_current': 15,
          });
          return jsonResponse({'kwh': 2.75}, 201);
        default:
          fail('Unexpected request ${request.url}');
      }
    });

    await http.runWithClient(() async {
      final result = await openForm(tester);
      await selectManual(tester, 'Meter Reading');
      final previous = tester.widget<TextField>(
        field('Previous meter reading'),
      );
      expect(previous.readOnly, isTrue);
      expect(previous.controller?.text, '12.25');
      final baseline = tester.widget<TextField>(field('Previous reading date'));
      expect(baseline.controller?.text, isNotEmpty);
      expect(baseline.onTap, isNull);
      await tester.enterText(field('Current meter reading'), '15');
      await submit(tester);
      await confirmSuccess(tester, result);
    }, () => client);
  });

  testWidgets('prefilling today’s reading does not show premature errors', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/login') {
        return jsonResponse({'token': testToken(role), 'role': role}, 200);
      }
      expect(request.url.path, '/api/consumption/latest-meter');
      return jsonResponse({
        'has_previous_record': true,
        'last_meter_reading': 15,
        'last_consumption_date': iso(DateTime.now()),
      }, 200);
    });

    await http.runWithClient(() async {
      await openForm(tester);
      await selectManual(tester, 'Meter Reading');
      expect(find.textContaining('Choose a date after'), findsNothing);
      expect(find.text('Enter the current meter reading'), findsNothing);
      await tester.enterText(field('Current meter reading'), '16');
      await submit(tester);
      expect(find.textContaining('Choose a date after'), findsOneWidget);
      expect(find.text('Must be before the consumption date'), findsNothing);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets(
    'first meter reading requires a manually selected baseline date',
    (tester) async {
      final now = DateTime.now();
      final previousDate = DateTime(now.year, now.month, now.day - 1);
      var attempts = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        if (request.url.path == '/api/consumption/latest-meter') {
          return jsonResponse({'has_previous_record': false}, 200);
        }
        attempts++;
        expect(request.url.path, '/api/consumption');
        expect(
          jsonDecode(request.body)['previous_reading_date'],
          iso(previousDate),
        );
        return jsonResponse({'kwh': 1.25}, 201);
      });

      await http.runWithClient(() async {
        final result = await openForm(tester);
        await selectManual(tester, 'Meter Reading');
        await tester.enterText(field('Previous meter reading'), '9');
        await tester.enterText(field('Current meter reading'), '10.25');
        await submit(tester);
        expect(find.text('Choose the previous reading date'), findsOneWidget);
        expect(attempts, 0);
        await tester.tap(field('Previous reading date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        await submit(tester);
        expect(attempts, 1);
        await confirmSuccess(tester, result);
      }, () => client);
    },
  );

  testWidgets(
    'Single Month works without meter history and shows backend errors',
    (tester) async {
      final now = DateTime.now();
      final month = DateTime(now.year, now.month);
      var attempts = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        if (request.url.path == '/api/consumption/latest-meter') {
          return jsonResponse({
            'error': {'message': 'History unavailable'},
          }, 503);
        }
        expect(request.url.path, '/api/monthly-consumption');
        expect(jsonDecode(request.body), {
          'household_id': 7,
          'billing_month': iso(month),
          'consumption_kwh': 42.5,
        });
        if (attempts++ == 0) {
          return jsonResponse({
            'error': {
              'code': 'DUPLICATE_MONTHLY_CONSUMPTION',
              'message': 'A record already exists for this billing month.',
            },
          }, 409);
        }
        return jsonResponse({
          'billing_month': iso(month).substring(0, 7),
          'consumption_kwh': 42.5,
        }, 201);
      });

      await http.runWithClient(() async {
        final result = await openForm(tester);
        await selectManual(tester, 'Meter Reading');
        expect(find.text('Retry meter history'), findsOneWidget);
        await tapOption(tester, 'Manual Entry');
        await tapOption(tester, 'Single Month');
        expect(field('Previous meter reading'), findsNothing);
        await tester.enterText(field('Consumption in kWh'), '42.5');
        await submit(tester);
        expect(
          find.text('A record already exists for this billing month.'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(field('Consumption in kWh'))
              .controller
              ?.text,
          '42.5',
        );
        await submit(tester);
        await confirmSuccess(tester, result);
      }, () => client);
    },
  );
}
