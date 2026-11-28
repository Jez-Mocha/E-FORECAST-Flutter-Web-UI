import 'package:e_forecast/screens/usage_history_screen.dart';
import 'package:e_forecast/screens/usage_monitoring_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_service_test.dart' show jsonResponse, testToken;
import 'record_consumption_test.dart' show household;

void main() {
  testWidgets(
    'billed history and monitoring show actual monthly data separately',
    (tester) async {
      var monthlyReads = 0;
      final client = MockClient((request) async {
        const role = 'HOUSEHOLD_USER';
        switch (request.url.path) {
          case '/api/auth/login':
            return jsonResponse({'token': testToken(role), 'role': role}, 200);
          case '/api/consumption/history':
            return jsonResponse({'records': []}, 200);
          case '/api/usage/summary':
            return jsonResponse({
              'household_id': 7,
              'total_kwh': 0,
              'average_kwh': 0,
              'days_recorded': 0,
            }, 200);
          case '/api/monthly-consumption/history':
            expect(request.url.queryParameters['household_id'], '7');
            monthlyReads++;
            return jsonResponse({
              'records': [
                {'billing_month': '2026-05', 'consumption_kwh': 99},
                {
                  'billing_month': '2026-06',
                  'consumption_kwh': monthlyReads == 1 ? 103.5 : 104,
                },
              ],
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
          const MaterialApp(home: UsageHistoryScreen(household: household)),
        );
        await tester.pumpAndSettle();
        expect(find.text('No readings yet'), findsOneWidget);
        await tester.tap(find.text('Billed Monthly Usage'));
        await tester.pumpAndSettle();
        expect(find.text('June 2026'), findsOneWidget);
        expect(find.text('103.50 kWh'), findsOneWidget);
        expect(find.text('No readings yet'), findsNothing);
        await tester.tap(find.text('Refresh'));
        await tester.pumpAndSettle();
        expect(find.text('104.00 kWh'), findsOneWidget);

        await tester.pumpWidget(
          const MaterialApp(home: UsageMonitoringScreen(household: household)),
        );
        await tester.pumpAndSettle();
        expect(find.text('No readings in this period'), findsOneWidget);
        await tester.tap(find.text('Billed Monthly Usage'));
        await tester.pumpAndSettle();
        expect(find.text('Total Billed Usage'), findsOneWidget);
        expect(find.text('203.00 kWh'), findsOneWidget);
        expect(find.text('101.50 kWh'), findsOneWidget);
        expect(find.text('No readings in this period'), findsNothing);
        expect(monthlyReads, 3);
        ApiService.logout();
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    },
  );
}
