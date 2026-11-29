import 'package:e_forecast/screens/dashboard_screen.dart';
import 'package:e_forecast/services/api_service.dart';
import 'package:e_forecast/theme/landing_colors.dart';
import 'package:e_forecast/widgets/household_card.dart';
import 'package:e_forecast/theme/app_icons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'api_service_test.dart' show jsonResponse, testToken;

void main() {
  testWidgets('names the household and deletes only after confirmation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 950);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    const role = 'HOUSEHOLD_USER';
    final token = testToken(role);
    var deleteRequests = 0;
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/auth/login':
          return jsonResponse({'token': token, 'role': role}, 200);
        case '/api/households':
          return jsonResponse({
            'households': [
              {
                'household_id': 1,
                'household_name': 'Harbor Home',
                'address': 'Harbor Street',
                'number_of_appliances': 4,
                'electricity_provider': 'ANECO',
              },
              {
                'household_id': 2,
                'household_name': 'Lake Apartment',
                'address': 'Lake Street',
                'number_of_appliances': 3,
                'electricity_provider': 'DORECO',
              },
            ],
          }, 200);
        case '/api/electricity-rates/residential':
          return jsonResponse({'rates': []}, 200);
        case '/api/households/1':
          expect(request.method, 'DELETE');
          expect(request.headers['authorization'], 'Bearer $token');
          deleteRequests++;
          return deleteRequests == 1
              ? jsonResponse({
                  'error': {'message': 'Unavailable'},
                }, 503)
              : jsonResponse({'household_id': 1}, 200);
      }
      throw StateError('Unexpected request: ${request.url}');
    });

    await http.runWithClient(() async {
      await ApiService.login(usernameOrEmail: 'user', password: 'password');
      await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/images/dashboard_isometric_house.png',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(AppIcons.bungalow), findsOneWidget);
      expect(find.byIcon(AppIcons.apartment), findsOneWidget);
      final trash = find.byTooltip('Delete Harbor Home');
      await tester.ensureVisible(trash);

      Future<void> openDialog() async {
        await tester.tap(trash);
        await tester.pumpAndSettle();
        final dialog = find.byType(AlertDialog);
        expect(tester.widget<AlertDialog>(dialog).constraints?.maxWidth, 460);
        expect(find.text('Delete household?'), findsOneWidget);
        expect(
          find.descendant(of: dialog, matching: find.text('Harbor Home')),
          findsOneWidget,
        );
        expect(find.text('Monthly consumption records'), findsOneWidget);
        expect(find.text('This action cannot be undone.'), findsOneWidget);
        final cancel = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Cancel'),
        );
        expect(cancel.autofocus, isTrue);
      }

      await openDialog();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleteRequests, 0);
      expect(find.text('Harbor Home'), findsOneWidget);

      await openDialog();
      await tester.tap(find.text('Delete household'));
      await tester.pumpAndSettle();
      expect(deleteRequests, 1);
      expect(find.text('Harbor Home'), findsOneWidget);
      expect(
        find.text('The server had a problem. Please try again later.'),
        findsOneWidget,
      );

      await openDialog();
      await tester.tap(find.text('Delete household'));
      await tester.pumpAndSettle();
      expect(deleteRequests, 2);
      expect(find.text('Harbor Home'), findsNothing);
      expect(find.text('Lake Apartment'), findsOneWidget);
      expect(tester.takeException(), isNull);
      ApiService.logout();
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets(
    'keeps household gradients, chips and button accents tied to ID',
    (tester) async {
      Future<void> show(List<int> ids, ThemeMode mode) async {
        ThemeController.setMode(mode);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: mode,
            home: Scaffold(
              body: Row(
                children: [
                  for (final id in ids)
                    SizedBox(
                      width: 300,
                      child: HouseholdCard(
                        key: ValueKey(id),
                        householdId: id,
                        name: 'Household $id',
                        address: 'Test address',
                        numberOfAppliances: 3,
                        provider: 'ANECO',
                        onView: () {},
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder card(int id) => find.byKey(ValueKey(id));

      BoxDecoration decoration(int id) =>
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(
                      of: card(id),
                      matching: find.byType(AnimatedContainer),
                    ),
                  )
                  .decoration!
              as BoxDecoration;

      void checkButtonAndChips(int id) {
        Finder within(Finder child) =>
            find.descendant(of: card(id), matching: child);
        final style = tester
            .widget<FilledButton>(within(find.byType(FilledButton)))
            .style!;
        final fill = style.backgroundColor!.resolve({})!;
        final ink = style.foregroundColor!.resolve({})!;
        final luminances = [fill.computeLuminance(), ink.computeLuminance()]
          ..sort();
        expect(
          (luminances.last + 0.05) / (luminances.first + 0.05),
          greaterThan(4.5),
        );
        expect(
          tester.widget<Icon>(within(find.byIcon(AppIcons.electricity))).color,
          fill,
        );
        expect(
          tester.widget<Icon>(within(find.byIcon(AppIcons.appliances))).color,
          fill,
        );
      }

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await show([1, 2], mode);
        final first = decoration(1);
        final second = decoration(2);
        expect(first.gradient, isA<LinearGradient>());
        expect(first.gradient, isNot(second.gradient));
        expect(first.border, isNot(second.border));
        checkButtonAndChips(1);
        checkButtonAndChips(2);

        final bounds = tester.getRect(card(1));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(750, 550));
        await mouse.moveTo(bounds.center);
        await tester.pumpAndSettle();
        expect(decoration(1).boxShadow, isNot(first.boxShadow));
        expect(tester.getRect(card(1)), bounds);
        await mouse.removePointer();
        await tester.pumpAndSettle();

        await show([2, 1], mode);
        expect(decoration(1), first);
        expect(decoration(2), second);
      }
      ThemeController.resetToLight();
    },
  );
}
