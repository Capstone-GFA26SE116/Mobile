import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/constants/app_colors.dart';
import 'package:metanoia_mobile/main.dart';

void main() {
  setUp(() {
    // Exercise the startup fallback with dotenv still uninitialized.
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('authentication screens use the light theme on a compact phone', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MetanoiaApp());
    await tester.pumpAndSettle();

    final signIn = find.text('Sign in');
    expect(signIn, findsOneWidget);
    final theme = Theme.of(tester.element(signIn));
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, Colors.white);
    expect(theme.colorScheme.primary, AppColors.primary);

    expect(find.text('Continue with Google').hitTestable(), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Sign Up'), findsNothing);
    expect(tester.takeException(), isNull);

    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [
      const Size(320, 480),
      const Size(390, 844),
      const Size(640, 320),
    ]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      final button = find.text('Continue with Google');
      expect(button.hitTestable(), findsOneWidget);
      expect(find.byType(Scrollable), findsNothing);
      final before = tester.getCenter(button);
      await tester.dragFrom(size.center(Offset.zero), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getCenter(button), before);
      expect(tester.takeException(), isNull);
    }
  });
}
