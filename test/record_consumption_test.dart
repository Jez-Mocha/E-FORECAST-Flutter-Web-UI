import 'dart:convert';

import 'package:e_forecast/models/household.dart';
import 'package:e_forecast/screens/historical_consumption_screen.dart';
import 'package:e_forecast/screens/record_consumption_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/theme/landing_colors.dart';
import 'package:e_forecast/widgets/bill_upload_form.dart';
import 'package:e_forecast/widgets/smart_text_form_field.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

Finder manualField(int row) => find
    .descendant(
      of: find.byWidgetPredicate((widget) {
        final key = widget.key;
        return widget is SmartTextFormField &&
            key is ValueKey<String> &&
            key.value.startsWith('manual-kwh-');
      }),
      matching: find.byType(TextFormField),
    )
    .at(row - 1);

Future<void> chooseManualPeriod(WidgetTester tester, DateTime ending) async {
  await tapOption(tester, 'Change period');
  final dropdowns = find.byType(DropdownButtonFormField<int>);
  await tester.tap(dropdowns.first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(ending.year.toString()).last);
  await tester.pumpAndSettle();
  final localizations = MaterialLocalizations.of(
    tester.element(dropdowns.last),
  );
  await tester.tap(dropdowns.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(localizations.formatMonthYear(ending)).last);
  await tester.pumpAndSettle();
  await tapOption(tester, 'Apply period');
}

