import 'package:e_forecast/screens/home_screen.dart';
import 'package:e_forecast/screens/login_screen.dart';
import 'package:e_forecast/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [390.0, 470.0, 1440.0]) {
    testWidgets('sign in and registration fit at ${width.toInt()} px', (
      tester,
    ) async {
      const height = 896.0;
      final compact = width < 840;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, height);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      if (!compact) {
        // Match the narrower glyphs of the browser font in the fixed panel.
        tester.platformDispatcher.textScaleFactorTestValue = 0.8;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }

      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
      );
      final logo = find.text('E-FORECAST');
      final tabs = find.byType(TabBar);
      expect(logo, findsOneWidget);
      expect(tester.getSize(tabs).width, greaterThan(300));
      expect(
        find.byType(SingleChildScrollView),
        findsNWidgets(compact ? 1 : 2),
      );
      if (compact) {
        expect(
          tester.getBottomLeft(logo).dy,
          lessThan(tester.getTopLeft(tabs).dy),
        );
      } else {
        expect(
          tester.getTopRight(logo).dx,
          lessThan(tester.getTopLeft(tabs).dx),
        );
        final splitCard = find.ancestor(
          of: logo,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container && widget.constraints?.maxHeight == 660,
          ),
        );
        expect(tester.getSize(splitCard), const Size(1080, 660));
      }
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.descendant(of: tabs, matching: find.text('Register')),
      );
      await tester.pumpAndSettle();
      final register = find.byKey(const ValueKey('register'));
      final fields = find.descendant(
        of: register,
        matching: find.byType(TextField),
      );
      expect(fields, findsNWidgets(4));
      final submit = find.descendant(
        of: register,
        matching: find.widgetWithText(ElevatedButton, 'Create Account'),
      );

      if (compact) {
        final confirmation = fields.last;
        await tester.ensureVisible(confirmation);
        await tester.showKeyboard(confirmation);
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pumpAndSettle();
        expect(
          tester.getBottomLeft(confirmation).dy,
          lessThanOrEqualTo(height - 320),
        );
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(submit);
      expect(submit.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('landing page fits at 390 px', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 896);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const HomeScreen()),
    );
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
  });
}
