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

    final signUp = find.text('Sign Up');
    await tester.ensureVisible(signUp);
    await tester.pumpAndSettle();
    await tester.tap(signUp);
    await tester.pumpAndSettle();

    expect(find.text('Create an account'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
