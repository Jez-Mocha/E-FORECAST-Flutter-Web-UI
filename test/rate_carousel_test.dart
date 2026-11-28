import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/widgets/rate_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_service_test.dart' show jsonResponse, testToken;

void main() {
  testWidgets('shows a published period and leaves missing rates unavailable', (
    tester,
  ) async {
    const role = 'HOUSEHOLD_USER';
    final token = testToken(role);
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/login') {
        return jsonResponse({'role': role, 'token': token}, 200);
      }
      expect(request.url.path, '/api/electricity-rates/residential');
      expect(request.headers['authorization'], 'Bearer $token');
      return jsonResponse({
        'rates': [
          {
            'rate_id': 1,
            'provider': 'ANECO',
            'rate_per_kwh': 11.11,
            'effective_date': '2026-10-01',
            'billing_period_end': '2026-10-31',
            'source_type': 'doe_residential',
            'source_url': 'https://example.org/residential',
            'verified_at': '2026-11-28T18:00:00Z',
            'status': 'older_published',
          },
          {'provider': 'DORECO', 'rate_per_kwh': null, 'status': 'unavailable'},
        ],
      }, 200);
    });

    await http.runWithClient(() async {
      await ApiService.login(usernameOrEmail: 'user', password: 'password');
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(width: 400, child: RateCarousel(frontIndex: 0)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('11.11 / kWh'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('Older published rate'), findsOneWidget);
      expect(find.textContaining('Verified '), findsOneWidget);
      expect(find.text('DOE residential workbook'), findsOneWidget);
      expect(find.text('Rate unavailable'), findsNWidgets(2));
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });
}
