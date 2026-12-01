import 'dart:async';
import 'dart:convert';

import 'package:e_forecast/screens/admin_dashboard_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/theme/landing_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service_test.dart' show jsonResponse, testToken;

const adminRole = 'ADMIN';

http.Response adminLogin([String role = adminRole]) =>
    jsonResponse({'token': testToken(role), 'role': role}, 200);

http.Response emptyCollection(String path) {
  final name = path.split('/').last;
  return jsonResponse({name == 'consumption' ? 'records' : name: []}, 200);
}

Future<void> openDashboard(WidgetTester tester, {bool trackTheme = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1440, 1250);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});
  await ApiService.login(usernameOrEmail: 'example', password: 'test input');
  await tester.pumpWidget(
    trackTheme
        ? ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeController.mode,
            builder: (context, mode, child) => MaterialApp(
              themeMode: mode,
              darkTheme: ThemeData.dark(),
              home: child,
            ),
            child: const AdminDashboardScreen(),
          )
        : const MaterialApp(home: AdminDashboardScreen()),
  );
}

Finder field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(ApiService.logout);

  testWidgets('admin assigns a billing day and reloads household details', (
    tester,
  ) async {
    int? day;
    var reads = 0;
    var writes = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/login') return adminLogin();
      expect(request.headers['authorization'], startsWith('Bearer '));
      if (path == '/api/admin/households') {
        reads++;
        return jsonResponse({
          'households': [
            {
              'household_id': 12,
              'household_name': 'Test home',
              'meter_number': 'TEST-METER',
              'number_of_appliances': 8,
              'electricity_provider': 'ANECO',
              'billing_cycle_day': day,
            },
          ],
        }, 200);
      }
      if (path == '/api/admin/households/12/billing-cycle') {
        writes++;
        expect(request.method, 'PUT');
        expect(jsonDecode(request.body), {'billing_cycle_day': 26});
        day = 26;
        return jsonResponse({
          'household_id': 12,
          'billing_cycle_day': day,
        }, 200);
      }
      return emptyCollection(path);
    });

    await http.runWithClient(() async {
      await openDashboard(tester);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Household Monitoring'));
      expect(find.text('TEST-METER'), findsOneWidget);
      expect(find.text('ANECO'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);
      await tap(tester, find.text('Assign Billing Cycle'));
      await tester.enterText(field('Billing Cycle Day'), '32');
      await tap(tester, find.text('Save Billing Cycle'));
      expect(find.text('Enter a whole number from 1 to 31'), findsOneWidget);
      expect(writes, 0);
      await tester.enterText(field('Billing Cycle Day'), '26');
      await tap(tester, find.text('Save Billing Cycle'));
      expect(writes, 1);
      expect(reads, 2);
      expect(find.text('26'), findsOneWidget);
      expect(find.text('Edit Billing Cycle'), findsOneWidget);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets(
    'renders admin records, counts, and rate history from authenticated APIs',
    (tester) async {
      final requests = <String>[];
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/auth/login') return adminLogin();
        expect(request.method, 'GET');
        expect(request.headers['authorization'], startsWith('Bearer '));
        requests.add(path);
        return switch (path) {
          '/api/admin/users' => jsonResponse({
            'users': [
              {
                'user_id': 7,
                'username': 'test-user',
                'email': 'example@gmail.com',
                'role': 'HOUSEHOLD_USER',
                'created_at': '2026-11-01T00:00:00',
              },
            ],
          }, 200),
          '/api/admin/households' => jsonResponse({
            'households': [
              {
                'household_id': 12,
                'household_name': 'Test home',
                'address': 'Test street',
                'owner': 'test-user',
                'email': 'example@gmail.com',
                'consumption_records': 1,
                'total_kwh': 2.5,
              },
            ],
          }, 200),
          '/api/admin/consumption' => jsonResponse({
            'records': [
              {
                'consumption_id': 4,
                'household': 'Test home',
                'date': '2026-11-15',
                'meter_previous': null,
                'meter_current': 20,
                'kwh': 2.5,
              },
            ],
          }, 200),
          '/api/admin/forecasts' => jsonResponse({
            'forecasts': [
              {
                'forecast_id': 8,
                'household': 'Test home',
                'forecast_type': 'daily',
                'forecast_date': '2026-11-16',
                'predicted_kwh': 3,
                'estimated_bill': 25,
                'created_at': '2026-11-15T10:00:00',
              },
              {
                'forecast_id': 9,
                'household': 'Test home',
                'forecast_type': 'monthly',
                'forecast_date': '2026-12-01',
                'predicted_kwh': 124,
                'estimated_bill': 825,
                'created_at': '2026-11-15T10:00:00',
              },
            ],
          }, 200),
          '/api/admin/rates' => jsonResponse({
            'rates': [
              {
                'rate_id': 4,
                'provider': 'ANECO',
                'rate_per_kwh': 6.25,
                'effective_date': '2026-11-01',
                'source_url': 'https://example.org/rates',
                'remarks': 'Test notice',
                'created_at': null,
              },
              {
                'rate_id': 3,
                'provider': null,
                'rate_per_kwh': 5,
                'effective_date': '2026-10-01',
              },
            ],
          }, 200),
          '/api/electricity-rates/residential' => jsonResponse({'rates': []}, 200),
          _ => fail('Unexpected request $path'),
        };
      });

      await http.runWithClient(() async {
        await openDashboard(tester, trackTheme: true);
        await tester.pumpAndSettle();
        expect(find.text('Overview'), findsNWidgets(2));
        expect(find.text('1'), findsNWidgets(3));
        expect(find.text('2'), findsOneWidget);
        await tap(tester, find.text('User Management'));
        expect(find.text('test-user'), findsOneWidget);
        await tap(tester, find.text('Household Monitoring'));
        expect(find.text('Test street'), findsOneWidget);
        await tap(tester, find.text('Consumption Records'));
        expect(find.text('Previous Meter'), findsOneWidget);
        await tap(tester, find.text('Forecast Records'));
        expect(find.text('Legacy daily'), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        await tap(tester, find.text('Electricity Rates'));
        expect(find.text('Rate history'), findsOneWidget);
        expect(find.text('https://example.org/rates'), findsOneWidget);
        expect(find.text('Legacy / Unassigned'), findsOneWidget);
        expect(requests.toSet().length, 6);
        expect(requests.length, 6);
        await tap(tester, find.byTooltip('Switch to dark mode'));
        expect(
          Theme.of(tester.element(find.text('Rate history'))).brightness,
          Brightness.dark,
        );
        tester.view.physicalSize = const Size(390, 850);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        ThemeController.resetToLight();
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets(
    'saves a provider rate with its billing period and evidence and refreshes history',
    (tester) async {
      Map<String, dynamic>? savedRate;
      var rateReads = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/auth/login') return adminLogin();
        if (path != '/api/admin/rates') return emptyCollection(path);
        if (request.method == 'GET') {
          rateReads++;
          return jsonResponse({
            'rates': [?savedRate],
          }, 200);
        }
        expect(request.method, 'PUT');
        expect(request.headers['authorization'], startsWith('Bearer '));
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        final today = DateTime.now();
        final selectedDate = DateTime(
          today.year,
          today.month,
          today.day,
        ).toIso8601String().split('T').first;
        expect(payload, {
          'provider': 'ANECO',
          'rate_per_kwh': 8.125,
          'effective_date': selectedDate,
          'billing_period_end': selectedDate,
          'source_url': 'https://example.org/notice',
          'remarks': 'Test notice',
        });
        savedRate = {...payload, 'rate_id': 4};
        return jsonResponse(savedRate!, 200);
      });

      await http.runWithClient(() async {
        await openDashboard(tester);
        await tester.pumpAndSettle();
        await tap(tester, find.text('Electricity Rates'));
        expect(find.text('No rate records found.'), findsOneWidget);
        await tap(tester, find.text('Add provider rate'));
        await tap(tester, find.text('Save rate'));
        expect(find.text('Choose a provider.'), findsOneWidget);
        expect(find.text('Choose the billing period start.'), findsOneWidget);
        expect(savedRate, isNull);
        await tap(tester, find.byType(DropdownButtonFormField<String>));
        await tap(tester, find.text('ANECO').last);
        await tester.enterText(field('Rate per kWh (₱)'), '8.125');
        await tap(tester, field('Billing Period Start'));
        await tap(tester, find.text('OK'));
        await tap(tester, field('Billing Period End'));
        await tap(tester, find.text('OK'));
        await tap(tester, find.text('Save rate'));
        expect(
          find.text('Enter the official publication URL.'),
          findsOneWidget,
        );
        await tester.enterText(
          field('Official Source URL'),
          'https://example.org/notice',
        );
        await tester.enterText(field('Remarks (optional)'), 'Test notice');
        await tap(tester, find.text('Save rate'));
        expect(rateReads, 2);
        expect(find.text('8.1250'), findsOneWidget);
        expect(find.text('https://example.org/notice'), findsOneWidget);
        expect(find.text('Electricity rate saved.'), findsOneWidget);
        expect(find.text('Save rate'), findsNothing);
        expect(find.text('Add provider rate'), findsOneWidget);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );

  testWidgets('shows loading and retries only the failed resource', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    var users = 0;
    var households = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/auth/login') return adminLogin();
      if (path == '/api/admin/households') households++;
      if (path == '/api/admin/users' && users++ == 0) return pending.future;
      return emptyCollection(path);
    });

    await http.runWithClient(() async {
      await openDashboard(tester);
      expect(find.text('Loading…'), findsWidgets);
      pending.complete(
        jsonResponse({
          'error': {'message': 'Unavailable'},
        }, 503),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('User Management'));
      expect(
        find.text('The server had a problem. Please try again later.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Retry'));
      expect(find.text('No users found.'), findsOneWidget);
      expect(users, 2);
      expect(households, 1);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  for (final role in ['HOUSEHOLD_USER', adminRole]) {
    testWidgets('blocks admin views when access is denied for $role', (
      tester,
    ) async {
      var requests = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') return adminLogin(role);
        requests++;
        return jsonResponse({
          'error': {
            'code': 'FORBIDDEN',
            'message': 'You do not have permission for this action',
          },
        }, 403);
      });

      await http.runWithClient(() async {
        await openDashboard(tester);
        await tester.pumpAndSettle();
        expect(
          find.text('Sign in with an administrator account to continue.'),
          findsOneWidget,
        );
        expect(find.text('Overview'), findsNothing);
        expect(find.text('Electricity Rates'), findsNothing);
        expect(requests, role == adminRole ? 6 : 0);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    });
  }
}
