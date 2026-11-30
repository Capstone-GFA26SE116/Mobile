import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metanoia_mobile/core/theme/app_theme.dart';
import 'package:metanoia_mobile/features/projects/screens/client_form_dialog.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'client sheet supports large text and keyboard in ${dark ? "dark" : "light"} mode',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 640);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (ctx, child) => MediaQuery(
              data: MediaQuery.of(ctx)
                  .copyWith(textScaler: TextScaler.linear(1.3)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    builder: (_) => const ClientFormDialog(),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'Sample client',
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        final submit = find.widgetWithText(ElevatedButton, 'Create Client');
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        expect(tester.getCenter(submit).dy, lessThan(400));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