Future<Future<bool?>> openForm(
  WidgetTester tester, {
  BillImagePicker? pickBillImage,
  bool historical = false,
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
      builder: (_) => historical
          ? HistoricalConsumptionScreen(
              household: household,
              pickBillImage: pickBillImage,
            )
          : const RecordConsumptionScreen(household: household),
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
    'shows only historical choices, then the selected interface in dark mode',
    (tester) async {
      var historyReads = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        expect(request.url.path, '/api/monthly-consumption/history');
        historyReads++;
        return jsonResponse({'records': []}, 200);
      });
      await http.runWithClient(() async {
        await openForm(tester, historical: true, size: const Size(390, 850));
        ThemeController.setMode(ThemeMode.dark);
        await tester.pumpAndSettle();
        expect(find.text('Upload Electricity Bill'), findsOneWidget);
        expect(find.text('Manual Input'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(historyReads, 0);
        await tapOption(tester, 'Manual Input');
        expect(manualField(6), findsOneWidget);
        expect(find.text('Consumption (kWh)'), findsOneWidget);
        expect(find.text('Choose Bill Image'), findsNothing);
        await tapOption(tester, 'Historical Options');
        await tapOption(tester, 'Upload Electricity Bill');
        expect(find.text('Choose Bill Image'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(historyReads, 2);
        expect(tester.takeException(), isNull);
        ThemeController.resetToLight();
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets(
    'reviews multiple scanned months and saves corrections in one batch',
    (tester) async {
      final png = base64Decode(_testPng);
      final now = DateTime.now();
      String month(int index) => iso(DateTime(now.year, now.month - 6 + index));
      var batches = 0;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/monthly-consumption/history':
            return jsonResponse({
              'records': [
                {
                  'billing_month': month(1).substring(0, 7),
                  'consumption_kwh': 90,
                },
              ],
            }, 200);
          case '/api/households/7/bill-ocr':
            expect(request.url.queryParameters, {'include_history': 'true'});
            expect(request.headers['content-type'], 'image/png');
            expect(request.headers['authorization'], startsWith('Bearer '));
            expect(request.bodyBytes, png);
            return jsonResponse({
              'billing_month': null,
              'consumption_kwh': null,
              'total_bill_amount': null,
              'historical_records': [
                {
                  'billing_month': month(-1).substring(0, 7),
                  'consumption_kwh': 75.25,
                },
                {
                  'billing_month': month(0).substring(0, 7),
                  'consumption_kwh': 381.25,
                },
                {
                  'billing_month': month(2).substring(0, 7),
                  'consumption_kwh': null,
                },
                {
                  'billing_month': month(5).substring(0, 7),
                  'consumption_kwh': 120.25,
                },
              ],
            }, 200);
          case '/api/monthly-consumption/batch':
            batches++;
            expect(jsonDecode(request.body), {
              'household_id': 7,
              'records': [
                for (final index in [-1, 0, 2, 3, 4, 5])
                  {
                    'billing_month': month(index),
                    'consumption_kwh': index == -1
                        ? 75.25
                        : index == 0
                        ? 181.25
                        : (index == 5 ? 120.25 : 100.5),
                  },
              ],
            });
            return jsonResponse({'total_records': 6}, 201);
          default:
            fail('Unexpected request ${request.url}');
        }
      });
      await http.runWithClient(() async {
        final result = await openForm(
          tester,
          historical: true,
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
        expect(find.text('Review Historical Consumption'), findsOneWidget);
        expect(
          tester.widget<TextFormField>(manualField(1)).initialValue,
          '381.25',
        );
        expect(tester.widget<TextFormField>(manualField(2)).initialValue, '');
        expect(
          tester.widget<TextFormField>(manualField(5)).initialValue,
          '120.25',
        );
        expect(find.text('Detected billing period'), findsOneWidget);
        expect(find.text('This month is already saved'), findsOneWidget);
        expect(
          find.byTooltip('Could not verify from the scan'),
          findsOneWidget,
        );
        expect(find.text('2 of 5 complete'), findsOneWidget);
        final progress = tester.widget<LinearProgressIndicator>(
          find.byWidgetPredicate(
            (widget) =>
                widget is LinearProgressIndicator &&
                widget.semanticsLabel == 'Completed monthly records',
          ),
        );
        expect(progress.value, 0.4);
        expect(progress.backgroundColor, LandingColors.border);
        expect(batches, 0);
        await tapOption(tester, 'Add earlier month');
        expect(
          tester.widget<TextFormField>(manualField(1)).initialValue,
          '75.25',
        );
        for (var row = 2; row <= 5; row++) {
          final input = manualField(row);
          await tester.ensureVisible(input);
          await tester.enterText(input, row == 2 ? '181.25' : '100.5');
        }
        await tapOption(tester, 'Review entries');
        expect(batches, 0);
        await tapOption(tester, 'Confirm and Save', settle: false);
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

  testWidgets(
    'rejects corrupted file contents and offers editable fields when OCR is unavailable',
    (tester) async {
      var picks = 0;
      var scans = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        }
        if (request.url.path == '/api/monthly-consumption/history') {
          return jsonResponse({'records': []}, 200);
        }
        expect(request.url.path, '/api/households/7/bill-ocr');
        scans++;
        if (scans == 1) {
          return http.Response(
            '{"error":{"code":"OCR_BUSY","message":"Busy"}}',
            503,
            headers: {'retry-after': '7'},
          );
        }
        return jsonResponse({
          'error': {'code': 'OCR_UNAVAILABLE', 'message': 'OCR unavailable'},
        }, 503);
      });
      await http.runWithClient(() async {
        await openForm(
          tester,
          historical: true,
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
        expect(find.textContaining('Wait 7 seconds to retry'), findsOneWidget);
        final scanButton = find.ancestor(
          of: find.text('Scan Bill'),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        );
        expect(tester.widget<FilledButton>(scanButton).onPressed, isNull);
        await tester.pump(const Duration(seconds: 3));
        expect(tester.widget<FilledButton>(scanButton).onPressed, isNull);
        await tester.pump(const Duration(seconds: 5));
        await tapOption(tester, 'Scan Bill');
        expect(scans, 2);
        expect(
          find.textContaining('Bill scanning is unavailable'),
          findsOneWidget,
        );
        await tapOption(tester, 'Enter Bill Details');
        expect(manualField(1), findsOneWidget);
        expect(find.text('0 of 6 complete'), findsOneWidget);
        expect(find.text('Review entries'), findsOneWidget);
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
                    'billing_month': month(index - 5),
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
        final result = await openForm(tester, historical: true);
        await tapOption(tester, 'Manual Input');
        final localizations = MaterialLocalizations.of(
          tester.element(manualField(1)),
        );
        final firstMonth = DateTime(now.year, now.month - 5);
        expect(
          find.text(localizations.formatMonthYear(firstMonth)),
          findsOneWidget,
        );
        expect(find.text('0 of 6 complete'), findsOneWidget);
        expect(find.text('6 of 120 months'), findsOneWidget);

        await tester.enterText(manualField(1), '101.5');
        await tester.pump();
        expect(find.text('1 of 6 complete'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final nextInput = find.descendant(
          of: manualField(2),
          matching: find.byType(EditableText),
        );
        expect(
          tester.widget<EditableText>(nextInput).focusNode.hasFocus,
          isTrue,
        );

        await tapOption(tester, 'Add earlier month');
        expect(find.text('7 of 120 months'), findsOneWidget);
        expect(find.text('This month is already saved'), findsOneWidget);
        await tapOption(tester, 'Remove earliest month');
        final preserved = find.descendant(
          of: manualField(1),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(preserved).controller!.text, '101.5');

        final olderEnd = DateTime(now.year, now.month - 8);
        await chooseManualPeriod(tester, olderEnd);
        expect(
          find.text(localizations.formatMonthYear(olderEnd)),
          findsOneWidget,
        );
        for (var row = 1; row <= 6; row++) {
          final input = manualField(row);
          await tester.ensureVisible(input);
          await tester.enterText(input, '100');
        }
        await tapOption(tester, 'Review entries');
        expect(
          find.textContaining('six saved and entered billing months'),
          findsOneWidget,
        );
        expect(batches, 0);

        await chooseManualPeriod(tester, DateTime(now.year, now.month));
        for (var row = 1; row <= 6; row++) {
          final input = manualField(row);
          await tester.ensureVisible(input);
          await tester.enterText(input, '${100.5 + row}');
        }
        await tester.pump();
        expect(find.text('6 of 6 complete'), findsOneWidget);
        await tapOption(tester, 'Review entries');
        expect(find.text('Review Monthly Records'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(batches, 0);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(manualField(6), findsOneWidget);
        await tapOption(tester, 'Review entries');
        await tapOption(tester, 'Confirm and Save', settle: false);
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

  testWidgets(
    'refreshes the month check when a concurrent save rejects the batch',
    (tester) async {
      final now = DateTime.now();
      final savedMonth = iso(DateTime(now.year, now.month)).substring(0, 7);
      var reads = 0;
      var writes = 0;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/monthly-consumption/history':
            return jsonResponse({
              'records': [
                if (reads++ > 0)
                  {'billing_month': savedMonth, 'consumption_kwh': 192},
              ],
            }, 200);
          case '/api/monthly-consumption/batch':
            writes++;
            return jsonResponse({
              'error': {
                'code': 'DUPLICATE_MONTHLY_CONSUMPTION',
                'message': 'This month was saved by another request.',
              },
            }, 409);
          default:
            fail('Unexpected request ${request.url}');
        }
      });
      await http.runWithClient(() async {
        await openForm(tester, historical: true);
        await tapOption(tester, 'Manual Input');
        for (var row = 1; row <= 6; row++) {
          final input = manualField(row);
          await tester.ensureVisible(input);
          await tester.enterText(input, '101');
        }
        await tapOption(tester, 'Review entries');
        await tapOption(tester, 'Confirm and Save');
        expect(
          find.text('This month was saved by another request.'),
          findsOneWidget,
        );
        expect(reads, 2);
        await tapOption(tester, 'Edit entries');
        final input = find.descendant(
          of: manualField(6),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(input).controller!.text, '101');
        await tapOption(tester, 'Review entries');
        expect(find.text('This month is already saved'), findsOneWidget);
        expect(writes, 1);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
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
      expect(find.text('Meter Reading'), findsOneWidget);
      expect(find.text('Upload Electricity Bill'), findsNothing);
      expect(find.text('Manual Input'), findsNothing);
      expect(find.text('Single Month'), findsNothing);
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
      expect(find.text('Meter Reading'), findsOneWidget);
      expect(find.text('Upload Electricity Bill'), findsNothing);
      expect(find.text('Manual Input'), findsNothing);
      expect(find.text('Single Month'), findsNothing);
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
        expect(find.text('Meter Reading'), findsOneWidget);
        expect(find.text('Upload Electricity Bill'), findsNothing);
        expect(find.text('Manual Input'), findsNothing);
        expect(find.text('Single Month'), findsNothing);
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
}
