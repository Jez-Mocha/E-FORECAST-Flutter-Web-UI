import 'dart:convert';

import 'package:e_forecast/models/household.dart';
import 'package:e_forecast/screens/add_household_screen.dart';
import 'package:e_forecast/screens/household_dashboard_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_service_test.dart' show jsonResponse, testToken;

void main() {
  tearDown(ApiService.logout);

  testWidgets('saves without a billing day and shows the server rate', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1100);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    const role = 'HOUSEHOLD_USER';
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/auth/login':
          return jsonResponse({'token': testToken(role), 'role': role}, 200);
        case '/api/households':
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          expect(payload, {
            'household_name': 'Test home',
            'meter_number': 'TEST-METER',
            'address': 'Example street, Example city',
            'number_of_appliances': 4,
            'electricity_provider': 'ANECO',
          });
          return jsonResponse({
            ...payload,
            'household_id': 7,
            'rate_per_kwh': null,
            'billing_cycle_day': null,
          }, 201);
        case '/api/electricity-rates/current':
          expect(request.url.queryParameters['household_id'], '7');
          return jsonResponse({
            'rate_id': 9,
            'provider': 'ANECO',
            'rate_per_kwh': 8.125,
            'effective_date': '2026-11-01',
          }, 200);
        default:
          fail('Unexpected request ${request.url}');
      }
    });

    await http.runWithClient(() async {
      await ApiService.login(
        usernameOrEmail: 'example',
        password: 'test input',
      );
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigator, home: const Scaffold()),
      );
      final saved = navigator.currentState!.push<Household>(
        MaterialPageRoute(builder: (_) => const AddHouseholdScreen()),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(5));
      expect(find.text('Managed by the administrator'), findsWidgets);
      for (final entry in [
        'Test home',
        'TEST-METER',
        'Example street',
        'Example city',
        '4',
      ].indexed) {
        await tester.enterText(fields.at(entry.$1), entry.$2);
      }
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ANECO').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Household'));
      await tester.pumpAndSettle();
      final household = (await saved)!;
      expect(household.ratePerKwh, isNull);
      expect(household.numberOfAppliances, 4);
      expect(household.billingCycleDay, isNull);

      await tester.pumpWidget(
        MaterialApp(home: HouseholdDashboardScreen(household: household)),
      );
      await tester.pumpAndSettle();
      for (final title in [
        'Record Consumption',
        'Historical Consumption',
        'Usage History',
        'Usage Monitoring',
        'Forecast & Bill',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      final historicalCard = find
          .ancestor(
            of: find.text('Historical Consumption'),
            matching: find.byType(AnimatedContainer),
          )
          .first;
      final gradient =
          (tester.widget<AnimatedContainer>(historicalCard).decoration
                      as BoxDecoration)
                  .gradient!
              as LinearGradient;
      expect(gradient.colors, const [
        Color(0xFF3730A3),
        Color(0xFF4F35C5),
        Color(0xFF7C3AED),
      ]);
      final history = find.text('Add historical usage');
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pumpAndSettle();
      expect(find.text('Upload Electricity Bill'), findsOneWidget);
      expect(find.text('Manual Input'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.textContaining('₱8.125', findRichText: true), findsOneWidget);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets(
    'preserves an unknown appliance count and keeps the billing day read-only',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 950);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final household = Household.fromJson({
        'household_id': 7,
        'household_name': 'Legacy home',
        'address': 'Example street',
        'rate_per_kwh': 1.25,
        'meter_number': 'LEGACY-7',
        'occupants': 5,
      });
      Household? updated;
      var day = 15;
      var edits = 0;
      final client = MockClient((request) async {
        switch (request.url.path) {
          case '/api/auth/login':
            const role = 'HOUSEHOLD_USER';
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/households/7/details':
            expect(request.method, 'PUT');
            final payload = jsonDecode(request.body) as Map<String, dynamic>;
            if (edits++ == 0) {
              expect(payload['meter_number'], 'CHANGED-METER');
              return jsonResponse({
                'error': {
                  'code': 'METER_HAS_READING_HISTORY',
                  'message': 'The meter number cannot change after readings have been recorded.',
                },
              }, 409);
            }
            expect(payload, {
              'electricity_provider': 'ANECO',
              'meter_number': 'LEGACY-7',
            });
            return jsonResponse({
              'household_id': 7,
              'household_name': 'Legacy home',
              'address': 'Example street',
              'billing_cycle_day': day,
              ...payload,
            }, 200);
          case '/api/households':
            return jsonResponse({
              'households': [
                {
                  'household_id': 7,
                  'household_name': 'Legacy home',
                  'meter_number': 'LEGACY-7',
                  'electricity_provider': 'ANECO',
                  'billing_cycle_day': day,
                  'occupants': 5,
                },
              ],
            }, 200);
          case '/api/electricity-rates/current':
            return jsonResponse({
              'rate_id': 9,
              'provider': 'ANECO',
              'rate_per_kwh': 8.125,
              'effective_date': '2026-11-01',
            }, 200);
          default:
            fail('Unexpected request ${request.url}');
        }
      });
      await http.runWithClient(() async {
        await ApiService.login(
          usernameOrEmail: 'example',
          password: 'test input',
        );
        await tester.pumpWidget(
          MaterialApp(
            home: HouseholdDashboardScreen(
              household: household,
              onDetailsUpdated: (household) => updated = household,
            ),
          ),
        );
        expect(find.text('Rate unavailable'), findsOneWidget);
        expect(find.textContaining('₱1.25', findRichText: true), findsNothing);
        expect(find.text('Not set'), findsWidgets);
        await tester.tap(find.text('Edit Household Details'));
        await tester.pumpAndSettle();
        expect(find.text('Managed by the administrator'), findsOneWidget);
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(find.text('Unknown'), findsOneWidget);
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ANECO').last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'CHANGED-METER',
        );
        await tester.tap(find.text('Save Household Details'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'The meter number cannot change after readings have been recorded.',
          ),
          findsOneWidget,
        );
        expect(find.text('LEGACY-7'), findsOneWidget);
        await tester.tap(find.text('Save Household Details'));
        await tester.pumpAndSettle();
        expect(updated?.id, 7);
        expect(updated?.billingCycleDay, 15);
        expect(updated?.numberOfAppliances, isNull);
        day = 21;
        await tester.tap(find.text('Refresh Details'));
        await tester.pumpAndSettle();
        expect(updated?.billingCycleDay, 21);
        expect(
          find.textContaining('₱8.125', findRichText: true),
          findsOneWidget,
        );

        await tester.tap(find.text('Edit Household Details'));
        await tester.pumpAndSettle();
        expect(find.text('21'), findsOneWidget);
        expect(find.text('ANECO'), findsWidgets);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );
}
