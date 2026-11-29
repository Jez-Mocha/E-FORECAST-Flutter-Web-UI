import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/theme/provider_rate_theme.dart';
import 'package:e_forecast/widgets/dashboard_sidebar.dart';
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
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: SizedBox(width: 240, child: RateCarousel(frontIndex: 0)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('11.11 / kWh'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('Older published rate'), findsOneWidget);
      expect(find.text('Billing period'), findsOneWidget);
      expect(find.text('Verification date'), findsOneWidget);
      final dates = MaterialLocalizations.of(
        tester.element(find.byType(RateCarousel)),
      );
      expect(
        find.text(dates.formatShortDate(DateTime(2026, 11, 29))),
        findsOneWidget,
      );
      expect(find.byTooltip('DOE residential workbook'), findsOneWidget);
      expect(find.text('Rate unavailable'), findsNWidgets(2));
      final card = tester.getRect(find.byKey(const ValueKey('ANECO')));
      final link = tester.getRect(find.widgetWithText(TextButton, 'Source'));
      expect(link.width, greaterThan(card.width * 0.8));
      expect(
        card.contains(link.topLeft),
        isTrue,
        reason: 'card $card, link $link',
      );
      expect(
        card.contains(link.bottomRight),
        isTrue,
        reason: 'card $card, link $link',
      );
      expect(
        tester.getRect(find.byTooltip('Bring right card forward')).top,
        greaterThan(card.bottom),
      );
      expect(tester.takeException(), isNull);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('keeps the stack moving through arrows, swipe, cards and dots', (
    tester,
  ) async {
    final client = MockClient((_) async => jsonResponse({'rates': []}, 200));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: SizedBox(width: 240, child: RateCarousel())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Rect card(String provider) =>
          tester.getRect(find.byKey(ValueKey(provider)));

      void expectFront(String provider, String code) {
        expect(card(provider).width, closeTo(240 * 0.86, 0.01));
        final dot = find.descendant(
          of: find.byTooltip('Show $provider rate'),
          matching: find.byType(AnimatedContainer),
        );
        final decoration =
            tester.widget<AnimatedContainer>(dot).decoration! as BoxDecoration;
        expect(
          decoration.color,
          ProviderRateTheme.forProvider(code).indicator(Brightness.light),
        );
      }

      expectFront('Davao Light', 'DLPC');
      await tester.tap(find.byTooltip('Bring left card forward'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(card('ANECO').width, inExclusiveRange(240 * 0.70, 240 * 0.86));
      await tester.pumpAndSettle();
      expectFront('ANECO', 'ANECO');

      await tester.dragFrom(card('ANECO').center, const Offset(-80, 0));
      await tester.pumpAndSettle();
      expectFront('Davao Light', 'DLPC');

      await tester.tapAt(card('ANECO').topLeft + const Offset(24, 16));
      await tester.pumpAndSettle();
      expectFront('ANECO', 'ANECO');

      await tester.tap(find.byTooltip('Show DORECO rate'));
      await tester.pumpAndSettle();
      expectFront('DORECO', 'DORECO');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('uses tall sidebar space and scrolls in a short sidebar', (
    tester,
  ) async {
    final client = MockClient((_) async => jsonResponse({'rates': []}, 200));

    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(1000, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [DashboardSidebar(onAddHousehold: () {})],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final front = find.byKey(const ValueKey('Davao Light'));
      final side = find.byKey(const ValueKey('ANECO'));
      final notice = find.text(
        'Actual rates vary by location and billing details.',
      );
      final tallCard = tester.getRect(front);
      expect(tallCard.height, inInclusiveRange(196 * 1.35, 196 * 1.45));
      final sideCard = tester.getRect(side);
      expect(sideCard.height / tallCard.height, closeTo(150 / 196, 0.01));
      expect(sideCard.top, lessThan(tallCard.top));
      expect(sideCard.left, lessThan(tallCard.left));
      expect(tester.getRect(notice).bottom, closeTo(820 - 36, 1));

      tester.view.physicalSize = const Size(1000, 440);
      await tester.pumpAndSettle();
      expect(tester.getSize(front).height, lessThan(tallCard.height));
      await tester.scrollUntilVisible(notice, 120);
      await tester.pumpAndSettle();
      final sidebarScroll = tester.state<ScrollableState>(
        find.byType(Scrollable),
      );
      expect(sidebarScroll.position.pixels, greaterThan(0));
      expect(tester.getRect(notice).bottom, lessThanOrEqualTo(440 - 16));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });
}
